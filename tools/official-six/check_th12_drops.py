#!/usr/bin/env python3
"""412140敌机掉落分布、清空和原始随机数消耗对照。"""
import argparse,hashlib,itertools,json,math,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
local D=dofile('mod/GAME/original/12/drops.lua')
local R=dofile('mod/GAME/original/12/random.lua')
for _,v in ipairs(dofile(arg[1]))do
 local random=R.new(v.seed);local effect={width=v.width,height=v.height,values={}}
 for i,n in ipairs(v.counts)do effect.values[i]=n end
 local out={}
 D.distribute(effect,{12,128,-2},R.adapter(random),function(kind,p,angle,speed)
  for _,n in ipairs({kind,unpack(p)})do out[#out+1]=n end;out[#out+1]=angle;out[#out+1]=speed
 end)
 out[#out+1]=random.seed;out[#out+1]=random.calls
 for i,n in ipairs(out)do out[i]=string.format('%.17g',n)end;print(table.concat(out,' '))
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    identity=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    effect=o.scratch;point=effect+0x1000;o.pack(point,'3f',12,128,-2);emissions=[]
    def spawn(uc,address,size,user):
        sp=uc.reg_read(REGISTERS['esp']);ret,kind,at=o.unpack(sp,'3I')
        emissions.extend([kind,*o.unpack(at,'3f'),*o.unpack(sp+12,'2f')]);uc.reg_write(REGISTERS['eax'],0)
        uc.reg_write(REGISTERS['esp'],sp+20);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,spawn,begin=0x4273f0,end=0x4273f0)
    cases=[dict(seed=seed,width=w,height=h,counts=counts)for seed,w,h,counts in itertools.product((0,1,12345,65535),(0,32,48.5),(0,32,24.5),
        ([0]*19,[1]*19,[2 if i in(0,1,9,17)else 0 for i in range(19)]))]
    expected=[]
    for c in cases:
        o.pack(effect,'20i2f',0,*c['counts'],c['width'],c['height']);o.pack(0x4ce568,'HHI',c['seed'],0,0);emissions.clear()
        o.call(0x412140,args=(effect,),edi=point);assert o.read(effect+4,76)==bytes(76)
        expected.append([*emissions,o.unpack(0x4ce568,'H')[0],o.unpack(0x4ce56c,'I')[0]])
    with tempfile.TemporaryDirectory(prefix='th12-drops-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=[list(map(float,line.split()))for line in subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()]
    assert len(expected)==len(actual);maximum=0
    for ci,(left,right)in enumerate(zip(expected,actual)):
        assert len(left)==len(right),(ci,left,right)
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=1e-6),(ci,k,x,y)
    receipt={'exe_sha256':identity['sha256'],'cases':len(cases),'max_absolute_error':maximum,
        'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/12/drops.lua').read_bytes()).hexdigest(),
        'scope':'完整412140含18类型遍历、19计数清空、空掉落随机数消耗和随机偏移；物品工厂为捕获服务边界，不含原生游戏验收'}
    (ROOT/'tools/official-six/verification-th12-drops.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 敌机掉落分布',len(cases),'组通过，最大差',maximum)
if __name__=='__main__':main()
