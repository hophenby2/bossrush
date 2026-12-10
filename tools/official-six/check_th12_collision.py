#!/usr/bin/env python3
"""TH12 三种判定与原 EXE 对照；中弹入口只捕获，不替代原几何/状态门。"""
import argparse,hashlib,itertools,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local K=dofile('mod/GAME/original/12/collision.lua')
for _,v in ipairs(dofile(arg[1]))do
 local entered=0;local c={player={x=0,y=400,state=v.state,half_size=v.radius*.5},flags=v.flags,grace={current=v.grace},dialogue=v.dialogue,host={contact=function(c)entered=entered+1;c.player.state=4;c.grace.current=6 end}}
 local n
 if v.kind==0 then n=K.circle(c,v.x,v.y,v.width)
 elseif v.kind==1 then n=K.rectangle(c,v.x,v.y,v.width,v.length)
 else n=K.rotated(c,v.x,v.y,v.angle,v.width,v.length)end
 print(n..' '..entered..' '..c.player.state..' '..c.grace.current)
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    owner=o.scratch;config=owner+0x10000;position=owner+0x11000;extent=owner+0x12000;host=owner+0x20000
    o.pack(0x4b4514,'I',owner);o.pack(0x4b43e4,'I',host);o.pack(owner+0xa2c,'I',config);o.pack(owner+0x97c,'2f',0,400)
    o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    entered=[0]
    def contact(uc,address,size,user):
        entered[0]+=1;o.pack(owner+0xa28,'i',4);o.pack(owner+0xc404,'i',6)
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];uc.reg_write(REGISTERS['esp'],sp+4);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,contact,begin=0x438370,end=0x438370)
    cases=[];expected=[]
    domains=itertools.product(range(3),(2,3,3.5),(0,1,2,3,4),(0,2),(0,6),(False,True),(-48,-24,-8,-1,0,1,8,24,48))
    for kind,radius,state,flags,grace,dialogue,x in domains:
        for y in (376,400,424):
            c=dict(kind=kind,radius=radius,state=state,flags=flags,grace=grace,dialogue=dialogue,x=x,y=y,angle=.75,width=8,length=64);cases.append(c)
            o.pack(owner+0xa28,'i',state);o.pack(owner+0xc414,'I',flags);o.pack(owner+0xc404,'i',grace);o.pack(host+0x6d30,'I',int(dialogue))
            o.pack(config+4,'f',radius);o.pack(owner+0x9e4,'2f',radius*.5,radius*.5)
            o.pack(owner+0x9cc,'3f',-radius*.5,400-radius*.5,-5);o.pack(owner+0x9d8,'3f',radius*.5,400+radius*.5,5)
            o.pack(position,'3f',x,y,0);o.pack(extent,'2f',8,64);entered[0]=0
            if kind==0:result=o.call(0x437980,args=(struct.unpack('<I',struct.pack('<f',8))[0],),eax=position)
            elif kind==1:result=o.call(0x437810,eax=extent,ecx=position)
            else:result=o.call(0x437a80,args=struct.unpack('<3I',struct.pack('<3f',.75,8,64)),eax=position)
            expected.append([result,entered[0],o.unpack(owner+0xa28,'i')[0],o.unpack(owner+0xc404,'i')[0]])
    with tempfile.TemporaryDirectory(prefix='th12-collision-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for i,(left,line)in enumerate(zip(expected,actual)):assert left==list(map(int,line.split())),(i,cases[i],left,line)
    receipt={'exe_sha256':identity['sha256'],'cases':len(cases),'native_functions':['0x437810','0x437980','0x437a80'],
        'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/12/collision.lua').read_bytes()).hexdigest(),
        'scope':'三角色的三种接触几何、状态0..4、控制锁、对话、无敌门及中弹通知；438370只捕获入口并置中弹/无敌字段，不包含死亡动画、整游戏或像素验收'}
    (ROOT/'tools/official-six/verification-th12-collision.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 判定差分',len(cases),'组通过')
if __name__=='__main__':main()
