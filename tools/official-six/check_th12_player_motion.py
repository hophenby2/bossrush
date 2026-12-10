#!/usr/bin/env python3
"""把 TH12 自机固定点移动、快慢切换及子机追随逐帧与原 EXE 比较。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local M=dofile('mod/GAME/original/12/player_motion.lua')
for _,c in ipairs(dofile(arg[1]))do
 local p=M.new(c.selection,c.power,{event=function()return true end});p.secondary_time=c.secondary;p.controls_enabled=c.enabled;p.multiplier=c.multiplier
 M.quantize(p,c.x,c.y)
 for _,step in ipairs(c.steps)do
  if step.power then p.power=step.power;M.refresh(p)end
  local k=step.keys;local bit=require('bit')
  M.move(p,{up=bit.band(k,16)~=0,down=bit.band(k,32)~=0,left=bit.band(k,64)~=0,right=bit.band(k,128)~=0,slow=bit.band(k,8)~=0},c.scale)
  local out={p.fixed_x,p.fixed_y,p.direction,p.focused and 1 or 0,p.previous_x,p.previous_y,p.movement[1],p.movement[2],p.remembered[1],p.remembered[2],p.option_count}
  for _,o in ipairs(p.options)do for _,v in ipairs({o.active,o.position[1],o.position[2],o.x,o.y,o.refresh and 1 or 0})do out[#out+1]=v end end
  for i,n in ipairs(out)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe']
    o=PE32Oracle(identity['path'],identity['sha256']);owner=o.scratch;data=owner+0x20000;active=owner+0x30000;out=owner+0x40000
    manager=0x10000000;o.uc.mem_map(manager,0x900000);o.pack(0x4ce8cc,'I',manager);o.pack(0x4b43c8,'I',manager);o.pack(0x4b43dc,'I',active)
    next_id=[1]
    def capture(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0]
        if address==0x41c6a0:
            destination=o.unpack(sp+4,'I')[0];o.pack(destination,'I',next_id[0]);next_id[0]+=1;result=destination;count=2
        elif address==0x4615a0:
            destination=o.unpack(sp+8,'I')[0];o.pack(destination,'I',next_id[0]);next_id[0]+=1;result=destination;count=4
        else:result,count=0,{0x454d10:2,0x461970:1,0x461920:1}[address]
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for address in (0x41c6a0,0x4615a0,0x454d10,0x461970,0x461920):o.uc.hook_add(UC_HOOK_CODE,capture,begin=address,end=address)
    cases=[]
    for selection in range(6):
        for power in (0,100,200,300,400):
            for scale in (.5,.995,1,1.5):
                steps=[]
                for frame in range(256):
                    step={'keys':((frame*73)%256)&0xf8}
                    if frame in (64,128,192):step['power']=(power+frame//64*100)%500
                    steps.append(step)
                cases.append(dict(selection=selection,power=power,scale=scale,secondary=0 if power==0 else 8,
                    enabled=power!=100,multiplier=.73125 if power==200 else 1,x=181.75,y=428.5,steps=steps))
    expected=[]
    for c in cases:
        o.write(owner,bytes(0xc59c));character=c['selection']//2;name=f"pl{character:02}{chr(97+c['selection']%2)}"
        sht=(a.inputs/'th12'/f'{name}.sht').read_bytes();o.write(data,sht)
        o.pack(owner+0xa2c,'I',data);o.pack(owner+0x990,'4i',*[int(n*128)for n in struct.unpack_from('<4f',sht,0x10)])
        o.pack(owner+0x988,'2i',int(c['x']*128),int(c['y']*128));o.pack(owner+0x97c,'2f',c['x'],c['y'])
        o.pack(owner+0xa48,'i',c['secondary']);o.pack(active+0x70,'i',int(c['enabled']));o.pack(owner+0xc3fc,'i',30)
        o.pack(owner+0x825c,'f',c['multiplier']);o.pack(0x4b2ed0,'f',c['scale'])
        o.pack(0x4b0c90,'2i',character,c['selection']%2);o.pack(0x4b0c48,'i',c['power']);o.pack(0x4b0cd0,'2i',400,100)
        o.call(0x4385b0,args=(owner,))
        for i in range(8):o.pack(owner+0x8258+i*0xe4+0xdc,'I',1)
        for step in c['steps']:
            if 'power'in step:o.pack(0x4b0c48,'i',step['power']);o.call(0x4385b0,args=(owner,))
            o.pack(0x4d49d0,'I',step['keys'])
            try:o.call(0x4364f0,edi=owner)
            except Exception as e:raise AssertionError((c['selection'],c['power'],step,hex(o.uc.reg_read(REGISTERS['eip']))))from e
            row=[*o.unpack(owner+0x988,'2i'),o.unpack(owner+0xa1c,'i')[0],o.unpack(owner+0xc598,'i')[0],
                *o.unpack(owner+0xa14,'2i'),*o.unpack(owner+0x9a0,'2f'),*o.unpack(owner+0x9ac,'2f'),o.unpack(owner+0xc41c,'i')[0]]
            for i in range(8):
                at=owner+0x8258+i*0xe4;row.extend([o.unpack(at+8,'i')[0],*o.unpack(at+0x5c,'4i'),o.unpack(at+0xdc,'I')[0]])
            expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th12-player-motion-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(expected)==len(actual);maximum=0
    for n,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert abs(x-y)<1e-5,(n//256,n%256,k,x,y)
    receipt={'exe_sha256':identity['sha256'],'cases':len(cases),'frames':len(expected),'max_absolute_error':maximum,
        'native_functions':['0x4364f0','0x4385b0'],
        'runtime_sha256':{str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()for p in (
            ROOT/'mod/GAME/original/12/player_motion.lua',ROOT/'mod/GAME/original/12/player_constants.lua')},
        'scope':'六机体、五火力、四时间倍率、256种输入序列、快慢门槛、整数边界、子机火力切换和追随；动画工厂/查找/信号为显式边界，不证明画面或原生整游戏'}
    (ROOT/'tools/official-six/verification-th12-player-motion.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 自机移动差分',len(cases),'组、',len(expected),'帧通过，最大差',maximum)
if __name__=='__main__':main()
