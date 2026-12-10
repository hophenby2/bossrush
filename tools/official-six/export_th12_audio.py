#!/usr/bin/env python3
"""按 TH12 原始60项描述符、舞台表与新解压曲库导出音频。"""
import argparse,hashlib,importlib.util,io,json,shutil,struct,tempfile,wave
from pathlib import Path
from export_th11_tables import PE,symbol_address
from import_sources import run
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def channel_pair(data,target):
    # DirectSound 的声像分别衰减左右声道；不套用引擎的三维点声源声像。
    # 两条立体声源各保留一侧原始PCM，另一侧写数字静音，批量同时播放。
    with wave.open(io.BytesIO(data),'rb')as original:
        channels,width,rate,frames=original.getnchannels(),original.getsampwidth(),original.getframerate(),original.getnframes()
        assert channels in(1,2)and width in(1,2)
        pcm=original.readframes(frames);silence=bytes([128]if width==1 else[0,0]);paths=[]
        for side in range(2):
            output=bytearray(frames*width*2)
            for frame in range(frames):
                at=frame*width*channels+side*width if channels==2 else frame*width
                first,second=(pcm[at:at+width],silence)if side==0 else(silence,pcm[at:at+width])
                output[frame*width*2:(frame+1)*width*2]=first+second
            path=target.parent/'stereo_mix'/(target.stem+('_L.wav'if side==0 else'_R.wav'));path.parent.mkdir(exist_ok=True)
            with wave.open(str(path),'wb')as result:
                result.setnchannels(2);result.setsampwidth(width);result.setframerate(rate);result.writeframes(output)
            paths.append(path.relative_to(ROOT).as_posix())
        return paths
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);ap.add_argument('--source',required=True,type=Path);ap.add_argument('--thdat',required=True,type=Path);a=ap.parse_args()
    info=json.loads((a.inputs/'sources.json').read_text())['games']['12'];meta=info['inputs'];exe=Path(meta['exe']['path']);archive=Path(meta['dat']['path'])
    assert digest(exe)==meta['exe']['sha256']and digest(archive)==meta['dat']['sha256']
    pe=PE(exe.read_bytes());config=(a.source/'config/match-units.toml').read_text()
    def text(address):return pe.read(address,128).split(b'\0')[0].decode('ascii')
    at=symbol_address(config,'g_SoundEffectEnqueueDescriptors');rows=[struct.unpack('<IIhhII',pe.read(at+i*20,20))for i in range(60)]
    assert sorted(r[0]for r in rows)==list(range(60));assert max(r[1]for r in rows)==48
    names=[text(p)for p in struct.unpack('<49I',pe.read(symbol_address(config,'g_SoundEffectFilenames'),49*4))]
    assert all(Path(n).name==n and n.endswith('.wav')for n in names)
    stages={}
    # 4AEC34 是 stage01.std 的唯一指针引用；七条完整40h记录的 stageId 和文件名分别校验。
    for chapter in range(1,8):
        row=struct.unpack('<16I',pe.read(0x4aec30+(chapter-1)*64,64));assert row[0]==chapter
        std,ecl=text(row[1]),text(row[3]);assert std==f'stage{chapter:02}.std'and ecl==f'stage{chapter:02}.ecl'
        stages[chapter]={'stage_id':chapter,'std':std,'ecl':ecl,'stage_music':Path(text(row[4])).stem,'boss_music':Path(text(row[5])).stem}
    out=ROOT/'Resources/OriginalAudio/12';out.mkdir(parents=True,exist_ok=True);sounds={};records=[]
    with tempfile.TemporaryDirectory(prefix='th12-audio-export-')as raw:
        temp=Path(raw);run([a.thdat,'-C',temp,'-x','12',archive,*sorted(set(names))])
        for slot,(sid,index,volume,enqueue,flags,extra) in enumerate(rows):
            data=(temp/names[index]).read_bytes();assert data[:4]==b'RIFF'and data[8:12]==b'WAVE'
            target=out/names[index];target.write_bytes(data)
            # Setup 为每个运行槽按 id 查定义；入队函数另按物理下标读取 enqueueValue。
            sounds[sid]={'path':target.relative_to(ROOT).as_posix(),'channels':channel_pair(data,target),'volume':volume,'enqueue':rows[sid][3],'flags':flags,'extra':extra}
            records.append({'id':sid,'physical_slot':slot,'asset':index,'name':names[index],'sha256':hashlib.sha256(data).hexdigest(),'volume':volume,'enqueue':rows[sid][3],'definition_enqueue':enqueue,'flags':flags,'extra':extra})
        spec=importlib.util.spec_from_file_location('sequence_media',ROOT/'tools/export_sequence_media.py');media=importlib.util.module_from_spec(spec);spec.loader.exec_module(media)
        fmt=a.inputs/'th12/thbgm.fmt';needed=set()
        for offset in range(0,len(fmt.read_bytes())-51,52):
            name=fmt.read_bytes()[offset:offset+16].split(b'\0')[0].decode('ascii').removesuffix('.wav')
            if name:needed.add(name)
        tracks=media.export_music(exe.parent.parent,12,needed,temp,a.thdat,output_root=temp,source_directory=exe.parent,format_path=fmt)
        for name,row in tracks.items():
            target=out/'music'/(name+'.ogg');target.parent.mkdir(exist_ok=True);shutil.move(temp/'music'/('ORIG_'+name+'.ogg'),target);row['path']=target.relative_to(ROOT).as_posix()
    (ROOT/'mod/GAME/original/12/audio_data.lua').write_text('-- TH12 原始60槽音效、DirectSound属性及PCM循环点。\nreturn '+lua({'sounds':sounds,'music':tracks,'stages':stages})+'\n')
    receipt={'exe_sha256':meta['exe']['sha256'],'dat_sha256':meta['dat']['sha256'],'source_commit':info['commit'],'bank_sha256':digest(exe.parent/'thbgm.dat'),
        'format_sha256':digest(fmt),'sound_table_address':hex(at),'stage_table_address':'0x4aec30','sound_records':records,'music':tracks,'stages':stages}
    (ROOT/'tools/official-six/th12-audio-manifest.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 原始音效',len(sounds),'项、文件',len(names),'个，音乐',len(tracks),'首')
if __name__=='__main__':main()
