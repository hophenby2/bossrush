"""将本机的 Sapphire Panlogism 1.01a ZIP 导入独立游戏资源目录。"""
import argparse
import collections
import hashlib
import json
from pathlib import Path
import re
import struct
import sys
from zipfile import ZipFile

ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'Resources/SP'
sys.path.insert(0,str(ROOT/'tools/bsm-tests'))
from export import clean,shotdata


def decode(raw):
    if raw.startswith(b'\xff\xfe'):return raw.decode('utf-16')
    try:return raw.decode('utf-8-sig')
    except UnicodeError:return raw.decode('cp932')


def convert(key,raw):
    # ph3sx 1.32 将语言类型 real 更名为 float。
    s=clean(decode(raw))
    s=re.sub(r'\b(as_)?real(_array)?\b',lambda m:m[0].replace('real','float'),s)
    s=re.sub(r"\\x([0-9A-Fa-f]{2})",lambda m:chr(int(m[1],16)),s)
    if key=='stg/stg6/boss/mid_non01.dnh':
        # 单独进非符时缺少上一段道中保存的两个分身，使用原文件已有的独立创建分支。
        s=s.replace('if(IsCommonDataAreaExists(CAREA_SPELL)){',
                    'if(length(GetAreaCommonData(CAREA_STG, "UMMU_C_ARR", [])) >= 2){')
    if key.startswith('stg/stg7/boss/'):
        s=re.sub(r'(#include "\./lib_nusakoro\.dnh")\n(#include ".+?include_boss\.dnh")',r'\2\n\1',s,flags=re.I)
    return s


def roads(d,stage):
    source=f'stg/stg{stage}/stage0{stage}.dnh'
    yield source
    # 从原作 Phase 函数中选取中 Boss 后第一波。保留该段后续的原始等待和道中事件。
    starts={1:['MainLatter01'],2:['MainLatter01'],3:['MainLatter01','MainLatter05'],
            4:['MainLatter01'],5:['MainLatter00'],6:['MainLatter01'],
            7:['MainLatter01'],8:['MainLatter01']}
    # 六面 Lunatic 的 TBunrei1 首行直接返回，MainFront05 是中 Boss 演出的等待段。
    for part,wave in enumerate(starts[stage],1):
        entry=source.replace('.dnh',f'_part{part}.dnh')
        original=d[source]
        offset=original.index(wave+'();')
        fn=original.rindex('function Phase',0,offset)
        phase=int(original[fn+14])
        begin=original.index('{',fn)+1
        before=original[:begin]
        before=re.sub(r'const phase = GetGameMode\(\) == GAME_PRAC\s*\?.*?: 0;',f'const phase = {phase-1};',before)
        d[entry]=before+'\n'+original[offset:]
        yield entry


def catalog(d):
    data=d['title/lib/lib_spelldata.dnh']
    names={int(i):json.loads(name) for i,name in re.findall(r'case\((\d+)\)\s*\{\s*return\s+("(?:[^"\\]|\\.)*")',data.split('case(LANG_JAP)')[0])}
    order={}
    for mode,arr in re.findall(r'case\("(\w+)"\)\s*\{\s*return\s*(\[.*?\]);',data,re.S):
        order[mode]=json.loads(arr)
    sections={i:list(roads(d,i)) for i in range(1,9)}
    rows=[]
    for rank in range(7):
        for stage in (range(1,7) if rank<4 else range(1,9) if rank==6 else [rank+3]):
            chapter=str(stage) if stage<7 else ('EX' if stage==7 else 'CF')
            def add(path,role,label,orig=-1):
                text=d[path]
                rows.append(dict(id=530001+len(rows),rank=rank,stage=stage,chapter=chapter,source=path,role=role,
                                 title=label,original_id=orig,lastword=rank==6,
                                 survival='EV_REQUEST_IS_DURABLE_SPELL' in text))
            if rank<6:
                for i,name in enumerate(sections[stage]):
                    add(name,'road','道中 '+str(i+1))
            folder=f'stg/stg{stage}/boss/'
            for path in sorted(k for k in d if k.startswith(folder)):
                name=path[len(folder):]
                if not re.fullmatch(r'(?:mid2?|main)_(?:spell(?:\d\d[rmsh]?|lw)|non\d\d)\.dnh',name):continue
                if (rank==6)!=('spelllw' in name) or '@Initialize' not in d[path]:continue
                if stage==8 and name=='mid_non01.dnh':continue # Mid_Plural 只注册三张符卡。
                if stage==4 and name=='mid_non02.dnh' and rank>=2:continue
                if stage==6 and name=='mid_non01.dnh' and rank!=3:continue
                if 'non' in name:
                    add(path,'nonspell',name[:-4].replace('_non',' 通常 '));continue
                match=re.search(r'SpellData_GetSpellOrder\(\s*"(\w+)",\s*(\d+)',d[path])
                if not match:raise ValueError(path)
                ids=order[match[1]][int(match[2])]
                index=ids[rank if len(ids)>1 else 0]
                if index>=0:add(path,'spell',names[index],index)
    return rows


