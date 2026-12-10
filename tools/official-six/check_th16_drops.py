#!/usr/bin/env python3
"""TH16真实41A720/41D700：十六类掉落、季节RNG顺序及计数清空。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local D=dofile('mod/GAME/original/16/drops.lua');local R=dofile('mod/GAME/original/16/random.lua')
for _,c in ipairs(dofile(arg[1]))do
 local random=R.new(c.seed);local d={main_type=c.main,area={c.width,c.height},extra_counts={}}
 for i,n in ipairs(c.counts)do d.extra_counts[i-1]=n end
 local out={};D.all(d,{x=12.25,y=128.5,z=-2},random,function(kind,p,angle,speed)
  for _,n in ipairs({kind,p[1],p[2],p[3],angle,speed})do out[#out+1]=n end
 end)
 out[#out+1]=d.main_type;for i=0,16 do out[#out+1]=d.extra_counts[i]end
 out[#out+1]=random.seed;out[#out+1]=random.calls
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',type=Path,required=True);a=ap.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16'];identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    drop=o.scratch;pos=drop+0x1000;o.pack(pos,'3f',12.25,128.5,-2);emissions=[]
    def spawn(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret,kind,at=o.unpack(sp,'3I')
        emissions.extend([kind,*o.unpack(at,'3f'),*o.unpack(sp+16,'2f')]);uc.reg_write(REGISTERS['eax'],0)
        uc.reg_write(REGISTERS['esp'],sp+32);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,spawn,begin=0x430960,end=0x430960)
    patterns=([0]*17,[1]*17,[3 if i in(0,2,7,14,15,16)else 0 for i in range(17)])
    cases=[dict(seed=seed,width=w,height=h,main=main,counts=counts)for seed,w,h,main,counts in itertools.product((0,1,12345,65535),(0,32,48.5),(0,32,24.5),(0,3,16),patterns)]
    expected=[]
    for c in cases:
        o.pack(drop,'18i2f',c['main'],*c['counts'],c['width'],c['height']);o.pack(0x4a6d88,'HHI',c['seed'],0,0);emissions.clear()
        o.call(0x41a720,args=(pos,),ecx=drop)
        expected.append([*emissions,*o.unpack(drop,'18i'),o.unpack(0x4a6d88,'H')[0],o.unpack(0x4a6d8c,'I')[0]])
    with tempfile.TemporaryDirectory(prefix='th16-drops-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(expected)==len(actual);maximum=0;items=0
    for ci,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert len(left)==len(right),(ci,len(left),len(right));items+=(len(left)-20)//6
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=4e-5,rel_tol=2e-6),(ci,k,x,y,cases[ci])
    files=('drops.lua','random.lua')
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],cases=len(cases),items=items,max_absolute_error=maximum,
        scope='完整41A720/41D700：主掉落、十六类型遍历、17计数清空、空掉落RNG、普通分布与季节速度/角度求值顺序；430960物品分配为显式外部边界，不含物品运动和整游戏。',
        code_sha256={p:hashlib.sha256((ROOT/'mod/GAME/original/16'/p).read_bytes()).hexdigest()for p in files})
    (ROOT/'tools/official-six/verification-th16-drops.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 敌机掉落原EXE对照通过',len(cases),'组、',items,'件，最大差',maximum)
if __name__=='__main__':main()
