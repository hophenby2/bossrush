#!/usr/bin/env python3
"""原始折线特效初始化及完整逐帧更新，RNG不替换。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local J=dofile('mod/GAME/original/16/anm_jagged.lua');local VM=dofile('mod/GAME/original/16/anm_vm.lua');local R=dofile('mod/GAME/original/16/random.lua')
for _,c in ipairs(dofile(arg[1]))do
 local v=VM.new({scripts={[0]={{0,3}}}},0,{});local random=R.new(c.seed);v.flags_lo,v.flags_hi=0x1e7,32768;J.init(v,c.kind,{12.25,128.125,.5},random)
 for frame=0,100 do
  local result=frame==0 and 0 or J.tick(v,c.scale,random);local d=v.jagged
  local out={result,random.seed,random.calls,v.flags_lo,v.flags_hi,v.layer,unpack(v.entity_pos)}
  out[#out+1]=d.angle;for _,k in ipairs({'previous','current','fraction','speed_index','control'})do out[#out+1]=d.timer[k]end
  for n=1,64 do for _,x in ipairs(d.offsets[n])do out[#out+1]=x end;for _,x in ipairs(d.colors[n])do out[#out+1]=x end end
  for i,x in ipairs(out)do out[i]=string.format('%.17g',x)end;print(table.concat(out,' '))
 end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args();meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256']);vm=o.scratch;extra=vm+0x1000;pos=extra+0x1000
    def allocate(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0]
        if address==0x477fa7:assert o.unpack(sp+4,'I')[0]==0x318;result=extra
        else:
            dest,value,length=o.unpack(sp+4,'3I');assert length==0x318;o.write(dest,bytes([value&255])*length);result=dest
        uc.reg_write(REGISTERS['eax'],result);uc.reg_write(REGISTERS['esp'],sp+4);uc.reg_write(REGISTERS['eip'],ret)
    for address in(0x477fa7,0x477920):o.uc.hook_add(UC_HOOK_CODE,allocate,begin=address,end=address)
    cases=[];expected=[]
    for kind,scale,seed in itertools.product((2,3),(.5,1,1.5),(0,1,0x1234,0xffff)):
        c=dict(kind=kind,scale=scale,seed=seed);cases.append(c);o.write(vm,bytes(0x5fc));o.pack(vm+0x530,'2I',0x1e7,32768);o.pack(pos,'3f',12.25,128.125,.5);o.pack(0x4a6d80,'H2xI',seed,0);o.pack(0x4a5788,'f',scale)
        o.call(0x406510 if kind==2 else 0x406930,ecx=vm,edx=pos)
        for frame in range(101):
            result=0 if frame==0 else o.call(0x406690,ecx=vm)
            row=[result,*o.unpack(0x4a6d80,'H2xI'),*o.unpack(vm+0x530,'2I'),o.unpack(vm+0x18,'i')[0],*o.unpack(vm+0x5e0,'3f'),o.unpack(extra+0x300,'f')[0],*o.unpack(extra+0x304,'iifII')]
            for n in range(64):
                row.extend(o.unpack(extra+n*8,'2f'));b,g,r,alpha=o.unpack(extra+0x200+n*4,'4B');row.extend((r,g,b,alpha))
            expected.append(row)
    with tempfile.TemporaryDirectory(prefix='th16-jagged-')as raw:
        p=Path(raw);(p/'cases.lua').write_text('return '+lua(cases));(p/'run.lua').write_text(LUA);actual=subprocess.check_output(['luajit',str(p/'run.lua'),str(p/'cases.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for n,(line,want)in enumerate(zip(actual,expected)):
        got=list(map(float,line.split()));assert len(got)==len(want),(len(got),len(want))
        for field,(x,y)in enumerate(zip(got,want)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(n//101,n%101,field,x,y)
    path='mod/GAME/original/16/anm_jagged.lua';receipt=dict(exe_sha256=identity['sha256'],cases=len(cases),states=len(expected),max_absolute_error=maximum,
        scope='完整406510/406930/406690，核对蓝/灰两类、三倍率、unsafe RNG、64点全部坐标/颜色、折线时间、VM层/标志/位置；malloc/memset为边界，不核对蓝线alpha插值器或LineStrip GPU绘制、Bomb、整游戏。',code_sha256=hashlib.sha256((ROOT/path).read_bytes()).hexdigest())
    (ROOT/'tools/official-six/verification-th16-jagged.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n');print('TH16折线特效原EXE对照通过',len(cases),'组、',len(expected),'份完整状态，最大差',maximum)
if __name__=='__main__':main()
