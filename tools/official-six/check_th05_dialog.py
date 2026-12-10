#!/usr/bin/env python3
"""原MAIN完整dialog_run逐请求对照，覆盖九个真实TX2、四机体、无键及持续按键。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from unicorn.x86_const import UC_X86_REG_AX,UC_X86_REG_EFLAGS
from th05_original_machine import Machine,MAIN_SHA
ROOT=Path(__file__).resolve().parents[2]
def w(*v):return struct.pack('<'+'H'*len(v),*[n%65536 for n in v])
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--repo',type=Path,required=True);a=p.parse_args()
 head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='9cf452a093da15cb34f3f08092d1b464cf40d282'
 code='local A=dofile("mod/GAME/original/pc98/th05_assets.lua");local a=A.new();for i=0,8 do local id=i<7 and i or i+1;local raw=A.read(a,string.format("_DM%02d.TX2",id));io.write(raw:gsub(".",function(c)return string.format("%02x",c:byte())end),"\\n")end'
 raw_files=[bytes.fromhex(line)for line in subprocess.check_output(['luajit','-e',code],cwd=ROOT,text=True).splitlines()]
 fixtures=[]
 for index,raw in enumerate(raw_files):
  for char in range(4):
   start,end=struct.unpack_from('<HH',raw,char*2);part=raw[start:end]
   for held in(0,32):fixtures.append((index if index<7 else 3,char,held,part))
 # 覆盖真实文本未必使用的白入/白出、坐标高位、无头像以及正文未知字节。
 synthetic=bytes([0,2,255,3])+b'TEST.BFT\0'+bytes([5])+b'$\0'+bytes([6])+w(-32,399)+bytes([255,9,1,10,2,1,13,0x82,0xa0,11,12,7,7,0x21,255,14,255])
 for held in(0,32):fixtures.append((0,3,held,synthetic))
 folder=Path(tempfile.mkdtemp(prefix='th05-dialog-fixtures-'));path=folder/'scripts.bin';path.write_bytes(b''.join(w(st,ch,key,len(raw))+raw for st,ch,key,raw in fixtures))
 m=Machine(a.main);events=[];held=[0]
 def string(offset,segment):
  ptr=segment*16+offset;out=bytearray()
  while(v:=m.u.mem_read(ptr,1)[0]):out.append(v);ptr+=1;assert len(out)<8192
  return bytes(out)
 def text(q):
  attr,offset,segment,y,x=q;raw=string(offset,segment);events.append(b'j'+w(x,y,attr,len(raw))+raw)
 m.service(0x2598,text,10)
 for at,tag in((0x2540,b'c'),(0x1d7a,b'g')):m.service(at,lambda q,tag=tag:events.append(tag+w(*reversed(q))),8)
 m.service(0x24a8,lambda q:events.append(b'b'+w(*reversed(q))),10)
 m.service(0x2df0,lambda q:events.append(b'x'+w(*reversed(q))),4)
 def load(q):raw=string(q[0],q[1]).lower();events.append(b'f'+w(len(raw))+raw)
 m.service(0x2d16,load,4);m.service(0x35a2,lambda q:events.append(b't'+w(q[0])),2)
 def music(q):raw=string(q[1],q[2]).lower();events.append(b'm'+w(q[0],len(raw))+raw)
 m.service(0x14ea4,music,6);m.service(0x14f5c,lambda q:events.append(b'k'+w(q[0])),2)
 m.service(0x2fe0,lambda q:events.append(b's'+w(*reversed(q))),6)
 for at,tag in((0x276a,b'o'),(0x272a,b'i')):m.service(at,lambda q,tag=tag:events.append(tag+w(q[0])),2)
 m.service(0x15102,lambda q:events.append(b'd'+w(q[0])),2)
 def sense(q):m.word(0x3064,held[0]);m.u.reg_write(UC_X86_REG_AX,held[0])
 m.service(0x14fc2,sense,0);m.service(0x14fca,sense,0);m.service(0x150d8,lambda q:events.append(b'w'+w(q[0])),2)
 def face(q):
  face,top,left=q
  if face!=255:events.append(b'l'+w(int.from_bytes(m.read(0xc660,2),'little'),face))
  events.append(b'd'+w(1));events.append(b'u'+w(left,top))
  if face!=255:events.extend((b'p'+w(left,top),b'z'))
 m.service(0x13f0f,face,6,far=False)
 process=subprocess.Popen(['luajit','tools/official-six/check_th05_dialog.lua',str(path)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE);trace=hashlib.sha256();compared=0;segments=0
 try:
  for number,(stage,char,key,raw)in enumerate(fixtures):
   held[0]=key;m.byte(0x576e,stage);m.byte(0x5773,char);m.write(0xc658,w(0,0x6000));m.write(0xc65c,bytes(6));m.write(0x1ef3,bytes(3));m.u.mem_write(0x60000,raw+bytes(16))
   offset=0
   # 同一游标依次运行战前与战后区段，直到TX2机体区段用尽。
   while offset<len(raw):
    events.clear();m.u.reg_write(UC_X86_REG_EFLAGS,2);m.call(0x13d4a,cs_image_base=0xae10,far=False,budget=20000000)
    pointer=int.from_bytes(m.read(0xc658,2),'little');expected=w(pointer)+m.read(0xc65c,6)+b''.join(events)
    prefix=process.stdout.read(4);assert len(prefix)==4,process.stderr.read().decode();actual=process.stdout.read(struct.unpack('<I',prefix)[0])
    if actual!=expected:
     (folder/'expected.bin').write_bytes(expected);(folder/'actual.bin').write_bytes(actual);raise ValueError(dict(fixture=number,stage=stage,char=char,key=key,offset=offset,pointer=pointer,length=(len(actual),len(expected)),first_difference=next((i for i,(x,y)in enumerate(zip(actual,expected))if x!=y),None),folder=str(folder)))
    trace.update(expected);compared+=len(expected);segments+=1;assert pointer>offset;offset=pointer
  assert not process.stdout.read();assert process.wait()==0,process.stderr.read().decode()
 finally:
  if process.poll()is None:process.terminate();process.wait()
 files=[Path(__file__),ROOT/'tools/official-six/check_th05_dialog.lua',ROOT/'tools/official-six/th05_original_machine.py',ROOT/'mod/GAME/original/pc98/th05_dialog.lua',a.repo/'src/main/dialog/run.inl',a.repo/'src/main/dialog/opcode.inl',a.repo/'src/main/dialog/runtime.hpp',a.repo/'src/shared/hardware/input_sense.asm']
 report=dict(passed=True,main_sha256=MAIN_SHA,upstream_commit=head,fixtures=len(fixtures),segments=segments,compared_bytes=compared,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='实际原MAIN dialog_run、dialog_op、Extra清理分支、文字擦除和overlay_wipe；比较TX2游标、正文坐标/侧别及全部有序素材/音乐/文字/外字/延迟请求，覆盖持续按键无逐字等待。字体像素、白色淡变和头像装载内部另作服务边界。')
 (ROOT/'tools/official-six/verification-th05-dialog.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH05原MAIN对话通过',len(fixtures),'组',segments,'区段')
if __name__=='__main__':main()
