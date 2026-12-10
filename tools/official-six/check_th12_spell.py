#!/usr/bin/env python3
"""原40DB40的符卡保护、分数衰减、名称淡出、跟随位置和计时。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local D=dofile('mod/GAME/original/12/spell.lua');local C=dofile('mod/GAME/original/12/player_shots.lua')
OriginalANM={signal=function(vm,id)vm.signal_count[id]=(vm.signal_count[id]or 0)+1 end}
for _,v in ipairs(dofile(arg[1]))do
 local visible=1;local d=D.new({event=function(name)assert(name=='stage_visible');visible=0 end})
 d.flags=v.flags;d.raw_score=v.score;d.limited_score=12000000;d.duration=3600;d.origin={32,128,0}
 d.followers={};for i=1,3 do d.followers[i]={signal_count={}}end
 C.reset_timer(d.time,v.current)
 for frame=1,240 do
  local special=frame<70;local y=frame%90<45 and 50 or 140
  D.step(d,v.scale,{world={position={frame*.25,128-frame*.125,0}}},y,special)
  local two,three=0,0;for _,vm in ipairs(d.followers)do two=two+(vm.signal_count[2]or 0);three=three+(vm.signal_count[3]or 0)end
  local out={d.flags,d.raw_score,d.time.previous,d.time.current,d.time.fraction,d.total_ticks,visible,unpack(d.origin)}
  out[#out+1]=two;out[#out+1]=three
  for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    owner=o.scratch;master=owner+0x1000;boss=owner+0x2000;player=owner+0x6000;special=owner+0x13000;stage=owner+0x14000
    o.pack(0x4b43dc,'I',master);o.pack(master+0x1c,'I',boss);o.pack(0x4b4514,'I',player);o.pack(0x4b43c4,'I',special);o.pack(0x4b43c0,'I',stage)
    o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    signals={}
    def service(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0]
        if address==0x461970:
            event=uc.reg_read(REGISTERS['ebx']);signals[event]=signals.get(event,0)+1
        uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+8);uc.reg_write(REGISTERS['eip'],ret)
    for address in(0x461920,0x461970):o.uc.hook_add(UC_HOOK_CODE,service,begin=address,end=address)
    cases=[dict(scale=scale,flags=flags,current=current,score=score)for scale,flags,current,score in itertools.product((.5,.995,1,1.5),(0,3,7,11,35,43),(0,59,119,299,400),(12000000,-12345))]
    expected=[];where=[]
    for ci,c in enumerate(cases):
        signals.clear();o.write(owner,bytes(0xc0));o.pack(owner+0x7c,'I',c['flags']);o.pack(owner+0x80,'3i',c['score'],12000000,3600)
        o.pack(owner+0x24,'iifII',c['current']-1,c['current'],float(c['current']),0x4b2ed0,1);o.pack(owner+0xac,'3f',32,128,0)
        o.pack(stage+0x35bc,'I',1);o.pack(0x4b2ed0,'f',c['scale'])
        for frame in range(1,241):
            o.pack(boss+0x1074,'3f',frame*.25,128-frame*.125,0);o.pack(player+0x980,'f',50 if frame%90<45 else 140);o.pack(special+0x3c,'I',int(frame<70))
            o.call(0x40db40,edi=owner)
            expected.append([o.unpack(owner+0x7c,'I')[0],o.unpack(owner+0x80,'i')[0],*o.unpack(owner+0x24,'iif'),o.unpack(owner+0x90,'i')[0],o.unpack(stage+0x35bc,'I')[0],*o.unpack(owner+0xac,'3f'),signals.get(2,0),signals.get(3,0)]);where.append((ci,frame))
    with tempfile.TemporaryDirectory(prefix='th12-spell-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=3e-5,rel_tol=2e-6),(where[i],cases[where[i][0]],k,x,y)
    receipt={'exe_sha256':identity['sha256'],'cases':len(cases),'frames':len(expected),'max_absolute_error':maximum,
        'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/12/spell.lua').read_bytes()).hexdigest(),
        'scope':'40DB40完整原始更新、60/120/300帧边界、四倍率、暂停保护位、正负分数截断、跟随位置；ANM查找/事件为服务边界，不含启动、字体、像素或原生整游戏验收'}
    (ROOT/'tools/official-six/verification-th12-spell.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 符卡状态差分',len(cases),'组、',len(expected),'帧通过，最大差',maximum)
if __name__=='__main__':main()
