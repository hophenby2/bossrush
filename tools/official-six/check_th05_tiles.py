#!/usr/bin/env python3
"""原MAIN半图块失效、全图/脏块/滚动复制及BB位图的实际写入对照。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_DX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*v):return struct.pack('<'+'H'*len(v),*[n%65536 for n in v])
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args()
 head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
 m=Machine(a.main);events=[];trace=hashlib.sha256();compared=0
 m.service(0xbc2e,lambda q:None,0,far=False);m.service(0x85e,lambda q:None,0);m.service(0x1a88,lambda q:None,4)
 m.service(0x1045c,lambda q:events.append(b't'+w(m.u.reg_read(UC_X86_REG_AX),m.u.reg_read(UC_X86_REG_DX))),0,far=False)
 process=subprocess.Popen(['luajit','tools/official-six/check_th05_tiles.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
 def setup(n):
  m.u.reg_write(UC_X86_REG_EFLAGS,2);m.write(0x4ada,bytes(3 if(i*3+n)%17==0 else 0 for i in range(1600)));m.word(0x34f4,n*7%24);m.write(0x3502,w(73,91));m.write(0x34fe,w(n*7%400,n*13%400));m.byte(0x4ad6,n%2);m.word(0x3516,n*13%400);m.byte(0x351a,n%2);m.byte(0x4444,9)
  ring=[]
  for row in range(25):
   for col in range(32):
    index=(row*13+col*3+n)%100;ring.append(72+(index//25)*2+(index%25)*1280)
  m.write(0x511a,w(*ring));events.clear()
 def state():return m.read(0x34f4,2)+m.read(0x3502,4)+m.read(0x4ada,1600)
 def compare(expected,where):
  nonlocal compared
  prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();actual=process.stdout.read(struct.unpack('<I',prefix)[0])
  if actual!=expected:
   folder=Path(tempfile.mkdtemp(prefix='th05-tiles-mismatch-'));(folder/'expected.bin').write_bytes(expected);(folder/'actual.bin').write_bytes(actual)
   raise ValueError(dict(where=where,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),folder=str(folder)))
  trace.update(expected);compared+=len(expected)
 try:
  for n in range(8192):
   setup(n);x=n*137%8192-1024;y=n*233%8192-1024;width=(0,1,2,8,16,32,48,64,96,128)[n%10];height=(0,1,2,8,16,32,48,64,96,128)[n//10%10];m.write(0x3502,w(width,height));m.call(0xbad2,(y,x),cs_image_base=0xae10,far=False)
   compare(state(),('invalidate',n))
  print('TH05图块失效通过8192组',flush=True)
  for n in range(896):
   setup(n);m.u.mem_write(0xa8000,bytes((i*29+i//80*17+n*11)%256 for i in range(32768)))
   if n<64:entry=0xbbec
   elif n<384:entry=0xbdae
   else:entry=0xbc6e;m.byte(0x34f6,n%16+1)
   m.call(entry,cs_image_base=0xae10,far=False,budget=1000000);compare(state()+bytes(m.u.mem_read(0xa8000,32768)),('copy',n))
  print('TH05全图/脏块/滚动复制通过896组',flush=True)
  for n in range(256):
   setup(n);raw=bytes(255 if n%4==0 else 0 if n%4==1 else(i*29+n*11)%256 for i in range(2048));m.u.mem_write(0x60000,raw);m.word(0x4448,0x6000);m.word(0xc692,0x6000)
   m.call(0xf9ec if n%2==0 else 0xf968,(n%16,),cs_image_base=0xae10,far=False,budget=1000000);compare(state()+b''.join(events),('bb',n))
  assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
 finally:
  if process.poll()is None:process.terminate();process.wait()
 files=[Path(__file__),ROOT/'tools/official-six/check_th05_tiles.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_tiles.lua',*(a.repo/'src/main/tile'/n for n in('invalidate_around.asm','render_all.asm','redraw.asm','copy_scroll_strip.asm','bb_mask_family.asm'))]
 report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,invalidation_cases=8192,copy_cases=896,bb_cases=256,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN完整图块失效、全图、脏块、滚动条及BB位图入口；比较1600字节脏图、尺寸/列临时字段、32768字节实际显存复制结果、BB绘制顺序。EGC控制器和GRCG图块着色为显式服务边界；全对象失效收集已由各子系统独立对照，不替代最终原生画面。')
 (ROOT/'tools/official-six/verification-th05-tiles.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN图块通过9344组')
if __name__=='__main__':main()
