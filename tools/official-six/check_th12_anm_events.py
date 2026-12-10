#!/usr/bin/env python3
"""用真实 pl01/7 字节码比较同帧多事件、返回点、停止和淡出。"""
import argparse,hashlib,json,math,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle,REGISTERS
from lua_data import lua
from unicorn import UC_HOOK_CODE
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
LUA=r'''
dofile('THlib/anm/original.lua')
for _,c in ipairs(dofile(arg[1]))do
 local v=OriginalANM.new(12,'pl01',7)
 local function dump()
  local out={v.finished and 1 or 0,v.stopped and 1 or 0,v.time,v.scale[1],v.scale[2],v.color[1],v.color[2],v.color[3],v.u,v.v}
  for i,n in ipairs(out)do out[i]=string.format('%.9g',n)end;print(table.concat(out,' '))
 end
 dump()
 for _,events in ipairs(c.steps)do for _,id in ipairs(events)do OriginalANM.signal(v,id)end;OriginalANM.step(v,c.scale);dump()end
end
'''
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--inputs',required=True,type=Path);a=ap.parse_args()
    info=json.loads((a.inputs/'sources.json').read_text())['games']['12']['inputs'];identity=info['exe']
    path=a.inputs/'th12/pl01.anm';raw=path.read_bytes();assert hashlib.sha256(raw).hexdigest()==info['files']['pl01.anm']['sha256']
    assert struct.unpack_from('<I',raw)[0]==7;ns,nc=struct.unpack_from('<HH',raw,4)
    entries=[struct.unpack_from('<iI',raw,64+ns*4+i*8)for i in range(nc)];at=dict(entries)[7];end=dict(entries)[8];script=raw[at:end]
    assert struct.unpack_from('<hHhH',script)==(68,12,0,0)
    o=PE32Oracle(identity['path'],identity['sha256']);vm=o.scratch;code=vm+0x10000
    o.pack(0x4d52d4,'I',1);o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80);o.write(code,script)
    # 只隔离贴图绑定；事件处理、保存/恢复指令、插值与时间全部执行原 EXE。
    def bind(uc,address,size,user):
        current=uc.reg_read(REGISTERS['eax']);o.pack(current+0x58,'2f',8,8);o.pack(current+0x3e4,'h',uc.reg_read(REGISTERS['ecx']))
        sp=uc.reg_read(REGISTERS['esp']);ret=o.unpack(sp,'I')[0];uc.reg_write(REGISTERS['eax'],0);uc.reg_write(REGISTERS['esp'],sp+4);uc.reg_write(REGISTERS['eip'],ret)
    o.uc.hook_add(UC_HOOK_CODE,bind,begin=0x454b80,end=0x454b80)
    cases=[]
    for scale in(.5,.995,1,1.5):
        for pattern in([2],[3,2],[2,3],[3],[777]):
            steps=[pattern if frame%3==0 else []for frame in range(60)]+[[1]]+[[]for _ in range(20)]
            cases.append(dict(scale=scale,steps=steps))
    expected=[]
    for c in cases:
        o.write(vm,bytes(0x4b4));o.pack(vm+0x40,'2f',1,1);o.pack(vm+0x50,'2f',1,1);o.pack(vm+0x3bc,'2I',0xffffffff,0xffffffff)
        o.pack(vm+0x68,'iifII',-1,0,0,0x4b2ed0,1);o.pack(vm+0x3ec,'2I',code,code);o.pack(0x4b2ed0,'f',1)
        def snapshot():
            flags=o.unpack(vm+0x47c,'I')[0];color=o.unpack(vm+0x3bc,'I')[0]
            expected.append([int(o.unpack(vm+0x3f0,'I')[0]==0),int(bool(flags&0x2000)),o.unpack(vm+0x70,'f')[0],*o.unpack(vm+0x40,'2f'),
                (color>>16)&255,(color>>8)&255,color&255,*o.unpack(vm+0x60,'2f')])
        o.call(0x455630,args=(vm,));snapshot();o.pack(0x4b2ed0,'f',c['scale'])
        for events in c['steps']:
            # Notify 无回调且无related节点时仅覆写event字。
            for value in events:o.pack(vm+0x3c4,'h',value)
            o.call(0x455630,args=(vm,));snapshot()
    with tempfile.TemporaryDirectory(prefix='th12-anm-events-')as raw:
        t=Path(raw);(t/'input.lua').write_text('return '+lua(cases));(t/'r.lua').write_text(LUA)
        actual=subprocess.check_output(['luajit',str(t/'r.lua'),str(t/'input.lua')],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected);maximum=0
    for i,(left,line)in enumerate(zip(expected,actual)):
        right=list(map(float,line.split()));assert left[0]==right[0],(i,left,right)
        if left[0]:continue
        for k,(x,y)in enumerate(zip(left,right)):
            maximum=max(maximum,abs(x-y));assert math.isclose(x,y,abs_tol=2e-5,rel_tol=2e-6),(i,k,x,y,left,right)
    receipt={'exe_sha256':identity['sha256'],'anm_sha256':hashlib.sha256(path.read_bytes()).hexdigest(),
        'script_sha256':hashlib.sha256(script).hexdigest(),'cases':len(cases),'frames':len(expected),'max_absolute_error':maximum,
        'runtime_sha256':hashlib.sha256((ROOT/'THlib/anm/original.lua').read_bytes()).hexdigest(),
        'scope':'原始 pl01/7 字节码及455630完整事件/返回/插值执行，贴图绑定为8×8边界；无回调/related节点的Notify存储环境；不含像素或整游戏验收'}
    (ROOT/'tools/official-six/verification-th12-anm-events.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH12 ANM 事件差分',len(cases),'组、',len(expected),'帧通过，最大差',maximum)
if __name__=='__main__':main()
