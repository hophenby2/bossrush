#!/usr/bin/env python3
"""原MAIN实际图元写入通过PC-98 GRCG四平面，与正式光栅器整页比较。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn import UC_HOOK_MEM_WRITE
from unicorn.x86_const import UC_X86_REG_ES,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*v):return struct.pack('<'+'H'*len(v),*[n%65536 for n in v])
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
 m=Machine(a.main);m.write(0x36c,w(32,383,415,16,367,383,0xa850,367*80));planes=[bytearray(32768)for _ in range(4)];mode=[192];tiles=[0]*4;trace=hashlib.sha256();coverage=[0]*4
 def write(u,access,address,size,value,user):
  offset=address-0xa8000
  if offset<0 or offset+size>32768:return
  for byte in range(size):
   mask=value>>(byte*8)&255
   for plane in range(4):
    if not(mode[0]&(1<<plane)):planes[plane][offset+byte]=(planes[plane][offset+byte]&(~mask&255))|(tiles[plane]&mask)
 m.u.hook_add(UC_HOOK_MEM_WRITE,write,None,0xa8000,0xaffff)
 process=subprocess.Popen(['luajit','tools/official-six/check_th05_color_planes.lua'],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
 try:
  for i in range(1024):
   prefix=process.stdout.read(2);assert len(prefix)==2,process.stderr.read().decode();raw=process.stdout.read(struct.unpack('<H',prefix)[0]);actual=process.stdout.read(32768*4);args=struct.unpack('<'+'h'*(len(raw)//2),raw);kind=args[0]
   mode[0]=192+i//4%16
   for p in range(4):planes[p][:]=bytes((byte*29+p*37+i*11)%256 for byte in range(32768));tiles[p]=(i*13+p*53)%256
   m.u.reg_write(UC_X86_REG_EFLAGS,2);m.u.reg_write(UC_X86_REG_ES,0xa800)
   if kind==0:
    count=args[1]
    if count:m.u.mem_write(0x60000,raw[4:]);m.call(0x18b4,(0x6000,0,count),budget=1000000)
   else:m.call((0,0x1716,0x10ae,0x100e)[kind],tuple(args[1:]),budget=1000000)
   expected=b''.join(planes)
   if actual!=expected:
    folder=Path(tempfile.mkdtemp(prefix='th05-color-planes-mismatch-'));(folder/'expected.bin').write_bytes(expected);(folder/'actual.bin').write_bytes(actual);raise ValueError(dict(case=i,input=args,first_difference=next((j for j,(x,y)in enumerate(zip(actual,expected))if x!=y),None),folder=str(folder)))
   trace.update(raw);trace.update(expected);coverage[kind]+=1
   if i%128==127:print('TH05 GRCG色平面',i+1,'/1024组一致',flush=True)
  assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
 finally:
  if process.poll()is None:process.terminate();process.wait()
 files=[Path(__file__),ROOT/'tools/official-six/check_th05_color_planes.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_raster.lua',ROOT/'mod/GAME/original/pc98/th05_graphics.lua']
 report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,cases=1024,coverage=coverage,compared_bytes=1024*32768*4,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN凸多边形、线、圆和实心圆真实显存写入，按GRCG RMW控制位合成四平面；覆盖全部16种平面选择及非均匀8点瓦片寄存器。正式th05_raster输出整页四平面逐字节一致，不把单色覆盖掩码当作最终颜色证明。精灵/位图/EGC及设备音频另验。')
 (ROOT/'tools/official-six/verification-th05-color-planes.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN GRCG色平面通过1024组')
if __name__=='__main__':main()
