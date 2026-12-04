"""按动画/Prefab共同使用、实际绘制邻接和生命周期选择合图；不依赖图片命名前缀。"""
from collections import Counter,defaultdict
import hashlib,json,math

MAX_IMAGE=1014  # 1024页面扣除挤边、间隔与外边框；大图仍须满足分组和收益条件。
MAX_AREA=720*1024
MIN_IMAGES=4
MAX_RGBA_RATIO=3.0  # 显存增幅允许200%，即合并后不超过原来的3倍。


def evidence(root):
    path=root/'android/atlas_usage.json'
    if not path.exists():return {},{}, {},'missing-evidence'
    data=json.loads(path.read_text())
    if data.get('version')!=2:return {},{}, {},'unsupported-evidence'
    for name,digest in data['sources'].items():
        if not (root/name).is_file() or hashlib.sha256((root/name).read_bytes()).hexdigest()!=digest:
            return {},{}, {},'stale-evidence:'+name
    records={row['path']:row for row in data['images']}
    trace_path=root/'android/atlas_observations.json'
    trace=json.loads(trace_path.read_text()) if trace_path.exists() else {}
    # 运行记录只作为分组收益的权重，输入变化后不沿用旧的绘制关系。
    if trace.get('version')!=1 or trace.get('source_hashes')!=data['sources']:trace={}
    return records,data.get('excluded',{}),trace,None


def lifetime(uses):
    # 动画关键帧是共同使用证据；优先用实际机体/敌机/Prefab定义驻留范围。
    primary=[s for s in uses if not s.startswith('native/clip/')]
    return set(primary or uses)


def select_groups(root,paths,variants,dimensions):
    records,excluded,trace,error=evidence(root)
    physical_refs=defaultdict(list)
    for name in paths:physical_refs[variants.get(name,name)].append(name)
    reasons=Counter();nodes={}
    observed={r['path']:r for r in trace.get('textures',[])}
    for physical,logicals in sorted(physical_refs.items()):
        size=dimensions.get(logicals[0])
        if not size:continue
        reason=None
        if error:reason=error
        elif any(p in excluded for p in logicals):reason='repeat-or-native-uv'
        elif any(p not in records for p in logicals):reason='unreviewed-load-contract'
        elif max(size)>MAX_IMAGE:reason='large-image'
        elif len({records[p]['pool'] for p in logicals})!=1:reason='different-pools'
        elif len({records[p]['contract'] for p in logicals})!=1:reason='different-load-contracts'
        elif any(observed.get(p,{}).get('unsafe') for p in logicals):reason='runtime-special-sampling'
        if reason:
            reasons[reason]+=len(logicals);continue
        uses=set();contexts=set();draws=0
        for p in logicals:
            uses.update(lifetime(records[p]['uses']))
            contexts.update(observed.get(p,{}).get('contexts',{}))
            draws+=observed.get(p,{}).get('draws',0)
        nodes[physical]={'path':physical,'logical':logicals,'size':size,'uses':uses,'contexts':contexts,
                         'draws':draws,'pool':records[logicals[0]]['pool'],'contract':records[logicals[0]]['contract']}
    # 原图去重之后，邻接证据同样归并为唯一物理纹理；不改变原绘制顺序。
    physical={logical:name for name,n in nodes.items() for logical in n['logical']}
    transitions=defaultdict(float)
    for a,b,count in trace.get('pairs',[]):
        if a in physical and b in physical and physical[a]!=physical[b]:
            key=tuple(sorted((physical[a],physical[b])));transitions[key]+=count
    owners=defaultdict(list)
    for path,node in nodes.items():
        for owner in sorted(node['uses']):owners[(node['pool'],node['contract'],owner)].append(path)
        for context in sorted(node['contexts']):owners[(node['pool'],node['contract'],'observed:'+context)].append(path)
    affinity=defaultdict(dict)
    for members in owners.values():
        for i,a in enumerate(members):
            for b in members[i+1:]:
                if b in affinity[a]:continue
                x,y=nodes[a],nodes[b]
                same=len(x['uses']&y['uses'])/len(x['uses']|y['uses'])
                # 共用光效覆盖多个角色，不应因它的场景更多而排除真实相邻的身体。
                seen=len(x['contexts']&y['contexts'])/max(1,min(len(x['contexts']),len(y['contexts'])))
                edge=transitions.get(tuple(sorted((a,b))),0)
                # 防止一个共用阴影/特效把互不同时使用的角色沿关系链串成大页。
                if same<.5 and not(edge>0 and seen>=.8):continue
                score=same+math.log1p(edge)*4
                affinity[a][b]=score;affinity[b][a]=score
    remaining=set(nodes);groups=[]
    while remaining:
        seed=max(remaining,key=lambda p:(sum(v for q,v in affinity[p].items()if q in remaining),nodes[p]['draws'],p))
        members=[seed];remaining.remove(seed)
        area=(nodes[seed]['size'][0]+6)*(nodes[seed]['size'][1]+6)
        shared=nodes[seed]['uses'].copy();contexts=nodes[seed]['contexts'].copy()
        candidates={p for p in affinity[seed]if p in remaining}
        while candidates:
            best=max(candidates,key=lambda p:(sum(affinity[p].get(q,0)for q in members),nodes[p]['draws'],p))
            candidates.remove(best);n=nodes[best];cost=(n['size'][0]+6)*(n['size'][1]+6)
            # 每个成员都必须与种子有共同生命周期，且不能靠A-B-C链式合并。
            together=shared&n['uses'];seen=contexts&n['contexts']
            if area+cost>MAX_AREA or not together and not seen:continue
            members.append(best);remaining.remove(best);area+=cost;shared=together;contexts=seen
        observed_edges=sum(transitions.get(tuple(sorted((a,b))),0)for i,a in enumerate(members)for b in members[i+1:])
        # 有实际同状态相邻绘制证据的两张图也有收益，不硬凑到四张。
        if len(members)>=MIN_IMAGES or len(members)>=2 and observed_edges>0:
            groups.append({'members':members,'uses':sorted(shared),'observed_contexts':sorted(contexts),
                           'contract':nodes[seed]['contract'],'pool':nodes[seed]['pool'],
                           'observed_transitions':observed_edges})
        else:reasons['no-related-partners']+=sum(len(nodes[p]['logical'])for p in members)
    return groups,{'evidence_error':error,'candidate_physical':len(nodes),'planned_groups':len(groups),
                   'excluded_logical':dict(reasons),'observation_frames':trace.get('frames',0)},physical_refs
