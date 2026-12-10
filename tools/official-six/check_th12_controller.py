#!/usr/bin/env python3
"""原436BA0完整控制器的中弹、死亡、掉落与复活对照，渲染/空清弹池为服务边界。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
dofile('THlib/anm/original.lua');local S=dofile('mod/GAME/original/12/scene.lua');local C=dofile('mod/GAME/original/12/controller.lua');local Items=dofile('mod/GAME/original/12/items.lua')
for _,v in ipairs(dofile(arg[1]))do
 local gameover=false;local c;local drops=0
 local s=S.new('stage01',{event=function()return true end,rank=function()return 0 end,player=function()return{0,400,0}end,
  animation_global=function(id)local a={0,0,-600,0,300,600};return assert(a[id-10015])end},{difficulty=0})
 c=C.new(v.selection,{scene=function()return s end,animation_random=s.primary_random,random32=function()return s.text_random:U32()end,
  animation_context=function(...)return S.animation_context(s,...)end,release_animation=function(vm)S.release_animation(s,vm)end,
  special_damage=function()return 0 end,dialogue_active=function()return false end,scene_active=function()return true end,
  event=function(name)if name=='game_over'then gameover=true elseif name=='drop'then drops=drops+1 end;return true end},{power=400,lives=v.lives,bombs=2})
 for frame=1,200 do
  if frame==20 then C.hit(c)end
  S.update_animations(s);C.update(c,{},v.scale)
  local p=c.player;local a=p.areas.slots[1];local count=0;for _,area in ipairs(p.areas.slots)do if area.flags%2==1 then count=count+1 end end
  local out={p.state,c.lives,c.bombs,p.power,c.rank,p.fixed_x,p.fixed_y,p.x,p.y,p.contact_timer.previous,p.contact_timer.current,p.contact_timer.fraction,p.secondary_timer.previous,p.secondary_timer.current,p.secondary_timer.fraction,c.grace.previous,c.grace.current,c.grace.fraction,p.option_count,p.vm.secondary and 1 or 0,drops,count,a and a.radius or 0,a and a.time.current or 0,gameover and 1 or 0}
  local bounds=Items.player_info(c);for _,key in ipairs({'pickup_bounds','focus_bounds','normal_bounds'})do for _,n in ipairs(bounds[key])do out[#out+1]=n end end
  for i,n in ipairs(out)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '));if gameover then break end
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    owner=o.scratch;data=owner+0x10000;active=owner+0x20000;host=owner+0x30000;distortion=owner+0x40000;special=owner+0x41000
    manager=0x10000000;o.uc.mem_map(manager,0x900000)
    o.pack(0x4ce8cc,'I',manager);o.pack(0x4b43c8,'I',manager);o.pack(0x4b43dc,'I',active);o.pack(0x4b43e4,'I',host)
    o.pack(0x4b43cc,'I',distortion);o.pack(0x4b43c4,'I',special);o.pack(0x4b4514,'I',owner);o.pack(0x4b4518,'I',special+0x1000);o.pack(active+0x70,'i',1)
    o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    ids={};next_id=[1];drops=[0];gameover=[False]
    def capture(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];result=0
        if address in(0x4615a0,0x41c6a0):
            destination=o.unpack(sp+(8 if address==0x4615a0 else 4),'I')[0];identity=next_id[0];next_id[0]+=1
            vm=manager+0x1000+identity*0x500;o.write(vm,bytes(0x4b4));o.pack(vm,'I',identity);ids[identity]=vm;o.pack(destination,'I',identity)
            result=destination;count=4 if address==0x4615a0 else 2
        elif address==0x461920:result=ids.get(o.unpack(sp+4,'I')[0],0);count=1
        elif address==0x4273f0:drops[0]+=1;count=4
        elif address in(0x433710,0x432850):gameover[0]=True;count=0
        else:count={0x454d10:2,0x455630:1,0x461970:1,0x453e20:1,0x41ce60:3,0x40d230:0,0x428750:0,0x40caa0:3,0x4286f0:3,0x422f60:0}[address]
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    services=(0x4615a0,0x41c6a0,0x461920,0x454d10,0x455630,0x461970,0x453e20,0x41ce60,0x40d230,0x428750,0x40caa0,0x4286f0,0x4273f0,0x422f60,0x433710,0x432850)
    for address in services:o.uc.hook_add(UC_HOOK_CODE,capture,begin=address,end=address)
    cases=[dict(selection=selection,lives=lives,scale=scale)for selection in range(6)for lives in(0,2)for scale in(.5,.995,1,1.5)]
    expected=[];where=[]
    for ci,c in enumerate(cases):
        ids.clear();next_id[0]=1;drops[0]=0;gameover[0]=False;o.write(owner,bytes(0xc59c));o.write(distortion,bytes(0x100));o.write(special,bytes(0x600))
        name=f"pl{c['selection']//2:02}{chr(97+c['selection']%2)}";sht=(a.inputs/'th12'/f'{name}.sht').read_bytes();o.write(data,sht)
        o.pack(owner+0xa2c,'I',data);o.pack(owner+0xa28,'i',1);o.pack(owner+0x97c,'3f',0,400,0);o.pack(owner+0x988,'2i',0,51200)
        character=c['selection']//2
        for field,table in((0x9e4,0x4b31a8),(0x9f0,0x4b31b4),(0x9fc,0x4b31c0)):
            half=o.unpack(table+character*4,'f')[0]*.5;o.pack(owner+field,'3f',half,half,5)
        o.pack(owner+0x990,'4i',*[int(n*128)for n in struct.unpack_from('<4f',sht,0x10)]);o.pack(owner+0xc3fc,'i',30);o.pack(owner+0x825c,'f',1)
        for offset,n in((0xa30,0),(0xa44,0),(0xc400,120),(0xc420,-1)):o.pack(owner+offset,'iifII',n-1,n,float(n),0x4b2ed0,1)
        o.pack(0x4b0c90,'2i',c['selection']//2,c['selection']%2);o.pack(0x4b0c98,'2i',c['lives'],0);o.pack(0x4b0ca0,'2i',2,0)
        o.pack(0x4b0c48,'i',400);o.pack(0x4b0ccc,'i',0);o.pack(0x4b0cd0,'2i',400,100);o.pack(0x4b2ed0,'f',1);o.call(0x4385b0,args=(owner,))
        for frame in range(1,201):
            o.pack(0x4b2ed0,'f',c['scale']);o.pack(0x4d49d0,'I',0)
            try:
                if frame==20:o.call(0x438370,esi=owner)
                o.call(0x436ba0,args=(owner,))
            except Exception as e:raise AssertionError((ci,frame,hex(o.uc.reg_read(REGISTERS['eip']))))from e
            count=sum(bool(o.unpack(owner+0x8988+i*0x74+0x70,'I')[0]&1)for i in range(128));area=owner+0x8988
            expected.append([o.unpack(owner+0xa28,'i')[0],o.unpack(0x4b0c98,'i')[0],o.unpack(0x4b0ca0,'i')[0],o.unpack(0x4b0c48,'i')[0],o.unpack(0x4b0ccc,'i')[0],
                *o.unpack(owner+0x988,'2i'),*o.unpack(owner+0x97c,'2f'),*o.unpack(owner+0xa30,'iif'),*o.unpack(owner+0xa44,'iif'),*o.unpack(owner+0xc400,'iif'),
                o.unpack(owner+0xc41c,'i')[0],int(bool(o.unpack(owner+0x490,'I')[0]&0x10000)),drops[0],count,o.unpack(area,'f')[0],o.unpack(area+0x50,'i')[0],int(gameover[0])]);where.append((ci,frame))
            for offset in(0xc444,0xc45c,0xc474):
                box=o.unpack(owner+offset,'6f');expected[-1].extend((box[0],box[1],box[3],box[4]))
            if gameover[0]:break
    with tempfile.TemporaryDirectory(prefix='th12-controller-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected),(len(actual),len(expected));maximum=0
    for n,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=3e-5,rel_tol=3e-6),(where[n],k,x,y,left,right)
    receipt={'exe_sha256':identity['sha256'],'cases':len(cases),'frames':len(expected),'max_absolute_error':maximum,
        'runtime_sha256':{str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()for p in (
            ROOT/'mod/GAME/original/12/controller.lua',ROOT/'mod/GAME/original/12/player.lua',ROOT/'mod/GAME/original/12/player_areas.lua')},
        'scope':'原436BA0完整控制器、438370中弹、4381E0死亡、复活和伤害区；六机体四倍率、残机耗尽/复活；渲染、空弹幕清除、掉落分配、UI及动画服务为边界，不含Bomb和整游戏验收'}
    (ROOT/'tools/official-six/verification-th12-controller.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 控制器差分',len(cases),'组、',len(expected),'帧通过，最大差',maximum)
if __name__=='__main__':main()
