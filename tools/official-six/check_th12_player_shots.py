#!/usr/bin/env python3
"""TH12 原始射击工厂和完整256槽更新差分；动画、声音为明确的边界。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from export_modern_players import parse
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local C=dofile('mod/GAME/original/12/player_shots.lua');local M=dofile('mod/GAME/original/12/player_motion.lua');local R=dofile('mod/GAME/original/12/random.lua');local Q=dofile('mod/GAME/original/12/anm_quad.lua')
OriginalANM={sprite_info=function()return{0,0,0,8,8}end}
for _,c in ipairs(dofile(arg[1]))do
 local p=M.new(c.selection,400,{event=function()return true end});p.state=1;p.contact_timer={previous=-1,current=0};p.shoot_timer={previous=-1,current=0,fraction=0}
 local a={id=1,flags=0,world={position={100,300,0}}};local b={id=2,flags=0,world={position={-140,150,0}}};local s={head={actor=a,next={actor=b}}}
 local random=R.adapter(R.new(12345));C.init(p,{scene=function()return s end,event=function()return true end,random32=function()return random:U32()end,special_active=function()return false end,
  animation=function()return{scale={1,1},position={0,0,0},rotation={0,0,0},visible=true,drawmode=0}end,
  release=function(v)v.native_deleted=true end,signal=function()end,quad=Q.animation})
 C.reset_timer(p.shoot_timer,0);C.spawn(p,c.row)
 local function dump()
  local b=p.shots[1];local m=b.motion;local out={b.state,b.time.previous,b.time.current,b.time.fraction,m.position[1],m.position[2],m.position[3],m.velocity[1],m.velocity[2],m.velocity[3],m.speed,m.angle,m.radius,m.radial_velocity,m.flags,b.damage,b.width,b.height,b.target_serial or 0,b.hit,b.signaled,b.acceleration}
  for i,n in ipairs(out)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '))
 end
 dump()
 for frame=1,80 do if frame==40 then C.reset_timer(p.shoot_timer,-1)end;C.advance(p,c.scale);dump()end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    owner=o.scratch;data=owner+0x10000;active=owner+0x30000;actors=owner+0x40000;position=owner+0x50000;com=owner+0x60000
    manager=0x10000000;o.uc.mem_map(manager,0x900000);o.pack(0x4ce8cc,'I',manager);o.pack(0x4b43c8,'I',manager)
    o.pack(0x4b43dc,'I',active);o.pack(0x4b4514,'I',owner);o.pack(0x4d1068,'I',com);o.pack(com,'I',com+0x100);o.pack(com+0x140,'I',o.returned+0x100)
    bindings={};next_id=[1]
    def rebuild():
        ids=list(bindings);nodes=manager+0x800000
        o.pack(manager+0x8856b8,'I',nodes if ids else 0)
        for i,identity in enumerate(ids):o.pack(nodes+i*12,'3I',bindings[identity],nodes+(i+1)*12 if i+1<len(ids)else 0,0)
    def capture(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];result=0
        if address in(0x4615a0,0x41c6a0):
            destination=o.unpack(sp+(8 if address==0x4615a0 else 4),'I')[0]
            identity=next_id[0];next_id[0]+=1;vm=manager+0x1000+identity*0x500
            o.write(vm,bytes(0x4b4));o.pack(vm,'I',identity);o.pack(vm+0x40,'2f',1,1);o.pack(vm+0x58,'2f',8,8)
            bindings[identity]=vm;rebuild();o.pack(destination,'I',identity);result=destination;count=4 if address==0x4615a0 else 2
        elif address in(0x461920,0x461c50):
            identity=o.unpack(sp+4,'I')[0]if address==0x461920 else o.unpack(uc.reg_read(REGISTERS['esi']),'I')[0]
            result=bindings.get(identity,0);count=1 if address==0x461920 else 0
        elif address==0x461a70:
            bindings.pop(o.unpack(sp+4,'I')[0],None);rebuild();count=1
        else:count={0x461970:1,0x453e20:1,0x453f10:0,o.returned+0x100:2}[address]
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for address in(0x4615a0,0x41c6a0,0x461920,0x461c50,0x461a70,0x461970,0x453e20,0x453f10,o.returned+0x100):o.uc.hook_add(UC_HOOK_CODE,capture,begin=address,end=address)
    cases=[];sources={}
    for selection in range(6):
        name=f"pl{selection//2:02}{chr(97+selection%2)}";raw=(a.inputs/'th12'/f'{name}.sht').read_bytes();sht=parse(raw,12);sources[name]=raw;seen=set()
        for group in sht['groups']:
            for row in group['shots']:
                key=(row['kind'],*row['callbacks'],row['option'],row['angle'],row['speed'])
                if key in seen:continue
                seen.add(key)
                for scale in(.5,1,1.5):cases.append(dict(selection=selection,name=name,row=row,scale=scale))
    expected=[];where=[]
    callbacks={0x24:(0,0x43a470,0x43a680,0x43a800),0x28:(0,0x43a480,0x43a6b0,0x43a810),0x2c:(0,),0x30:(0,0x43a950)}
    for ci,c in enumerate(cases):
        bindings.clear();next_id[0]=1;rebuild();o.write(owner,bytes(0xc59c));o.write(active,bytes(0x100));o.pack(active+0x70,'i',1)
        o.pack(active+0x68,'I',active+0x80);o.pack(active+0x80,'3I',actors,active+0x8c,0);o.pack(active+0x8c,'3I',actors+0x3000,0,active+0x80)
        for i,pos in enumerate(((100,300,0),(-140,150,0))):
            at=actors+i*0x3000;o.write(at,bytes(0x2800));o.pack(at+0x1074,'3f',*pos);o.pack(at+0x27b4,'I',i+1)
        o.pack(owner+0x97c,'3f',0,400,0);o.pack(position,'3f',0,400,0);o.pack(owner+0x988,'2i',0,51200)
        o.pack(owner+0xa28,'i',1);o.pack(owner+0xa2c,'I',data);o.pack(owner+0xc424,'i',0)
        o.write(data,sources[c['name']]);o.pack(0x4b0c90,'2i',c['selection']//2,c['selection']%2);o.pack(0x4b0c48,'i',400);o.pack(0x4b0cd0,'2i',400,100)
        o.pack(0x4ce568,'H',12345);o.pack(0x4ce56c,'I',0);o.pack(0x4b2ed0,'f',c['scale']);o.call(0x4385b0,args=(owner,))
        row=data+c['row']['offset']
        for offset,table in callbacks.items():o.pack(row+offset,'I',table[o.unpack(row+offset,'I')[0]])
        try:o.call(0x439630,args=(row,0),ebx=owner,ecx=position)
        except Exception as e:raise AssertionError(('factory',ci,c,hex(o.uc.reg_read(REGISTERS['eip']))))from e
        shot=owner+0xa58
        def snapshot(frame):
            expected.append([o.unpack(shot+0x48,'i')[0],o.unpack(shot,'i')[0],o.unpack(shot+4,'i')[0],o.unpack(shot+8,'f')[0],
                *o.unpack(shot+0x14,'10f'),o.unpack(shot+0x44,'I')[0],o.unpack(shot+0x60,'i')[0],*o.unpack(shot+0x68,'2f'),
                o.unpack(shot+0x64,'i')[0],o.unpack(shot+0x58,'i')[0],o.unpack(shot+0x5c,'i')[0],o.unpack(shot+0x70,'f')[0]])
            where.append((ci,frame))
        snapshot(0)
        for frame in range(1,81):
            if frame==40:o.pack(owner+0xc424,'i',-1)
            try:o.call(0x439b10,args=(owner,))
            except Exception as e:raise AssertionError(('update',ci,frame,c,hex(o.uc.reg_read(REGISTERS['eip']))))from e
            snapshot(frame)
    with tempfile.TemporaryDirectory(prefix='th12-player-shots-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(expected)==len(actual),(len(expected),len(actual));maximum=0
    for n,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right),(len(left),len(right),where[n])
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,rel_tol=3e-6,abs_tol=3e-5),(where[n],k,x,y,left,right,cases[where[n][0]])
    receipt={'exe_sha256':identity['sha256'],'cases':len(cases),'frames':len(expected),'max_absolute_error':maximum,
        'native_functions':['0x439630','0x439b10','0x4385b0','0x41a9f0','0x43a480','0x43a6b0','0x43a810'],
        'runtime_sha256':{str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()for p in (
            ROOT/'mod/GAME/original/12/player_shots.lua',ROOT/'mod/GAME/original/12/player_motion.lua',ROOT/'mod/GAME/original/12/anm_quad.lua')},
        'scope':'六机体全部不同射击类型/回调/角度/速度/子机组合，工厂及完整256槽更新；原始目标搜索和运动执行；固定持续存活8×8动画及显式动画/音效服务，不含命中、实际ANM或整游戏验收'}
    (ROOT/'tools/official-six/verification-th12-player-shots.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 自机射击差分',len(cases),'组、',len(expected),'帧通过，最大差',maximum)
if __name__=='__main__':main()