def lua(obj):
    if isinstance(obj,dict):return '{'+','.join(k+'='+lua(v) for k,v in obj.items())+'}'
    return json.dumps(obj,ensure_ascii=False)


def fallback_shots(k,script):
    # 图集的碰撞与旋转参数继续使用原始 ShotData，绘制采用项目已加载的弹型。
    styles=("mildew mildew ball_small ball_mid grain_a grain_b arrow_mid knife "
            "grain_c arrow_big square ellipse star_small money ball_big ellipse "
            "butterfly knife heart arrow_big star_big ball_light ball_huge ball_mid "
            "grain_a ball_mid ball_mid ball_small ball_big star_big ball_big ball_big "
            "butterfly arrow_mid square ellipse").split()
    for row in shotdata(k,script):
        parts=row.split()
        number=int(parts[1])
        if parts[0]=='1':
            parts[2]='@grain_a15'
        else:
            group=(number-1)//8
            style=styles[group] if 0<=group<len(styles) else 'ball_mid'
            color=(3,5,7,9,11,13,14,16)[(number-1)%8]
            # 项目 butterfly 是八色单列，其余使用十六项的调色表。
            if style=='butterfly':color=(color+1)//2
            parts[2]='@'+style+str(color)
        yield ' '.join(parts)


def media_files(directory):
    files={}
    for sub,ext in (('img','*.png'),('se','*.wav')):
        for asset in sorted((directory/sub).rglob(ext)):
            files[asset.relative_to(directory).as_posix()]=asset.read_bytes()
    if files and (sum(k.startswith('img/') for k in files)!=441 or sum(k.startswith('se/') for k in files)!=48):
        raise ValueError('潮圣书资源不完整，请使用 --directx 重新导入')
    return files


