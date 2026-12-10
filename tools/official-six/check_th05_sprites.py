#!/usr/bin/env python3
"""真实TH05 BFNT、原MAIN的master/tiny精灵入口与正式光栅器四平面核对。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_CX,UC_X86_REG_DX,UC_X86_REG_ES,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
from pc98_grcg_machine import Grcg
ROOT=Path(__file__).resolve().parents[2]
def w(*v):return struct.pack('<'+'H'*len(v),*[n%65536 for n in v])
def decode(raw,image):
 width,height,first,last=struct.unpack_from('<4H',raw,8);at=32+struct.unpack_from('<H',raw,28)[0]+(48 if raw[5]&128 else 0);at+=image*width*height//2;pixels=[]
 for v in raw[at:at+width*height//2]:pixels.extend((v>>4,v&15))
 planes=[bytearray(width*height//8)for _ in range(5)]
 for y in range(height):
  for x in range(width):
   n=pixels[y*width+x];b=y*(width//8)+x//8;mask=128>>(x%8)
   if n:planes[0][b]|=mask
   for p in range(4):
    if n&(1<<p):planes[p+1][b]|=mask
 return width,height,b''.join(planes)
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args();head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
 folder=Path(tempfile.mkdtemp(prefix='th05-sprites-'));names=('REIMU.BFT','MIKO32.BFT','MIKO16.BFT','ST04.BB1')
 code='local A=dofile("mod/GAME/original/pc98/th05_assets.lua");local a=A.new();for i=2,#arg do local f=assert(io.open(arg[1].."/"..arg[i],"wb"));f:write(A.read(a,arg[i]));f:close()end'
 subprocess.run(['luajit','-e',code,'-',str(folder),*names],input='',cwd=ROOT,check=True,text=True);assets={n:(folder/n).read_bytes()for n in names};rows=[]
 for op in range(9):
  name=names[2 if op in(5,7)else 1 if op in(2,6)else 3 if op==8 else 0]
  raw=assets[name];first,last=struct.unpack_from('<2H',raw,12)
  images=(0,last-first)if op!=7 else(136,139)
  for image in images:
   for left in(32,39,48,55):
    for top in((0,16,340,392)if op in(1,4,5,6)else(-32,0,16,350)if op==8 else(16,160)):
     rows.append((op,name,image,left,top,int(op in(5,6)),(0xc9,0xc8,0xffc0)[len(rows)%3]))
 path=folder/'fixtures.txt';path.write_text(''.join(' '.join(map(str,row))+'\n'for row in rows));m=Machine(a.main);g=Grcg(m);m.write(0x36c,w(32,383,415,16,367,383,0xa850,367*80));m.word(0x268c,0x6000);m.word(0x6dc,0x6400);m.word(0x6de,1);trace=hashlib.sha256();coverage={}
 process=subprocess.Popen(['luajit','tools/official-six/check_th05_sprites.lua',str(path)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
 try:
  for n,row in enumerate(rows):
   op,name,image,left,top,convert,plane=row;width,height,data=decode(assets[name],image);m.u.mem_write(0x60000,data+bytes(8192-len(data)));m.u.mem_write(0x64000,bytes(8192));m.word(0x2a8c,width//8*256+height);m.u.reg_write(UC_X86_REG_EFLAGS,2)
   if convert:m.call(0x35a2,(0,),budget=1000000)
   g.reset(n);g.mode=192 if op in(5,6,7)else 0;g.tiles=[(n*13+p*53)%256 for p in range(4)];m.u.reg_write(UC_X86_REG_ES,0xa800)
   if op in(5,6):m.u.reg_write(UC_X86_REG_AX,left);m.u.reg_write(UC_X86_REG_DX,top);m.call(0xc07c if op==5 else 0xbf62,(0,),cs_image_base=0xae10,far=False,budget=1000000)
   elif op==7:m.u.reg_write(UC_X86_REG_CX,left);m.u.reg_write(UC_X86_REG_AX,top);m.call(0xc21e,(0,),cs_image_base=0xae10,far=False,budget=1000000)
   elif op in(3,4):m.call(0x2ada if op==3 else 0x2e1a,(left,top,0,0,0xffc0 if op==3 else plane),budget=1000000)
   else:m.call({0:0x33f0,1:0x2fe0,2:0x2048,8:0x31fc}[op],(left,top,0),budget=1000000)
   actual=process.stdout.read(32768*4+5);assert len(actual)==32768*4+5,process.stderr.read().decode();expected=g.bytes()+bytes([g.mode,*g.tiles])
   if actual!=expected:
    (folder/'expected.bin').write_bytes(expected);(folder/'actual.bin').write_bytes(actual);raise ValueError(dict(case=n,input=row,first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),folder=str(folder)))
   trace.update(expected);coverage[op]=coverage.get(op,0)+1
   if n%32==31:print('TH05精灵',n+1,'/',len(rows),'组四平面一致',flush=True)
  assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
 finally:
  if process.poll()is None:process.terminate();process.wait()
 files=[Path(__file__),ROOT/'tools/official-six/check_th05_sprites.lua',ROOT/'tools/official-six/pc98_grcg_machine.py',ROOT/'mod/GAME/original/pc98/th05_raster.lua',ROOT/'mod/GAME/original/pc98/th05_assets.lua',ROOT/'mod/GAME/original/pc98/th04_sprites.lua']
 report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,cases=len(rows),coverage=coverage,trace_sha256=trace.hexdigest(),compared_bytes=len(rows)*32768*4,sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN真实super_put/roll/large/white/roll_1plane、tiny16/32、mono16与super_put_rect；原BFNT输入经实际master tiny转换，比较四平面最终显存，包含两倍放大、非字节对齐、400行滚动与裁切。GRCG按公开硬件控制位模拟，不替代整局原生图像。')
 (ROOT/'tools/official-six/verification-th05-sprites.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN精灵通过',len(rows),'组')
if __name__=='__main__':main()
