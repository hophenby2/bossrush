#!/usr/bin/env python3
"""完整原EXE屏幕效果更新与随机震动状态差分；不截断数学或随机函数。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local S=dofile('mod/GAME/original/16/screen.lua');local R=dofile('mod/GAME/original/16/random.lua');local T=dofile('mod/GAME/original/16/timer.lua')
for _,c in ipairs(dofile(arg[1]))do
 local s=S.new(R.new(0x1234),R.new(0xfedc));s.shake_stage={1.25,2.5};s.shake_game={3.75,4.5}
 local e=S.add(s,c.mode,c.a,c.b,c.c,c.d,10);e.unk=c.unk;T.set_f(e.time,c.fraction)
 for frame=1,80 do
  s.cancel=c.cancel and frame>10 and 1 or 0
  local result=S.tick(s,e,c.scale,c.blocked)
  local out={result and 1 or 7,e.alpha,e.a,e.b,e.c,e.d,e.time.previous,e.time.current,e.time.fraction,e.time.speed_index,e.time.control,
    s.safe.seed,s.safe.calls,s.unsafe.seed,s.unsafe.calls,s.shake_stage[1],s.shake_stage[2],s.shake_game[1],s.shake_game[2]}
  for n,x in ipairs(out)do out[n]=string.format('%.17g',x)end;print(table.concat(out,' '));if not result then break end
 end
end
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--inputs',type=Path,required=True);a=p.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80);effect=o.scratch;thread=effect+0x1000
    functions={0:0x45c630,1:0x45cd30,2:0x45c900,3:0x45c630,4:0x45cbd0,5:0x45c900,6:0x45c9e0,7:0x45c9e0,8:0x45cf10,9:0x45cac0}
    cases=[];expected=[];owners=[]
    for mode,scale,n in itertools.product(range(10),(.5,1,1.5),range(8)):
        c=dict(mode=mode,scale=scale,a=32 if mode==1 else 8 if mode==8 else 10,b=12 if mode==8 else 2,c=8 if mode in(1,8)else 0x80e04020 if mode==4 else 0,d=10 if mode==8 else 0,unk=int(mode in(6,7)and n>=4),fraction=(n%4)*.25,blocked=n==6,cancel=n==7);cases.append(c)
        o.write(effect,bytes(0x40));o.pack(effect+0x14,'6i',255 if mode==3 else 0,c['a'],c['b'],c['c']if c['c']<2**31 else c['c']-2**32,c['d'],c['unk']);o.pack(effect+0x2c,'iifII',-1,0,c['fraction'],0,1)
        o.write(thread,bytes(0x100));o.pack(thread+0x88,'I',1 if c['blocked']else 0);o.pack(0x4a6dd4,'I',thread);o.pack(0x4a5788,'f',scale);o.pack(0x4d9d34,'f',1)
        o.pack(0x4a6d88,'H2xI',0x1234,0);o.pack(0x4a6d80,'H2xI',0xfedc,0);o.pack(0x4c1788,'2f',1.25,2.5);o.pack(0x4c1530,'2f',3.75,4.5)
        for frame in range(1,81):
            o.pack(0x4c0f40,'I',int(c['cancel']and frame>10));result=o.call(functions[mode],ecx=effect)
            row=[result,*o.unpack(effect+0x14,'3iIi'),*o.unpack(effect+0x2c,'iifII'),*o.unpack(0x4a6d88,'H2xI'),*o.unpack(0x4a6d80,'H2xI'),*o.unpack(0x4c1788,'2f'),*o.unpack(0x4c1530,'2f')]
            expected.append(row);owners.append((len(cases)-1,frame))
            if result==7:break
            assert result==1,(mode,result)
    with tempfile.TemporaryDirectory(prefix='th16-screen-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected),(len(actual),len(expected));maximum=0
    for index,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want)
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(owners[index],cases[owners[index][0]],field,x,y)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),states=len(expected),max_absolute_error=maximum,
        scope='45C630/45C900/45C9E0/45CAC0/45CBD0/45CD30/45CF10完整入口，十种模式、三倍率、取消、阻塞、分数时钟、完整safe/unsafe RNG与两相机震动；无外部桩。不含GPU矩形提交或帧间合成。',code_sha256=hashlib.sha256((ROOT/'mod/GAME/original/16/screen.lua').read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-screen.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16屏幕效果原EXE对照通过',len(cases),'组、',len(expected),'份状态，最大差',maximum)
if __name__=='__main__':main()
