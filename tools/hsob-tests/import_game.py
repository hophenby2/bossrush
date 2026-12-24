"""从用户的真珠岛 1.12 原包生成本机运行资源，不读取存档和录像。"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import struct
import sys
import wave
from array import array

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools/bsm-tests'))
from export import archive,clean,shotdata

OUT=ROOT/'Resources/HSOB'


def read(game):
    candidates=[game,game/'dnh',*sorted(game.glob('*/dnh'))]
    dnh=next((p for p in candidates if (p/'script/th_hsob/Main.dnh').is_file()),None)
    if not dnh:
        raise ValueError('请选择包含 dnh/script/th_hsob 的原包目录')
    base=dnh/'script/th_hsob'
    files={}
    for name in ('Main.dnh','lib','stg','player','system','title','img','music','se'):
        folder=base/name
        for f in sorted(folder.rglob('*')) if folder.is_dir() else [folder]:
            if not f.is_file():continue
            key=f.relative_to(base).as_posix().lower()
            if f.suffix.lower() in ('.dnh','.png','.wav','.ogg'):
                files[key]=f.read_bytes()
            elif key in ('img/img.dat','player/hsob/plimg.dat','music/music.dat','se/se.dat'):
                for path,data in archive(f.read_bytes()):
                    entry=path.removeprefix('img/').lower()
                    if not entry or '..' in entry.split('/') or entry.startswith('/') or ':' in entry:
                        raise ValueError(entry)
                    if not entry.endswith(('.png','.wav','.ogg','.dnh')):continue
                    path=key.rsplit('/',1)[0]+'/'+entry
                    if path in files:raise ValueError('重复资源 '+path)
                    files[path]=data
    scripts={k:clean(v.decode('cp932')) for k,v in files.items() if k.endswith('.dnh')}
    if not re.search(r'GAME_VERSION\s*=\s*"1\.12"',scripts['lib/lib_systemall.dnh']):
        raise ValueError('仅支持真珠岛 1.12')
    # 标题脚本原先跨出 script 目录读取启动器设置。只保留发行版的三项配置。
    ini=clean((dnh.parent/'launcher.ini').read_text('cp932'))
    if not all(re.fullmatch(r'let (IsUseShader|LaunchWindowSize[XY])\s*=\s*(true|false|\d+);',r) for r in ini.splitlines()):
        raise ValueError('launcher.ini 格式不符合原版')
    scripts['title/lib/launcher.ini']=ini
    key='title/lib/lib_common.dnh'
    scripts[key]=scripts[key].replace('./../../../../../launcher.ini','./launcher.ini')
    return scripts,files


def sections(scripts,stage):
    key=f'stg/stage{stage}/road0{stage}.dnh'
    original=scripts[key]
    result=[key]
    if stage==7:
        # 原作 Extra 自带按 ChapterIndex 指定的六个入口，保留道中顺序 1,2,3,5,4,6+7。
        for n in range(2,7):
            entry=key.replace('.dnh',f'_part{n}.dnh')
            scripts[entry]=original
            result.append(entry)
    elif stage in (1,3,4,5):
        start=original.index('CHAPTER_1();')
        for n,marker in enumerate(re.finditer(r'^CHAPTER_MBOSS\(.*?\);$',original,re.M),2):
            entry=key.replace('.dnh',f'_part{n}.dnh')
            scripts[entry]=original[:start]+'middleBossKilled = true;\n'+original[marker.end():]
            result.append(entry)
        assert len(result)==(3 if stage==5 else 2),key
    return result


def catalog(scripts):
    data=scripts['lib/spelldata.dnh']
    names=data.split('function GetSpellCardName')[1].split('function GetBossName')[0]
    paths={int(i):'stg/'+path.lower() for i,path in re.findall(r'case\((\d+)\)\s*\{ return\(dirStg ~ "(.*?)"',data)}
    attacks={s:i for i,s in paths.items() if i>=10000}
    stages={i:sections(scripts,i) for i in range(1,8)}
    def label(script,idx,rank):
        if idx<10000:
            match=re.search(r'^case\('+str(idx)+r'\)\n\{\n(.*?)\n\}',names,re.M|re.S)
            if match:
                for choices,title in re.findall(r'(?:case\(([\d, ]+)\)\s*\{\s*)?return\("([^"]+)"\)',match[1]):
                    if not choices or rank in map(int,choices.split(',')):return title
        match=re.search(r'#Title\["(.+?)"\]',scripts[script])
        return match[1] if match else Path(script).stem
    rows=[]
    for rank in range(6):
        for stage in ([7] if rank>=4 else range(1,7)):
            def add(source,role,name,number=0):
                script=scripts[source]
                if role!='road' and 'EV_REQUEST_LIFE' not in script:raise ValueError(source)
                info=dict(id=520001+len(rows),rank=rank,stage=stage,chapter='EX' if stage==7 else str(stage),
                          source=source,role=role,title=name,original_id=number,lastword=1000<number<2000,
                          survival='EV_REQUEST_IS_DURABLE_SPELL' in script)
                rows.append(info)
            for n,road in enumerate(stages[stage],1):
                add(road,'road','道中 '+str(n))
            # 符卡入口以 SpellData 的正式列表为准；非符只纳入实际 plural 注册的脚本。
            block=data.split('function CheckPlayableSpell')[0].split(f'case({stage-1})\n')[1].split('\n}')[0]
            choices=re.findall(r'\bspell = \[([0-9, ]+)\]',block)
            spell_ids=list(map(int,choices[int(len(choices)>1 and rank>=2)].split(',')))
            for idx in spell_ids:
                add(paths[idx],'spell',label(paths[idx],idx,rank),idx)
            prefix=f'stg/stage{stage}/boss/'
            actual=set()
            for k,s in scripts.items():
                if k.startswith(prefix) and k.endswith('_plural.dnh'):
                    actual.update(prefix+name.lower() for name in re.findall(r'ObjEnemyBossScene_Add\(.*?"(\w+_Attack\d+\w*\.dnh)"',s,re.I))
            for entry in sorted(actual):
                if entry.endswith('03a_attack02.dnh') and rank>=2:continue
                idx=attacks.get(entry,0)
                add(entry,'nonspell',label(entry,idx,rank),idx)
    return rows


def lua(obj):
    if isinstance(obj,list):return '{\n'+',\n'.join(map(lua,obj))+'\n}'
    if isinstance(obj,dict):return '{'+','.join(str(k)+'='+lua(v) for k,v in obj.items())+'}'
    return json.dumps(obj,ensure_ascii=False)


def normalize_wav(data):
    # fire00.wav 是 IEEE float，桌面和移动端共用的资源处理器只接受 PCM。
    offset=data.index(b'fmt ')+8
    kind,channels,rate,_,_,bits=struct.unpack_from('<HHIIHH',data,offset)
    if kind!=3:return data
    if bits!=32:raise ValueError('不支持的浮点音频格式')
    chunk=data.index(b'data',offset+16)
    count=struct.unpack_from('<I',data,chunk+4)[0]
    samples=struct.iter_unpack('<f',data[chunk+8:chunk+8+count])
    pcm=array('h',(min(32767,max(-32768,round(x*32768))) for x, in samples))
    if sys.byteorder!='little':pcm.byteswap()
    out=io.BytesIO()
    with wave.open(out,'wb') as f:
        f.setparams((channels,2,rate,0,'NONE','NONE'))
        f.writeframes(pcm.tobytes())
    return out.getvalue()


def main(game):
    scripts,files=read(game)
    rows=catalog(scripts)
    shots=[]
    for key,script in scripts.items():
        if 'shot_image' in script:shots.extend(shotdata(key,script))
    assets={k:v for k,v in files.items() if k.endswith(('.png','.wav','.ogg'))}
    sizes=[]
    for name,data in assets.items():
        if name.endswith('.wav'):assets[name]=normalize_wav(data)
        if name.endswith('.png'):
            w,h=struct.unpack_from('>2I',data,16)
            sizes.append(f'{w} {h} {name}')
    music=scripts['title/lib/musicdata.dnh']
    loops={int(i):(int(start),int(end)) for i,start,end in re.findall(
        r'case\((\d+)\)\s*\{ return\(\[(\d+),(\d+)\]',music)}
    tracks={}
    for i,name in re.findall(r'case\((\d+)\)\s*\{ return\(musicDir ~ "(.*?)"',music):
        if int(i) not in loops:continue
        track=assets['music/'+name]
        rate=struct.unpack_from('<I',track,track.index(b'\x01vorbis')+12)[0]
        a,b=loops[int(i)]
        tracks[int(i)]=dict(file=name,first=a/rate,last=b/rate)
    payload=dict(scripts,hsob='1.12',sizes='\n'.join(sorted(sizes)),shots='\n'.join(shots),assets='\n'.join(sorted(assets)))
    # 最后写入目录标记，确保中断导入不会暴露一个缺文件的入口。
    OUT.mkdir(parents=True,exist_ok=True)
    marker=OUT/'catalog.lua'
    marker.unlink(missing_ok=True)
    for path,data in assets.items():
        f=OUT/path
        if f.is_file() and f.read_bytes()==data:continue
        f.parent.mkdir(parents=True,exist_ok=True)
        f.write_bytes(data)
    with (OUT/'script.bin').open('wb') as f:
        for name,text in sorted(payload.items()):
            raw=text.encode()
            f.write(f'{name}\t{len(raw)}\n'.encode()+raw)
    music_table=','.join(f'[{i}]={lua(t)}' for i,t in sorted(tracks.items()))
    marker.write_text('return {cases='+lua(rows)+',music={'+music_table+'}}\n',encoding='utf8')
    print(len(rows),'个入口',len(shots),'条弹图定义',len(assets),'份素材',len(tracks),'首音乐')
    print('脚本包 SHA-256',hashlib.sha256((OUT/'script.bin').read_bytes()).hexdigest())


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('game',type=Path)
    main(p.parse_args().game.resolve())
