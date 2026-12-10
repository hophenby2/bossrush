#!/usr/bin/env python3
"""把实际Random.cpp编译为无锁单线程参考，对比混合16/32位调用及状态回绕。"""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
from check_th11_emitters import run,ROOT


def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--source',type=Path,required=True)
    args=ap.parse_args();source=(args.source/'src/Random.cpp').read_text()
    source='\n'.join(x for x in source.splitlines() if not x.startswith('#include'))
    # VC9接受的双词函数式cast在Clang改成等价标准语法；不改随机算法。
    source=source.replace('unsigned int(high)','static_cast<unsigned int>(high)')
    cpp=r'''
#include <cstdint>
#include <iostream>
#define __stdcall
struct RandomStateView {unsigned short seed,unknown02;unsigned int calls;};
struct Runtime {unsigned flags=0;int criticalSections[11]{},criticalDepth[11]{};}g_MainRuntime;
void EnterCriticalSection(int*){}void LeaveCriticalSection(int*){}
'''+source+r'''
int main() {
    for(unsigned seed:{0u,1u,65535u,0x9630u,0x6553u}) {
        RandomStateView state{(unsigned short)seed,0,0xfffffff0u};
        for(int i=0;i<1024;i++) {
            unsigned value=i%3?RandomNext32(&state):RandomNext16(&state);
            std::cout<<seed<<','<<i<<','<<value<<','<<state.seed<<','<<state.calls<<'\n';
        }
    }
}
'''
    lua=r'''
local R=dofile('mod/GAME/original/11/random.lua')
for _,seed in ipairs({0,1,65535,0x9630,0x6553}) do
    local r=R.new(seed,0xfffffff0)
    for i=0,1023 do
        local n=i%3==0 and R.next16(r) or R.next32(r)
        print(string.format('%d,%d,%u,%d,%u',seed,i,n,r.seed,r.calls))
    end
end
'''
    with tempfile.TemporaryDirectory(prefix='th11-rng-reference-') as raw:
        temp=Path(raw);(temp/'reference.cpp').write_text(cpp);(temp/'check.lua').write_text(lua)
        run(['c++','-std=c++17','-O2',temp/'reference.cpp','-o',temp/'reference'])
        native=run([temp/'reference']);actual=run(['luajit',temp/'check.lua'],cwd=ROOT)
        if native!=actual:
            for i,(n,a) in enumerate(zip(native.splitlines(),actual.splitlines())):
                if n!=a:raise AssertionError(f'第{i+1}行 C++={n!r}, Lua={a!r}')
            raise AssertionError('行数不同')
    receipt={'scope':'TH11共享随机源；单线程；混合16/32位调用、状态和计数器回绕',
             'source_commit':run(['git','-C',args.source,'rev-parse','HEAD']).decode().strip(),
             'source_sha256':hashlib.sha256((args.source/'src/Random.cpp').read_bytes()).hexdigest(),
             'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/11/random.lua').read_bytes()).hexdigest(),
             'rows':len(actual.splitlines()),'sha256':hashlib.sha256(actual).hexdigest()}
    (ROOT/'tools/official-six/verification-th11-random.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print(f'TH11 {receipt["rows"]}行随机输出、状态和计数器与C++一致')

if __name__=='__main__':main()
