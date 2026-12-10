#!/usr/bin/env python3
"""固定TH16原EXE的78槽音效、DirectSound属性、原始PCM与循环音乐。"""
import argparse,hashlib,importlib.util,json,shutil,struct,tempfile
from pathlib import Path
from export_th11_tables import PE,symbol_address
from export_th12_audio import channel_pair
from import_sources import run
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);ap.add_argument('--source',required=True,type=Path);ap.add_argument('--thdat',required=True,type=Path);a=ap.parse_args()
    info=json.loads((a.inputs/'sources.json').read_text())['games']['16'];meta=info['inputs'];exe=Path(meta['exe']['path']);archive=Path(meta['dat']['path'])
    assert digest(exe)==meta['exe']['sha256']and digest(archive)==meta['dat']['sha256'];pe=PE(exe.read_bytes());config=(a.source/'config/match-units.toml').read_text()
    def text(address):return pe.read(address,128).split(b'\0')[0].decode('ascii')
    table=symbol_address(config,'g_sound_effect_table');rows=[struct.unpack('<iihhii',pe.read(table+n*20,20))for n in range(78)]
    assert sorted(r[0]for r in rows)==list(range(78));assert all(0<=r[1]<67 for r in rows)
    names=[text(p)for p in struct.unpack('<67I',pe.read(0x491a00,67*4))];assert all(Path(n).name==n and n.endswith('.wav')for n in names)
    stages=json.loads((ROOT/'tools/official-six/th16-system-tables-manifest.json').read_text())['stages']
    out=ROOT/'Resources/OriginalAudio/16';out.mkdir(parents=True,exist_ok=True);sounds={};records=[]
    with tempfile.TemporaryDirectory(prefix='th16-audio-export-')as raw:
        temp=Path(raw);run([a.thdat,'-C',temp,'-x','16',archive,*sorted(set(names))]);channels={}
        for name in sorted(set(names)):
            data=(temp/name).read_bytes();assert data[:4]==b'RIFF'and data[8:12]==b'WAVE';target=out/name;target.write_bytes(data);channels[name]=channel_pair(data,target)
        for slot,(sid,index,volume,unk,flags,extra)in enumerate(rows):
            name=names[index];sounds[sid]=dict(path=(out/name).relative_to(ROOT).as_posix(),channels=channels[name],volume=volume,enqueue=rows[sid][3],flags=flags,extra=extra)
            records.append(dict(id=sid,physical_slot=slot,asset=index,name=name,sha256=digest(out/name),volume=volume,enqueue=rows[sid][3],definition_enqueue=unk,flags=flags,extra=extra))
        spec=importlib.util.spec_from_file_location('sequence_media',ROOT/'tools/export_sequence_media.py');media=importlib.util.module_from_spec(spec);spec.loader.exec_module(media)
        fmt=a.inputs/'th16/thbgm.fmt';data=fmt.read_bytes();needed={data[o:o+16].split(b'\0')[0].decode('ascii').removesuffix('.wav')for o in range(0,len(data)-51,52)};needed.discard('')
        tracks=media.export_music(exe.parent.parent,16,needed,temp,a.thdat,output_root=temp,source_directory=exe.parent,format_path=fmt)
        for name,row in tracks.items():
            target=out/'music'/(name+'.ogg');target.parent.mkdir(exist_ok=True);shutil.move(temp/'music'/('ORIG_'+name+'.ogg'),target);row['path']=target.relative_to(ROOT).as_posix()
    stage_music={int(n):dict(stage_music=row['music'][0],boss_music=row['music'][1])for n,row in stages.items()if int(n)>0}
    (ROOT/'mod/GAME/original/16/audio_data.lua').write_text('-- TH16固定身份EXE的78槽音效与原始PCM循环点。\nreturn '+lua(dict(sounds=sounds,music=tracks,stages=stage_music))+'\n')
    receipt=dict(exe_sha256=meta['exe']['sha256'],dat_sha256=meta['dat']['sha256'],source_commit=info['commit'],bank_sha256=digest(exe.parent/'thbgm.dat'),format_sha256=digest(fmt),sound_table_address=hex(table),sound_records=records,music=tracks,stages=stage_music)
    (ROOT/'tools/official-six/th16-audio-manifest.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16原始音效78项、文件',len(set(names)),'个，音乐',len(tracks),'首')
if __name__=='__main__':main()
