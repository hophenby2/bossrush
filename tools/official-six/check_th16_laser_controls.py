#!/usr/bin/env python3
"""TH16真实41DCB0：激光ID控制、空ID参数读取及按ID全消。"""
import argparse,hashlib,itertools,json,struct,subprocess,tempfile
from pathlib import Path
from th16_actor_oracle import ActorOracle
from pe32_oracle import REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local ffi=require('ffi');local P=dofile('mod/GAME/original/16/laser_packets.lua');local M=dofile('mod/GAME/original/16/laser_manager.lua');local V=dofile('mod/GAME/original/modern_vm.lua')
for _,c in ipairs(dofile(arg[1]))do
 local cancels=0;local m=M.new({types={}});local list={}
 for i=1,4 do local kind=(i-1)%2;local l={kind=kind,id=i<3 and 101 or 102,state=2,position={x=12,y=64,z=.25},angle=.5,length=3,width=12,inner=ffi.new(P.types[kind]),
  methods={cancel=function(l,mode,skip)assert(mode==0 and skip==0);l.state=1;cancels=cancels+1 end}}
  l.previous=m.last;if m.last then m.last.next=l else m.first=l end;m.last=l;list[i]=l
 end
 local v=V.new({game=16,programs={main={}}},'main',{});v.memory[0].i=c.id;v.memory[1].f=4.25;v.memory[2].f=-8.5
 assert(P.command({},v,c.row,{}, {laser_find=function(id)return M.find(m,id)end}))
 local out={cancels}
 for _,l in ipairs(list)do
  for _,n in ipairs({l.id,l.state,l.position.x,l.position.y,l.position.z,l.angle,l.length,l.width})do out[#out+1]=string.format('%.17g',n)end
  local bytes=ffi.string(l.inner,32);local hex={};for i=1,#bytes do hex[i]=string.format('%02x',bytes:byte(i))end;out[#out+1]=table.concat(hex)
 end;print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=ActorOracle(identity);manager=o.scratch+0x98000;nodes=o.scratch+0xa0000;o.pack(0x4a6ee0,'I',manager);o.pack(o.data+0x44b8,'I',o.full);calls=0
    def cancel(uc,address,size,user):
        nonlocal calls
        sp=uc.reg_read(REGISTERS['esp']);ret,mode,skip=o.unpack(sp,'3I');assert mode==skip==0;calls+=1;o.pack(uc.reg_read(REGISTERS['ecx'])+0x10,'i',1)
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+12);uc.reg_write(REGISTERS['eip'],ret)
    for addr in(0x434cd0,0x436c70):o.uc.hook_add(UC_HOOK_CODE,cancel,begin=addr,end=addr)
    cases=[];expected=[]
    for op,id,variable in itertools.product((*range(704,711),714),(0,101,102,999),(False,True)):
        argc=3 if op in(704,705)else 1 if op==710 else 2
        args=[dict(type='i',**{'var'if variable else'value':0 if variable else id})]
        for i in range(1,argc):args.append(dict(type='i'if op==714 else'f',**{'var'if variable else'value':i*4 if variable else 4 if op==714 else 4.25 if i==1 else -8.5}))
        row=dict(op=op,args=args);c=dict(op=op,id=id,row=row);cases.append(c);calls=0;o.write(manager,bytes(0x610));o.pack(manager+0x14,'I',nodes)
        for i in range(4):
            p=nodes+i*0x2000;o.write(p,bytes(0x1b20));o.pack(p,'3I',0x4923b8 if i%2 else 0x492424,manager+0xc if i==0 else p-0x2000,p+0x2000 if i<3 else 0)
            o.pack(p+0x10,'i',2);o.pack(p+0x54,'3f',12,64,.25);o.pack(p+0x6c,'5f',.5,0,12,3,0);o.pack(p+0x80,'i',101 if i<2 else 102)
        o.pack(o.context+12,'iff',id,4.25,-8.5);o.pack(o.context+0x1010,'i',0)
        o.pack(o.code,'iHHHBBI',0,op,16+4*argc,(1<<argc)-1 if variable else 0,255,argc,0)
        for i,arg in enumerate(args):o.pack(o.code+16+i*4,arg['type'],arg.get('var',arg.get('value')))
        try:assert o.call(0x41dcb0,ecx=o.data)==0
        except Exception as e:raise RuntimeError((c,hex(o.uc.reg_read(REGISTERS['eip']))))from e
        out=[str(calls)]
        for i in range(4):
            p=nodes+i*0x2000;out.extend(str(n)for n in(o.unpack(p+0x80,'i')[0],o.unpack(p+0x10,'i')[0],*o.unpack(p+0x54,'3f'),o.unpack(p+0x6c,'f')[0],o.unpack(p+0x78,'f')[0],o.unpack(p+0x74,'f')[0]));out.append(o.read(p+0x5d4,32).hex())
        expected.append(out)
    with tempfile.TemporaryDirectory(prefix='th16-laser-controls-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for i,(line,want)in enumerate(zip(actual,expected)):
        got=line.split();assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(got,want)):assert x==y if field%9==0 and field>0 else float(x)==float(y),(i,cases[i],field,x,y)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),scope='真实41DCB0、41AA40及基类空BeamFlag；704至710/714、两种实参、重复ID/空ID/缺失ID、指针偏移写入和按ID全消；cancel虚函数为显式边界，不含各类取消内部和绘制。',code_sha256={'laser_packets.lua':hashlib.sha256((ROOT/'mod/GAME/original/16/laser_packets.lua').read_bytes()).hexdigest()})
    (ROOT/'tools/official-six/verification-th16-laser-controls.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16激光控制原EXE通过',len(cases),'组')
if __name__=='__main__':main()
