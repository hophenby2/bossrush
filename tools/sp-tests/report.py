"""校验并汇总 headless.py、matrix.py 和移动端实测输出。"""
import argparse
import csv
import hashlib
import json
from pathlib import Path
import re
from matrix import cases
from import_game import OUT


def load(path):
    data=json.loads(path.read_text(encoding='utf8'))
    if not data.get('passed'):raise ValueError(f'验收未通过 {path}')
    return data


def mac(folder,filename):
    summary=load(folder/'summary.json')
    assert summary['expected']==summary['checked']
    results=[]
    for path in sorted(folder.glob('*/bossrush/User/'+filename)):
        data=load(path)
        window=data['window']
        assert data['finished'] and not window['focused'] and not window['visible'] and window['activation_policy']==2
        results.append(data)
    assert results
    return summary,results


def practice(data):
    assert data['finished']
    rows=data['records']
    assert sorted(data['expected'])==sorted(r['key'] for r in rows)
    for r in rows:
        assert r['passed'] and r['remaining']==0 and r['initialized']==r['ended']==1
        assert r['ticks']>0 and r['source_renders']>0 and r['shots']>0
    return rows


def sequence(data):
    rows=data['chapters']
    expected={'sp_extra':['EX'],'sp_carrefour':['CF']}.get(data['key'],list('123456'))
    assert data['finished'] and data['remaining']==0 and [r['name'] for r in rows]==expected
    assert all(min(r[k] for k in ('ticks','phases','shots','renders'))>0 for r in rows)
    return {k:data[k] for k in ('key','machine','chapters')}


def war(data):
    rows=data['records']
    assert data['game']==103 and data['finished'] and len(rows)==data['completed']==38
    assert [r['cardId'] for r in rows]==[r['cardId'] for r in data['route']]
    assert all(r['game']==103 and r['passed'] and r['ticks']>0 and r['draws']>0 for r in rows)
    return dict(seed=data['seed'],completed=len(rows),ticks=sum(r['ticks'] for r in rows),
                route=[r['cardId'] for r in rows])


def native(path):
    rows={}
    for line in path.read_text().splitlines():
        if not line.startswith('PASS '):continue
        _,case,source,rank,craft,ticks,shots,phases,draws,done=line.split()
        assert int(case) not in rows and done=='1' and min(map(int,[ticks,shots,draws]))>0
        rows[int(case)]=dict(source=source,rank=int(rank),craft=int(craft),ticks=int(ticks),
                            shots=int(shots),phases=int(phases),draws=int(draws))
    assert path.read_text().strip().endswith(f'{len(rows)} / {len(rows)}')
    return rows


def check_media(paths):
    from PIL import Image
    import wave
    files=sorted(list((OUT/'img').rglob('*.png'))+list((OUT/'se').rglob('*.wav')))
    names={p.relative_to(OUT).as_posix() for p in files}
    sizes={}
    sample_counts={}
    for file in files:
        if file.suffix=='.wav':
            with wave.open(str(file),'rb') as w:
                n=w.getnframes()
                assert n>0 and w.getnchannels() in (1,2) and w.getsampwidth() in (1,2)
                assert len(w.readframes(n))==n*w.getnchannels()*w.getsampwidth()
                sample_counts[file.name]=n
        else:
            with Image.open(file) as img:
                img.load()
                assert img.mode=='RGBA'
                assert img.getbbox() or file.name=='dummy.png'
                sizes[file.name]=img.size
    assert len(sample_counts)==48 and len(files)==489 and sample_counts['st4intro.wav']==572108
    assert sizes['staff_cf.png']==(1024,6144) and sizes['st05wl_1.png']==(2064,1011)
    result=dict(textures=441,effects=48,st4intro_frames=sample_counts['st4intro.wav'],traces={})
    expected={'road':'img/dot_enemy_s.png','boss':'img/stage/stage01/dot_azure.png',
              'spell':'img/stage/stage01/cdbg01a_lite.png'}
    for path in paths:
        pilots=[{} for _ in range(4)]
        for line in path.read_text().splitlines():
            index,name,count=line.split('\t')
            assert name in names and int(count)>0
            pilots[int(index)][name]=int(count)
        traces=[]
        for pilot in pilots:
            assert {'img/bullet/shots.png','img/player/sprite_players.png',expected[path.stem]}<=pilot.keys()
            audio={n:c for n,c in pilot.items() if n.startswith('se/')}
            assert audio
            traces.append(dict(textures=len(pilot)-len(audio),effects=len(audio),play_requests=sum(audio.values())))
        result['traces'][path.stem]=traces
    assert set(result['traces'])==set(expected)
    return result


