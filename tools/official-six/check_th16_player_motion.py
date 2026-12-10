#!/usr/bin/env python3
"""完整原EXE自机移动、重新布置子机与逐帧追随的差分检查。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local M=dofile('mod/GAME/original/16/player_motion.lua');local T=dofile('mod/GAME/original/16/timer.lua');local bit=require('bit')
for _,c in ipairs(dofile(arg[1]))do
 local scripts={};local p=M.new(c.character,c.season,c.power,c.level,{enemy_count=function()return c.enabled and 1 or 0 end,
  event=function(name,_,...)if name=='body_animation'then scripts[#scripts+1]=... end end},true)
 T.set(p.stage_time,c.stage_time);M.quantize(p,c.x,c.y);M.refresh(p);p.multiplier=c.multiplier;p.push_velocity={x=c.push[1],y=c.push[2],z=0};p.blend=c.blend
 for n=0,127 do
  scripts={}
  if n==32 then p.power=(p.power+100)%500;p.season_level=(p.season_level+1)%7;M.refresh(p)end
  if n==64 then p.flags=2 end
  local k=bit.band(n*73,248);M.move(p,{up=bit.band(k,16)~=0,down=bit.band(k,32)~=0,left=bit.band(k,64)~=0,right=bit.band(k,128)~=0,slow=bit.band(k,8)~=0},c.scale)
  local out={p.fixed.x,p.fixed.y,p.direction,p.focused and 1 or 0,p.attempted_velocity.x,p.attempted_velocity.y,
   p.movement.x,p.movement.y,p.remembered.x,p.remembered.y,p.blend,p.stage_end_time,p.num_main_options,p.num_season_options,p.options_power_level,#scripts,scripts[1]or -1}
  for _,list in ipairs({p.main_options,p.season_options})do for _,o in ipairs(list)do for _,v in ipairs({o.active,o.preferred.x,o.preferred.y,o.current.x,o.current.y,o.jump and 1 or 0})do out[#out+1]=v end end end
  for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
 end
end
'''
def f(n):return struct.unpack('<f',struct.pack('<f',n))[0]
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    owner=o.scratch;main=owner+0x40000;season=owner+0x50000;manager=owner+0x60000;effect=manager+0x1000;archive=manager+0x2000;dummy=manager+0x3000
    o.uc.mem_map(0x8000000,0x400000);heap=[0x8000000];ids={};scripts=[];nextid=[1]
    o.pack(0x4a6ef8,'I',owner);o.pack(0x4c0f48,'I',manager);o.pack(0x4a6dc0,'I',manager);o.pack(0x4a6db8,'I',effect);o.pack(effect+12,'I',archive)
    def allocate():
        at=heap[0];heap[0]+=0x800;assert heap[0]<0x8400000;o.write(at,bytes(0x800));return at
    def assign(vm):
        n=nextid[0];nextid[0]+=1;ids[n]=vm;return n
    def boundary(uc,address,length,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];result=0;pop=0
        if address==0x46efa0:result=ids.get(o.unpack(sp+4,'I')[0],0);pop=4
        elif address==0x46f600:result=allocate()
        elif address==0x407b20:
            vm,script=o.unpack(sp+4,'2I');o.write(vm,bytes(0x5fc));o.pack(vm+0x1c,'I',script);pop=8
            if vm==owner+0x14:scripts.append(script)
        elif address==0x45f980:pass
        elif address==0x46e7d0:
            out,vm=o.unpack(sp+4,'2I');o.pack(out,'I',assign(vm));result=out;pop=8
        elif address in(0x426160,0x406380):
            out,script=o.unpack(sp+4,'2I');vm=allocate();o.pack(vm+0x1c,'I',script);o.pack(out,'I',assign(vm));result=out;pop=16
        else:pop={0x46f0b0:8,0x46f220:4}[address]
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4+pop);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x46efa0,0x46f600,0x407b20,0x45f980,0x46e7d0,0x426160,0x406380,0x46f0b0,0x46f220):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    cases=[];expected=[];main_names=('pl00','pl02','pl03','pl01');season_names=('pl00sub','pl02sub','pl03sub','pl01sub','pl04sub')
    for character in range(4):
      for subseason in range(5):
       for variant,scale in enumerate((.5,.995,1,1.5)):
        cases.append(dict(character=character,season=subseason,power=(character+variant)%5*100,level=(subseason+variant)%7,scale=scale,
          stage_time=(0,3,4,20)[variant],enabled=variant!=0,multiplier=f(.73125 if variant==2 else 1),push=[f(.3 if variant==3 else 0),f(-.7 if variant==3 else 0)],blend=(29,30,51,100)[variant],x=181.75,y=428.5))
    for c in cases:
        o.write(owner,bytes(0x2c900));heap[0]=0x8000000;ids.clear();nextid[0]=1
        raw=(a.inputs/'th16'/(main_names[c['character']]+'.sht')).read_bytes();o.write(main,raw);rawseason=(a.inputs/'th16'/(season_names[c['season']]+'.sht')).read_bytes();o.write(season,rawseason)
        o.pack(owner+12,'2I',archive,archive);o.pack(owner+0x2c788,'2I',main,season);o.pack(owner+0x16650,'4i',*[int(f(n*128))for n in struct.unpack_from('<4f',raw,0x10)])
        o.pack(owner+0x610,'3f',c['x'],c['y'],0);o.pack(owner+0x61c,'2i',int(c['x']*128),int(c['y']*128));o.pack(owner+0x63c,'i',c['stage_time']);o.pack(owner+0x16680,'i',c['blend']);o.pack(owner+0x16688,'4f',c['multiplier'],*c['push'],0)
        for at in(0x660,0x9f0):
            for i in range(4 if at==0x660 else 8):o.pack(owner+at+i*0xe4+0x60,'i',-51200)
        o.pack(0x4a57a4,'3i',c['character'],0,c['season']);o.pack(0x4a57e4,'3i',c['power'],400,100);o.pack(0x4a5788,'f',c['scale']);o.pack(manager+0x18c,'i',int(c['enabled']))
        # Globals::season_level只读六项阈值；固定为合法默认累计值。
        thresholds=(0,100,230,390,590,840,1140,1140);o.pack(0x4a5838,'8i',*thresholds)
        power,level=c['power'],c['level'];o.pack(0x4a5808,'i',thresholds[level]);o.call(0x4440e0,ecx=owner+0x610)
        for i in range(4):o.pack(owner+0x660+i*0xe4+0xd4,'i',1)
        for n in range(128):
            scripts.clear()
            if n==32:
                power=(power+100)%500;level=(level+1)%7;o.pack(0x4a57e4,'i',power);o.pack(0x4a5808,'i',thresholds[level]);o.call(0x4440e0,ecx=owner+0x610)
            if n==64:o.pack(owner+0x1664c,'I',2)
            o.pack(0x4a52c8,'I',(n*73)&248);o.call(0x441cf0,ecx=owner)
            row=[*o.unpack(owner+0x61c,'2i'),o.unpack(owner+0x2c780,'i')[0],o.unpack(owner+0x165c8,'i')[0],*o.unpack(owner+0x2c778,'2i'),*o.unpack(owner+0x16660,'2f'),*o.unpack(owner+0x1666c,'2f'),*o.unpack(owner+0x16680,'2i'),o.unpack(owner+0x165f4,'i')[0],o.unpack(owner+0x1669c,'i')[0],o.unpack(owner+0x16698,'i')[0],len(scripts),scripts[0]if scripts else -1]
            for at,length in((0x660,4),(0x9f0,8)):
                for i in range(length):
                    p=owner+at+i*0xe4;row.extend([o.unpack(p,'i')[0],*o.unpack(p+0x54,'4i'),o.unpack(p+0xd4,'i')[0]])
            expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th16-player-motion-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert abs(x-y)<=1e-6,(n//128,n%128,cases[n//128],field,x,y,got[:29],want[:29])
    paths=('mod/GAME/original/16/player_motion.lua','mod/GAME/original/16/player_tables.lua','mod/GAME/original/16/players.lua','mod/GAME/original/16/timer.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(expected),max_absolute_error=maximum,
      scope='完整441CF0/442380/4440E0；四机体五季节、四倍率、128帧输入、火力/季节子机刷新、场景焦点门槛、推力/乘数与退场。ANM分配/复制/运行/ID/信号为显式内存夹具；比较布局及移动和转身脚本，未证明画面/射击/中弹生命周期。',
      code_sha256={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest()for p in paths})
    (ROOT/'tools/official-six/verification-th16-player-motion.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16自机/季节子机移动通过',len(cases),'组、',len(expected),'帧，最大差',maximum)
if __name__=='__main__':main()
