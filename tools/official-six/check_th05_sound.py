#!/usr/bin/env python3
"""原MAIN的音效优先级、释放时钟及实际PMD中断请求与正式音频桥核对。"""
import argparse,hashlib,json,struct,subprocess
from pathlib import Path
from unicorn import UC_HOOK_INTR
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(n):return struct.pack('<H',n)
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();m=Machine(a.main);events=[];trace=hashlib.sha256()
 def interrupt(u,no,user):assert no==0x60;events.append(u.reg_read(UC_X86_REG_AX))
 m.u.hook_add(UC_HOOK_INTR,interrupt);m.byte(0x835,1);m.write(0x822,bytes((255,0)))
 process=subprocess.Popen(['luajit','tools/official-six/check_th05_sound.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
 try:
  for frame in range(32768):
   events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2)
   if frame%97==0:m.call(0x14cd6,cs_image_base=0x14ab0)
   for i in range(4):
    if frame%(i+3)==0:m.call(0x14ce2,((frame*7+i*11)%17,),cs_image_base=0x14ab0)
   m.call(0x14d1c,cs_image_base=0x14ab0);expected=m.read(0x822,2)+w(len(events))+b''.join(w(v)for v in events)
   prefix=process.stdout.read(2);assert len(prefix)==2,process.stderr.read().decode();actual=process.stdout.read(struct.unpack('<H',prefix)[0]);assert actual==expected,(frame,actual.hex(),expected.hex());trace.update(expected)
  assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
 finally:
  if process.poll()is None:process.terminate();process.wait()
 files=[Path(__file__),ROOT/'tools/official-six/check_th05_sound.lua',ROOT/'mod/GAME/original/pc98/audio.lua',a.repo/'src/shared/sound/se_play_body.inl',a.repo/'src/shared/sound/se_update_body.inl',a.repo/'src/shared/sound/se_priority_data.cpp']
 report=dict(passed=True,main_sha256=MAIN_SHA,frames=32768,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN实际执行reset/play/update，覆盖全17音效优先级、同帧四请求抢占、重复触发和释放。比较playing/frame字节和INT60 AX请求；PMD芯片合成与实际音频设备另验。')
 (ROOT/'tools/official-six/verification-th05-sound.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN音效仲裁通过32768帧')
if __name__=='__main__':main()
