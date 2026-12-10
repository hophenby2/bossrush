#!/usr/bin/env python3
"""固定原始TH16 EXE，直接比较随机输出、SSE单精度结果与状态回绕。"""
import argparse,hashlib,json,struct,subprocess,tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from unicorn.x86_const import UC_X86_REG_FPCW,UC_X86_REG_MXCSR
ROOT=Path(__file__).resolve().parents[2]
METHODS=(('next16',0x402b70),('next32',0x402be0),('float01',0x402c70),
         ('signed',0x402cb0),('angle',0x402cf0),('signed_angle',0x406320))
LUA=r'''
local R=dofile('mod/GAME/original/16/random.lua')
local ffi=require('ffi');local word=ffi.new('union{float f;uint32_t u;}')
local names={'next16','next32','float01','signed','angle','signed_angle'}
for _,seed in ipairs({0,1,65535,0x9630,0x6553,32768})do
 local r=R.new(seed,0xfffffff0)
 for i=0,1023 do
  local kind=i%6+1;local value=R[names[kind]](r)
  if kind>2 then word.f=value;value=tonumber(word.u)end
  print(string.format('%u %u %u',value,r.seed,r.calls))
 end
end
local r=R.new(123,456)
assert(R.range16(r,0)==0 and R.range32(r,0)==0 and r.seed==123 and r.calls==456)
'''
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--inputs',type=Path,required=True);a=p.parse_args()
    meta=json.loads((a.inputs/'sources.json').read_text())['games']['16']
    identity=meta['inputs']['exe'];o=PE32Oracle(identity['path'],identity['sha256'])
    o.pack(0x4c10b6,'B',0) # 单线程参照，关闭原始可选Windows临界区。
    o.uc.reg_write(UC_X86_REG_FPCW,0x37f);o.uc.reg_write(UC_X86_REG_MXCSR,0x1f80)
    state,result=o.scratch,o.scratch+0x300
    wrappers={}
    for kind,(name,address)in enumerate(METHODS):
        if kind<2:continue
        wrapper=o.scratch+0x100+kind*32;wrappers[kind]=wrapper
        call=b'\xe8'+struct.pack('<i',address-wrapper-5)
        store=(b'\xf3\x0f\x11\x05'if name=='signed_angle'else b'\xd9\x1d')+struct.pack('<I',result)
        o.write(wrapper,call+store+b'\xc3')
    expected=[]
    for seed in(0,1,65535,0x9630,0x6553,32768):
        o.pack(state,'HHI',seed,0,0xfffffff0)
        for i in range(1024):
            kind=i%6;name,address=METHODS[kind]
            if kind<2:
                value=o.call(address,ecx=state)
                if kind==0:value&=0xffff
            else:
                o.call(wrappers[kind],ecx=state)
                value=o.unpack(result,'I')[0]
            expected.append(f'{value} {o.unpack(state,"H")[0]} {o.unpack(state+4,"I")[0]}')
    with tempfile.TemporaryDirectory(prefix='th16-random-')as raw:
        script=Path(raw)/'run.lua';script.write_text(LUA)
        actual=subprocess.check_output(['luajit',str(script)],cwd=ROOT,text=True).splitlines()
    assert len(actual)==len(expected)
    for i,(want,got)in enumerate(zip(expected,actual)):assert want==got,(i,want,got)
    receipt=dict(exe_sha256=identity['sha256'],source_commit=meta['commit'],rows=len(actual),
        scope='原始EXE随机源；单线程无锁，混合16/32位与四种float接口，逐位比较、计数回绕；零范围不消费随机数。',
        float_comparison='IEEE-754 binary32位模式',sha256=hashlib.sha256(('\n'.join(actual)+'\n').encode()).hexdigest(),
        code_sha256={str(path.relative_to(ROOT)):hashlib.sha256(path.read_bytes()).hexdigest()for path in
            (ROOT/'mod/GAME/original/16/random.lua',ROOT/'mod/GAME/original/11/random.lua',ROOT/'mod/GAME/original/modern_vm.lua')})
    (ROOT/'tools/official-six/verification-th16-random.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH16 原始EXE随机源逐位通过',len(actual),'行')
if __name__=='__main__':main()