def main(game,directx=None,media=None):
    if directx:
        from media import render
        files_local=render(game,directx)
    else:
        files_local=media_files(media or OUT)
        if media and not files_local:raise ValueError('未找到已导入的 img 和 se')
    sizes=[]
    for name,raw in files_local.items():
        if name.endswith('.png'):
            if not raw.startswith(b'\x89PNG\r\n\x1a\n'):raise ValueError(name)
            width,height=struct.unpack_from('>II',raw,16)
            sizes.append(f'{width} {height} {name}')
    with ZipFile(game) as z:
        base=next(n[:-len('package.dnh')] for n in z.namelist() if n.lower().endswith('/script/package.dnh'))
        files={n[len(base):].lower():n for n in z.namelist() if n.startswith(base)}
        scripts={k:convert(k,z.read(files[k])) for k in sorted(files) if k.endswith('.dnh')}
        rows=catalog(scripts)
        # 只启动原作的资源结算任务。选单、边框和关卡生命周期由宿主提供。
        system=scripts['system/system.dnh']
        entry=system[:system.index('@Initialize')]+(
            '@Initialize { SetSystemScriptID(SCPT_SYS); TResourceCheck(); }\n'
            '@MainLoop { yield; }\n')
        scripts['system/resources.dnh']=entry+system[system.index('task TResourceCheck()'):]

        shots=[]
        for k,s in scripts.items():
            if re.search(r'shot_image\s*=',s):
                extract=shotdata if files_local else fallback_shots
                shots.extend(extract(k,s.replace('"script/img/','"./../../img/')))
            elif files_local and re.search(r'item_image\s*=',s):
                definition=s.replace('item_image','shot_image').replace('ItemData','ShotData')
                for row in shotdata(k,definition):
                    shots.append('2'+row[1:])
        if files_local:
            missing={r.split()[2] for r in shots}-files_local.keys()
            if missing:raise ValueError(f'未找到贴图 {missing}')
            names=scripts['title/controlse.dnh'].split('SCRIPT_SOUND_PATHS = [',1)[1].split('];',1)[0]
            sounds={'se/'+key.lower()+'.wav' for key in re.findall(r'"(\w+)"',names)}
            if sounds-files_local.keys():raise ValueError(f'未找到音效 {sounds-files_local.keys()}')
        OUT.mkdir(parents=True,exist_ok=True)
        (OUT/'preview.png').write_bytes(z.read(base[:-7]+'resource/img/System_ScriptSelect_Background.png'))
        marker=OUT/'catalog.lua'
        marker.unlink(missing_ok=True)
        (OUT/'music').mkdir(exist_ok=True)
        music=scripts['title/lib/lib_musicdata.dnh']
        bounds={int(i):(int(a),int(b)) for i,a,b in re.findall(r'case\((\d+)\)\s*\{\s*return\s*\[(\d+)\s*,\s*(\d+)\s*\]',music)}
        tracks={}
        for i,name in re.findall(r'case\((\d+)\)\s*\{\s*return\s*\(pathBase ~ "(sp_\w+\.ogg)"',music):
            i=int(i)
            if i not in range(1,18) and i!=23:continue
            raw=z.read(files['bgm/'+name])
            rate=struct.unpack_from('<I',raw,raw.index(b'\x01vorbis')+12)[0]
            a,b=bounds[i]
            tracks[i]=dict(file=name,first=a/rate,last=b/rate)
            (OUT/'music'/name).write_bytes(raw)
        if len(tracks)!=18:raise ValueError('音乐循环表不完整')
    if directx or media:
        for name,raw in files_local.items():
            dest=OUT/name
            dest.parent.mkdir(parents=True,exist_ok=True)
            dest.write_bytes(raw)
    scripts.update(sp='1.01a',shots='\n'.join(shots),assets='\n'.join(sorted(files_local)),sizes='\n'.join(sorted(sizes)))
    with (OUT/'script.bin').open('wb') as w:
        for k,s in sorted(scripts.items()):
            b=s.encode();w.write(f'{k}\t{len(b)}\n'.encode()+b)
    meta='return {media='+lua(bool(files_local))+',cases={\n'+',\n'.join(map(lua,rows))+'\n},music={'+','.join(f'[{i}]={lua(t)}' for i,t in sorted(tracks.items()))+'}}\n'
    marker.write_text(meta,encoding='utf-8')
    print(len(rows),collections.Counter(row['role'] for row in rows),len(shots),len(tracks))
    print(hashlib.sha256((OUT/'script.bin').read_bytes()).hexdigest())


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive',type=Path)
    options=parser.add_mutually_exclusive_group()
    options.add_argument('--directx',type=Path,help='含 32 位 D3DCompiler_43.dll 的目录，在 macOS 用 Wine 运行原包资源导入')
    options.add_argument('--media',type=Path,help='复用本机已导入的资源目录，内含 img 和 se')
    args=parser.parse_args()
    main(args.archive,args.directx,args.media)
