#!/usr/bin/env python3
"""TH16完整413860：普通子弹派生两类激光的创建字节。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local B=dofile('mod/GAME/original/16/bullets.lua');local P=dofile('mod/GAME/original/16/laser_packets.lua');local G=dofile('mod/GAME/original/16/emitters.lua')
local V=dofile('mod/GAME/original/modern_vm.lua')
for _,c in ipairs(dofile(arg[1]))do
 local r=ffi.new(G.Record);local x=r.ex[c.cursor];for k,v in pairs(c.ex)do x[k]=v end
 for k,v in pairs(c.next)do r.ex[c.cursor+1][k]=v end
 local b={record=r,command_index=c.cursor,ex_flags=0,speed=2.5,angle=V.f32(.7),x=12.25,y=64.5,z=.125,strings={}}
 local pool={animation={},host={aim=function(p)return V.f32(math.atan2(V.f32(400-p.y),V.f32(-p.x)))end,event=function(name,packet)
  assert(name==(c.kind==0 and'laser_line'or'laser_infinite'));local p=P.from_transform(c.kind,packet)
  local bytes=ffi.string(p,ffi.sizeof(p));local out={};for i=1,#bytes do out[i]=string.format('%02x',bytes:byte(i))end;print(table.concat(out))
 end}}
 B.commands(pool,b,1);assert(b.command_index==c.cursor+2)
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);b=o.scratch;player=b+0x10000
    o.pack(0x4a6ef8,'I',player);o.pack(player+0x610,'3f',0,400,0);captured=[];manager=b+0x20000;heap=b+0x30000;o.pack(0x4a6ee0,'I',manager)
    def allocate(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];pop=0;value=heap
        if address!=0x4749ac:
            p=o.unpack(sp+4,'I')[0];kind=0 if address==0x431b30 else 1;captured.append((kind,o.read(p,0x358 if kind==0 else 0x378)));pop=4;value=0
        uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for addr in(0x4749ac,0x431b30,0x435050):o.uc.hook_add(UC_HOOK_CODE,allocate,begin=addr,end=addr)
    cases=[];expected=[]
    for kind,cursor,angle,speed,first in itertools.product(range(2),(0,7),(-999990,999990,7.4),(-999990,-2,4.125),(0,7)):
        ex=dict(type=0x8000000,a=kind,b=8,c=2,d=0 if kind==0 else (first<<8)|0x84,r=angle,s=speed,m=12,n=160)
        next=dict(type=0,a=-1 if kind==0 else 32,b=-1 if kind==0 else 48,c=first if kind==0 else 180,d=60,r=420 if kind==0 else 12,s=12 if kind==0 else 16,m=16,n=0)
        c=dict(kind=kind,cursor=cursor,ex=ex,next=next);cases.append(c);o.write(b,bytes(0x1500));o.pack(b+0xc20,'3f',12.25,64.5,.125);o.pack(b+0xc38,'2f',2.5,.7);o.pack(b+0xc60,'i',cursor)
        for i,e in enumerate((ex,next)):
            o.pack(b+0xc88+(cursor+i)*0x2c,'4f4iIiI',*(e.get(k,0)for k in('r','s','m','n','a','b','c','d','type','slot','string_id')))
        o.write(manager,bytes(0x610));o.pack(manager+0x5e0,'3I',manager+0xc,0,0x10000)
        captured.clear();o.call(0x413860,ecx=b);assert len(captured)==1 and captured[0][0]==kind;assert o.unpack(b+0xc60,'i')[0]==cursor+2;expected.append(captured[0][1].hex())
    with tempfile.TemporaryDirectory(prefix='th16-laser-transform-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for i,(got,want)in enumerate(zip(actual,expected)):assert got==want,(i,cases[i],[(k//2,got[k:k+2],want[k:k+2])for k in range(0,len(want),2)if got[k:k+2]!=want[k:k+2]][:12])
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),bytes=sum(len(x)//2 for x in actual),
      scope='完整413860派生直线/无限激光，当前/瞄准/指定角与速度、两记录游标、EX整块复制及全部参数字节；执行原构造器，堆分配和两类initialize为显式边界，不含创建后生命周期、取消派生弹分支和像素。',
      code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in('bullets.lua','laser_packets.lua')})
    (ROOT/'tools/official-six/verification-th16-laser-transform.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16子弹派生激光原EXE逐字节通过',len(cases),'组',receipt['bytes'],'字节')
if __name__=='__main__':main()