def main(q):
    summary,results=mac(q.practice,'bsm-result.json')
    raw=[r for data in results for r in practice(data)]
    indexed={r['id']:r for r in raw}
    commands=native(q.matrix)
    catalog=list(cases())
    assert set(indexed)==set(commands)=={row[0] for row in catalog}
    assert len(catalog)==len(raw)==summary['expected']==384
    rows=[]
    for case,rank,stage,source,role in catalog:
        r=indexed[case]
        c=commands[case]
        assert c['source']==source and c['rank']==rank
        rows.append(dict(id=case,stage=stage,role=role,**c,mac_machine=r['machine'],mac_ticks=r['ticks'],
                         mac_shots=r['shots'],mac_renders=r['source_renders'],mac_reason=r['reason']))
    stages=native(q.stages)
    assert len(stages)==8 and all(v['phases']>0 and commands[k]['source']==v['source'] for k,v in stages.items())
    report=dict(script_sha256=hashlib.sha256((OUT/'script.bin').read_bytes()).hexdigest(),
                roles={k:sum(r['role']==k for r in rows) for k in ('spell','nonspell','road')},
                native_stages=dict(sorted(stages.items())),mac_practice=summary)
    def check(folder,name):
        info,results=mac(folder,name)
        assert info['core']==summary['core'],folder
        return results
    report['mac_sequences']=[sequence(d) for f in q.sequence for d in check(f,'bsm-sequence.json')]
    report['mac_war']=war(check(q.war,'official-six-war.json')[0])
    report['mac_project']=[r['key'] for d in check(q.project,'bsm-result.json') for r in practice(d)]
    assert all('/project:' in key for key in report['mac_project'])
    report['android']={}
    for path in q.android:
        d=load(path)
        assert d['window']['platform']=='Android' and d['window']['ffi_arch']=='arm64'
        report['android'][path.stem]=(sequence(d) if 'chapters' in d else war(d) if 'route' in d
                                      else [r['key'] for r in practice(d)])
    controls=re.findall(r'craft=(\d+) bomb=1 deaths=([1-9]\d*) respawn=1 graze=(\d+) score=(\d+) ticks=(\d+)',q.player.read_text())
    assert [a[0] for a in controls]==list('0123')
    report['native_player_without_protection']=[dict(craft=int(p),deaths=int(d),graze=int(g),score=int(s),ticks=int(t))
                                                for p,d,g,s,t in controls]
    windows=re.findall(r'^(.+?\.dnh)\t(\d+)\t(\d+)\t(\d+)\t(\d+)\t(\d+)$',q.windows.read_text().split('ph3 moves',1)[0],re.M)
    assert len(windows)==4 and int(windows[-1][4])>=6
    report['windows_wine_ffi']=[dict(source=f,craft=int(p),ticks=int(t),shots=int(s),phases=int(a),draws=int(d))
                                for f,p,t,s,a,d in windows]
    if q.windows_stages:
        stages=[]
        for path in sorted(q.windows_stages):
            result=re.search(r'^stage0(\d)\.dnh\t(\d+)\t(\d+)\t(\d+)\t(\d+)\t(\d+)$',path.read_text(),re.M)
            if not result:raise ValueError(path)
            stage,craft,ticks,shots,phases,draws=map(int,result.groups())
            assert min(ticks,shots,phases,draws)>0
            stages.append(dict(stage=stage,craft=craft,ticks=ticks,shots=shots,phases=phases,draws=draws))
        assert [r['stage'] for r in stages]==list(range(1,9))
        report['windows_wine_stages']=stages
    if q.media:report['media']=check_media(q.media)
    q.out.mkdir(exist_ok=True,parents=True)
    with (q.out/'validation.csv').open('w',newline='',encoding='utf-8') as f:
        writer=csv.DictWriter(f,fieldnames=rows[0],lineterminator='\n')
        writer.writeheader()
        writer.writerows(rows)
    (q.out/'validation.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print(report['roles'],summary)


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    for key in ('practice','matrix','stages','project','war','windows','player'):
        parser.add_argument('--'+key,type=Path,required=True)
    parser.add_argument('--sequence',nargs='+',type=Path,required=True)
    parser.add_argument('--windows-stages',nargs='+',type=Path)
    parser.add_argument('--media',nargs=3,type=Path,help='road.tsv boss.tsv spell.tsv')
    parser.add_argument('--android',nargs='*',type=Path,default=[])
    parser.add_argument('--out',type=Path,default=Path(__file__).resolve().parent)
    main(parser.parse_args())
