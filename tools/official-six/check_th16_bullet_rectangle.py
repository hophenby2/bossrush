#!/usr/bin/env python3
"""实际416E20的2000槽矩形Bomb取消范围，保留完整直径与街机区二次裁剪。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_XMM3
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local B=dofile('mod/GAME/original/16/bullets.lua')
for _,c in ipairs(dofile(arg[1]))do
 local out={};local p={slots=c.bullets}
 B.cancel=function(_,b,mode)out[#out+1]=b.index;out[#out+1]=mode end
 B.clear_rectangle(p,c.pos,c.size,c.angle,c.mode,1);print(table.concat(out,' '))
end
'''
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def bits(n):return struct.unpack('<I',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    manager=0x5000000;o.uc.mem_map(manager,0xa00000);o.pack(0x4a6dac,'I',manager);bullets=manager+0x9c;pos=o.scratch;size=pos+0x100;events=[]
    def cancel(uc,address,length,user):
        pointer=uc.reg_read(REGISTERS['ecx']);index=(pointer-bullets)//0x1478+1;assert pointer==bullets+(index-1)*0x1478 and 1<=index<=2000
        sp=uc.reg_read(REGISTERS['esp']);ret,mode=o.unpack(sp,'2I');events.extend((index,mode));uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+8);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,cancel,begin=0x416840,end=0x416840);cases=[];expected=[]
    for n in range(256):
        c=dict(pos=dict(x=f((n%11-5)*21.125),y=f(224+(n%7-3)*32.25),z=0),size=dict(x=f((n%5+1)*83.125),y=f((n%9+1)*17.25),z=0),angle=f((n%17-8)*.1875),mode=(0,1,5)[n%3],bullets=[])
        for index in range(1,97):
            b=dict(index=index,state=(index+n)%5,invuln=int((index+n)%13==0),scale=f((.25,1,1.75)[index%3]),hitbox_diameter=f((2.4,8,32)[(index//3)%3]),x=f((index%13-6)*42.125+(n%3)*.25),y=f((index//13-1)*87.25+(n%5)*.125));c['bullets'].append(b);pointer=bullets+(index-1)*0x1478
            o.pack(pointer+0xc72,'H',b['state']);o.pack(pointer+0x24,'i',b['invuln']);o.pack(pointer+0x141c,'f',b['scale']);o.pack(pointer+0xc40,'f',b['hitbox_diameter']);o.pack(pointer+0xc20,'2f',b['x'],b['y'])
        o.pack(pos,'3f',*c['pos'].values());o.pack(size,'3f',*c['size'].values());o.uc.reg_write(UC_X86_REG_XMM3,bits(c['angle']));events.clear();result=o.call(0x416e20,args=(pos,size,c['mode']),budget=2000000);assert result==0
        cases.append(c);expected.append(list(events))
    with tempfile.TemporaryDirectory(prefix='th16-bullet-rect-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for n,(line,want)in enumerate(zip(actual,expected)):assert list(map(int,line.split()))==want,(n,line,want)
    files=('mod/GAME/original/16/bullets.lua','mod/GAME/original/16/collision_geometry.lua');receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),cancelled_calls=sum(len(x)//2 for x in expected),max_absolute_error=0,
        scope='完整416E20及真实403D30碰撞，2000槽扫描、五状态、保护、缩放完整直径、旋转矩形和街机区二次裁剪；416840实际取消副作用为显式记录边界，不含掉落、ANM、激光或整游戏。',code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files})
    (ROOT/'tools/official-six/verification-th16-bullet-rectangle.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16矩形Bomb消弹原EXE对照通过',len(cases),'组、',receipt['cancelled_calls'],'次取消请求')
if __name__=='__main__':main()
