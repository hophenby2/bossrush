#!/usr/bin/env python3
"""按TH11已确认EXE音效表及PCM曲库导出音频，不覆盖其他作品的曲库。"""
import argparse,hashlib,importlib.util,json,shutil,struct,tempfile
from pathlib import Path
from export_th11_tables import PE
from import_sources import run
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
 ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);ap.add_argument('--thdat',type=Path,required=True);a=ap.parse_args()
 source=json.loads((a.inputs/'sources.json').read_text())['games']['11'];meta=source['inputs'];exe=Path(meta['exe']['path']);archive=Path(meta['dat']['path'])
 assert digest(exe)==meta['exe']['sha256']and digest(archive)==meta['dat']['sha256'],'TH11输入身份不同'
 pe=PE(exe.read_bytes());assert pe.read(0x44938d,7)==bytes.fromhex('8b14b5b0364a00'),'音效名称表引用不同'
 def string(pointer):
  name=bytearray()
  for i in range(256):
   b=pe.read(pointer+i,1)
   if b==b'\0':break
   name+=b
  else:raise ValueError('音效文件名没有结束')
  return name.decode('ascii')
 names=[string(pointer)for pointer in struct.unpack('<46I',pe.read(0x4a36b0,46*4))]
 assert all(Path(name).name==name and name.endswith('.wav')for name in names)
 stages={}
 # 表首是标题/调试用stage00，正式stage01..07按其原始stageId索引。
 for n in range(1,8):
  stage_id,std,_,ecl,stage_music,boss_music=struct.unpack('<6I',pe.read(0x4a3828+n*0x40,24))
  assert stage_id==n
  stages[n]={'stage_id':stage_id,'std':string(std),'ecl':string(ecl),
      'stage_music':Path(string(stage_music)).stem,'boss_music':Path(string(boss_music)).stem}
 records=[struct.unpack('<IhH',pe.read(0x4a34f0+i*8,8))for i in range(56)]
 assert all(index<len(names)and -10000<=volume<=0 for index,volume,_ in records)
 output=ROOT/'Resources/OriginalAudio/11';output.mkdir(parents=True,exist_ok=True);sounds={};receipts=[]
 with tempfile.TemporaryDirectory(prefix='th11-audio-export-')as raw:
  temp=Path(raw);run([a.thdat,'-C',temp,'-x','11',archive,*sorted(set(names))])
  for i,(index,volume,priority)in enumerate(records):
   name=names[index];data=(temp/name).read_bytes();assert data[:4]==b'RIFF'and data[8:12]==b'WAVE'
   out=output/name;out.write_bytes(data);sounds[i]={'path':out.relative_to(ROOT).as_posix(),'volume':volume,'priority':priority}
   receipts.append(dict(id=i,name=name,sha256=hashlib.sha256(data).hexdigest(),volume=volume,priority=priority))
  spec=importlib.util.spec_from_file_location('media',ROOT/'tools/export_sequence_media.py');media=importlib.util.module_from_spec(spec);spec.loader.exec_module(media)
  fmt=(a.inputs/'th11/thbgm.fmt').read_bytes();assert (exe.parent/'data/thbgm.fmt').read_bytes()==fmt
  needed=set()
  for i in range(0,len(fmt)-51,52):
   name=fmt[i:i+16].split(b'\0')[0].decode('ascii').removesuffix('.wav')
   if name:needed.add(name)
  tracks=media.export_music(exe.parent.parent,11,needed,temp,a.thdat,output_root=temp)
  for name,row in tracks.items():
   out=output/'music'/(name+'.ogg');out.parent.mkdir(exist_ok=True);shutil.move(temp/'music'/('ORIG_'+name+'.ogg'),out);row['path']=out.relative_to(ROOT).as_posix()
 result={'sounds':sounds,'music':tracks,'stages':stages}
 (ROOT/'mod/GAME/original/11/audio_data.lua').write_text('-- TH11原始音效、DirectSound音量及音乐PCM循环点。\nreturn '+lua(result)+'\n')
 receipt={'exe_sha256':meta['exe']['sha256'],'dat_sha256':meta['dat']['sha256'],'bank_sha256':digest(exe.parent/'thbgm.dat'),'source_commit':source['commit'],'sound_records':receipts,'music':tracks,'stages':stages}
 (ROOT/'tools/official-six/th11-audio-manifest.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH11音效',len(sounds),'条、音乐',len(tracks),'首')
if __name__=='__main__':main()
