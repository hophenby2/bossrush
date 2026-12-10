#!/usr/bin/env python3
"""原EXE的敌机末尾计时器和ANM入口倍率锁存，覆盖同帧改变全局/单位速度。"""
import argparse,hashlib,itertools,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
dofile('THlib/anm/original.lua')
local Actor=dofile('mod/GAME/original/12/actor.lua')
local input=dofile(arg[1])
for _,c in ipairs(input.actors)do
 local data={game=12,programs={Test={{time=0,op=447,mask=31,args={{type='f',value=c.next}}},
  {time=10000,op=0,mask=31,args={}}}}}
 local host={scale=c.before,difficulty=0,event=function()return true end}
 local a=Actor.new(data,'Test',host,{life=500});a.flags=0x21
 a.frame,a.frame_fraction=10,c.fraction
 a.invulnerability,a.invulnerability_fraction=c.timer,c.fraction
 a.contact_delay,a.contact_delay_fraction=c.timer,c.fraction
 assert(Actor.update(a))
 print(string.format('%.17g %.17g %d %.17g %d %.17g %d %.17g',a.vm.main.time,host.scale,
  a.frame,a.frame_fraction,a.invulnerability,a.invulnerability_fraction,a.contact_delay,a.contact_delay_fraction))
end
for _,c in ipairs(input.animations)do
 local v=OriginalANM.new(12,'pl01',7)
 v.script={{0,86,c.next,op='unit_speed'},{10000,2,op='delete'}}
 v.pc,v.time,v.unit_speed,v.finished,v.stopped,v.pending_event=1,0,c.before,false,false,nil
 local context={scale=function()return c.scale end};v.native_context=context
 OriginalANM.step(v);local first=v.time;OriginalANM.step(v)
 print(string.format('%.17g %.17g %d',first,v.time,v.unit_speed and 1 or 0))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe']
    o=PE32Oracle(identity['path'],identity['sha256']);actor=o.scratch;s=actor+0x1040;master=actor+0x10000;vm=actor+0x20000;code=actor+0x30000
    o.pack(0x4b43dc,'I',master);o.pack(0x4d52d4,'I',1)
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    current={};seen=[]
    def boundary(uc,at,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0]
        if at==0x468d90:
            seen.append(o.unpack(sp+4,'f')[0]);o.pack(0x4b2ed0,'f',current['next'])
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+8);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x468d90,0x461920):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    actors=[dict(before=b,next=n,fraction=f,timer=t)for b,n,f,t in itertools.product((.5,.995,1,1.5),(0,.5,.99,.995,1,1.01,1.5,2),(10,10.25),(0,1,10))]
    animations=[dict(scale=s,before=b,next=n)for s,b,n in itertools.product((0,.5,.99,.995,1,1.01,1.5,2),(False,True),(0,1))]
    expected=[]
    for c in actors:
        current=c;seen.clear();o.write(actor,bytes(0x2800));o.write(master,bytes(0x100));o.pack(0x4b2ed0,'f',c['before'])
        o.pack(s+0x16b8,'I',0x21);o.pack(s+0x174c,'I',actor);o.pack(s+0x1608,'2i',500,500)
        for at,t in((0x26c,10),(0x1690,c['timer']),(0x16a4,c['timer'])):
            o.pack(s+at,'iifII',9,t,c['fraction'],0x4b2ed0,1)
        for i in range(8):o.pack(s+0x16cc+i*16,'2i',-1,-1)
        assert o.call(0x413840,[s])==0 and len(seen)==1
        expected.append([seen[0],o.unpack(0x4b2ed0,'f')[0],*o.unpack(s+0x270,'if'),*o.unpack(s+0x1694,'if'),*o.unpack(s+0x16a8,'if')])
    for c in animations:
        o.write(vm,bytes(0x4b4));o.pack(vm+0x40,'2f',1,1);o.pack(vm+0x50,'2f',1,1)
        o.pack(vm+0x3bc,'2I',0xffffffff,0xffffffff);o.pack(vm+0x68,'iifII',-1,0,0,0x4b2ed0,1)
        o.pack(vm+0x47c,'I',0x80000000 if c['before']else 0)
        o.write(code,struct.pack('<hHhHi',86,12,0,0,c['next'])+struct.pack('<hHhH',2,8,10000,0))
        o.pack(vm+0x3ec,'2I',code,code);o.pack(0x4b2ed0,'f',c['scale']);o.call(0x455630,[vm]);first=o.unpack(vm+0x70,'f')[0]
        o.call(0x455630,[vm]);assert math.isclose(o.unpack(0x4b2ed0,'f')[0],c['scale'],abs_tol=1e-7)
        expected.append([first,o.unpack(vm+0x70,'f')[0],int(bool(o.unpack(vm+0x47c,'I')[0]&0x80000000))])
    with tempfile.TemporaryDirectory(prefix='th12-live-scale-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(dict(actors=actors,animations=animations)));(t/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'run.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(expected)==len(actual);maximum=0
    for i,(want,line)in enumerate(zip(expected,actual)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for x,y in zip(want,got):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-6,rel_tol=1e-6),(i,want,got)
    receipt=dict(exe_sha256=identity['sha256'],actor_cases=len(actors),animation_cases=len(animations),max_absolute_error=maximum,
        code_sha256={p:hashlib.sha256((ROOT/p).read_bytes()).hexdigest()for p in('mod/GAME/original/12/actor.lua','THlib/anm/original.lua')},
        scope='完整413840末尾三个计时器，脚本调度边界记录入参并改变真实全局倍率，关闭伤害/体术且无动画；完整455630执行86指令前后的倍率与全局恢复，Lua从context读取倍率；不含整会话优先级和画面验收。')
    (ROOT/'tools/official-six/verification-th12-live-scale.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 同帧倍率：敌机',len(actors),'组、ANM',len(animations),'组通过，最大差',maximum)
if __name__=='__main__':main()
