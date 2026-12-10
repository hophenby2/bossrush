#!/usr/bin/env python3
"""原始七种 SceneTransition 更新器：九类型、暂停门、曲线、相机偏移和 RNG。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local S=dofile('mod/GAME/original/12/screen_effects.lua');local R=dofile('mod/GAME/original/12/random.lua');local C=dofile('mod/GAME/original/12/player_shots.lua')
for _,v in ipairs(dofile(arg[1]))do
 local state=R.new(0);local random=R.adapter(state);local s=S.new({random32=function()return random:U32()end})
 local e=S.add(s,v.kind,v.duration,v.a,v.b,v.c,70)
 for frame=1,120 do
  if v.phase and frame==40 then e.phase=1;C.reset_timer(e.time,0)end
  local flags=v.flags;if v.null then flags=nil end
  local result=S.step(s,e,v.scale,flags,frame==v.ending)
  local out={result,e.alpha,e.values[1],e.time.previous,e.time.current,e.time.fraction,s.camera_offset[1],s.camera_offset[2],state.seed,state.calls}
  for i,n in ipairs(out)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '))
  if result==7 or result==0 then break end
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    owner=o.scratch;session=owner+0x1000
    o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    callbacks=(0x451ed0,0x4526e0,0x4523e0,0x451ed0,0x4525d0,0x4523e0,0x4524c0,0x4524c0,0x4527f0)
    cases=[];expected=[];where=[]
    for kind,scale,flags,duration,ending in itertools.product(range(9),(.5,.995,1,1.5),(0,1,4,0x10,0x40,0x72,None),(0,12,60),(0,25)):
        av,bv,cv=(2,0x80ffffff,0)if kind==4 else(6,12,8)if kind==8 else(8,-3,0)if kind==1 else(0xabcdef,0,0)
        c=dict(kind=kind,scale=scale,flags=flags or 0,null=flags is None,duration=duration,ending=ending,a=av,b=bv,c=cv,phase=kind in(6,7));cases.append(c)
        o.write(owner,bytes(0x44));o.pack(owner+0x18,'2i',255 if kind==3 else 0,duration);o.pack(owner+0x20,'3I',av,bv&0xffffffff,cv)
        o.pack(owner+0x30,'iifII',-1,0,0,0x4b2ed0,1);o.pack(0x4b2ed0,'f',scale);o.pack(0x4ce568,'HHI',0,0,0)
        o.pack(0x4cee04,'2f',0,0);o.pack(0x4b44e8,'I',0 if flags is None else session);o.pack(session+0x60,'I',flags or 0)
        for frame in range(1,121):
            if kind in(6,7)and frame==40:o.pack(owner+0x2c,'i',1);o.pack(owner+0x30,'iif',-1,0,0)
            o.pack(0x4ce55c,'I',int(frame==ending));result=o.call(callbacks[kind],ecx=owner)
            expected.append([result,*o.unpack(owner+0x18,'i'),o.unpack(owner+0x20,'I')[0]if kind==4 else av,*o.unpack(owner+0x30,'iif'),*o.unpack(0x4cee04,'2f'),o.unpack(0x4ce568,'H')[0],o.unpack(0x4ce56c,'I')[0]])
            where.append((len(cases)-1,frame))
            if result in(0,7):break
    with tempfile.TemporaryDirectory(prefix='th12-screen-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected),(len(actual),len(expected));maximum=0
    for i,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=4e-5,rel_tol=3e-6),(where[i],cases[where[i][0]],k,x,y,left,right)
    receipt={'exe_sha256':identity['sha256'],'cases':len(cases),'frames':len(expected),'max_absolute_error':maximum,
        'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/12/screen_effects.lua').read_bytes()).hexdigest(),
        'scope':'451ED0/4523E0/4524C0/4525D0/4526E0/4527F0完整原始更新与计时/RNG，相机2偏移、暂停/空会话/Ending门；不含转场矩形像素或游戏原生验收'}
    (ROOT/'tools/official-six/verification-th12-screen.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 转场与震动差分',len(cases),'组、',len(expected),'帧通过，最大差',maximum)
if __name__=='__main__':main()
