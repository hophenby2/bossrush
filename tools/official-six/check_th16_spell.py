#!/usr/bin/env python3
"""真实TH16 417930：奖励、标题避让、Boss跟随、早Bomb和缩放时钟。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local S=dofile('mod/GAME/original/16/spell.lua');local T=dofile('mod/GAME/original/16/timer.lua')
for _,c in ipairs(dofile(arg[1]))do
 local visible=1;local boss={final_pos={pos={x=0,y=0,z=0}}};local signals={[2]=0,[3]=0}
 local s=S.new({},{stage_visible=function(shown)visible=shown and 1 or 0 end,boss=function(id)assert(id==0);return boss end})
 s.flags,s.bonus,s.bonus_max,s.timeout,s.ticks=c.flags,c.score,12000000,3600,1;s.boss_pos={32,128,-2};s.boss_vm={}
 for i=1,3 do s.text_vms[i]={children={},on_interrupt=1,host={on_interrupt=function(_,event)signals[event]=signals[event]+1 end}}end
 T.set(s.time,c.current);local w={player={pos={y=0}},main_bomb={in_use=0}}
 for frame=1,240 do
  boss.final_pos.pos.x,boss.final_pos.pos.y,boss.final_pos.pos.z=frame*.25,128-frame*.125,-2+frame*.0625
  w.player.pos.y=frame%120<30 and 50 or frame%120<60 and 140 or frame%120<90 and 370 or 310;w.main_bomb.in_use=frame<70 and 1 or 0
  S.tick(s,w,c.scale);local out={s.flags,s.bonus,s.time.previous,s.time.current,s.time.fraction,s.ticks,visible,unpack(s.boss_pos)}
  out[#out+1]=signals[2];out[#out+1]=signals[3]
  for i,x in ipairs(out)do out[i]=string.format('%.17g',x)end;print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    obj=o.scratch;manager=obj+0x1000;boss=obj+0x10000;node=obj+0x17000;player=obj+0x20000;bomb=obj+0x30000;stage=obj+0x40000;ring=obj+0x50000
    for addr,ptr in((0x4a6dc0,manager),(0x4a6ef8,player),(0x4a6da8,bomb),(0x4a6da0,stage)):o.pack(addr,'I',ptr)
    o.pack(manager+0x48,'I',17);o.pack(manager+0x180,'I',node);o.pack(node,'3I',boss,0,0);o.pack(boss+0x5740,'I',17)
    signals={}
    def boundary(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];value=0;count=1
        if address==0x46f0b0:
            id,event=o.unpack(sp+4,'2I');assert id in(1,2,3);signals[event]=signals.get(event,0)+1;count=2
        elif address==0x46efa0:assert o.unpack(sp+4,'I')[0]==4;value=ring
        uc.reg_write(REGISTERS['eax'],value);uc.reg_write(REGISTERS['esp'],sp+4+count*4);uc.reg_write(REGISTERS['eip'],ret)
    for at in(0x46f0b0,0x46efa0):o.uc.hook_add(UC_HOOK_CODE,boundary,begin=at,end=at)
    cases=[dict(scale=scale,flags=flags,current=current,score=score)for scale,flags,current,score in itertools.product((.5,.995,1,1.5),(0,3,7,11,35,43,259,771),(0,59,119,299,400),(12000000,-12345))]
    expected=[];owners=[]
    for ci,c in enumerate(cases):
        signals.clear();o.write(obj,bytes(0xbc));o.pack(obj+0x10,'4I',1,2,3,4);o.pack(obj+0x20,'iifII',c['current']-1,c['current'],float(c['current']),0,1)
        o.pack(obj+0x78,'I3i',c['flags'],c['score'],12000000,3600);o.pack(obj+0x8c,'i',1);o.pack(obj+0xa8,'3f',32,128,-2)
        o.pack(stage+0x66c4,'I',1);o.pack(0x4a5788,'f',c['scale'])
        for frame in range(1,241):
            o.pack(boss+0x1250,'3f',frame*.25,128-frame*.125,-2+frame*.0625)
            y=50 if frame%120<30 else 140 if frame%120<60 else 370 if frame%120<90 else 310
            o.pack(player+0x614,'f',y);o.pack(bomb+0x30,'i',int(frame<70));o.call(0x417930,ecx=obj)
            expected.append([o.unpack(obj+0x78,'I')[0],o.unpack(obj+0x7c,'i')[0],*o.unpack(obj+0x20,'iif'),o.unpack(obj+0x8c,'i')[0],o.unpack(stage+0x66c4,'I')[0],*o.unpack(obj+0xa8,'3f'),signals.get(2,0),signals.get(3,0)]);owners.append((ci,frame))
    with tempfile.TemporaryDirectory(prefix='th16-spell-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(owners[n],cases[owners[n][0]],field,x,y)
    files=('spell.lua','timer.lua','anm_vm.lua','anm_manager.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),frames=len(actual),max_absolute_error=maximum,
        scope='完整417930：奖励递减/负值截断、标题上下避让/恢复、场景可见标记、主Boss链查询/跟随、早Bomb与四倍率时钟；46F0B0标题动画中断、46EFA0环VM查询为显式外部边界，不含开始/结束记账、绘制、回放或整游戏。',
        code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-spell.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 符卡更新原EXE对照通过',len(cases),'组、',len(actual),'帧，最大差',maximum)
if __name__=='__main__':main()
