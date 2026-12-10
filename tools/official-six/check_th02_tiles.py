#!/usr/bin/env python3
"""直接执行原MAIN失效函数，比较包含负top相邻全局别名的完整1251字节。"""
import argparse,hashlib,json,subprocess
from pathlib import Path
from th02_original_machine import Machine,MAIN_SHA
from check_th02_sparks import fnv
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--main',type=Path,required=True);p.add_argument('--cases',type=int,default=12288);a=p.parse_args();m=Machine(a.main)
    lua=subprocess.Popen(['luajit','tools/official-six/check_th02_tiles.lua',str(a.cases)],cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True);trace=hashlib.sha256()
    try:
        for f in range(a.cases):
            m.write(0x4df6,bytes((i*17+f*31)%256 for i in range(1251)));m.byte(0x4e0e,f%3);m.word(0x28d4,f*13%400)
            m.call(0x45fc,(f*29%560-64,f*37%464-48,(1,8,16,32,48,64,96,384)[f//3%8],(1,8,16,32,48,64,96,368)[f//24%8]))
            row=f'{f} {fnv(m.read(0x4df6,1251))}';actual=lua.stdout.readline()
            if actual.split()!=row.split():raise ValueError(dict(case=f,expected=row,actual=actual))
            trace.update((row+'\n').encode())
        assert not lua.stdout.readline();assert lua.wait()==0,lua.stderr.read()
    finally:
        if lua.poll()is None:lua.terminate();lua.wait()
    files=[Path(__file__),ROOT/'tools/official-six/check_th02_tiles.lua',ROOT/'mod/GAME/original/pc98/th02_tiles.lua',ROOT/'tools/official-six/th02_original_machine.py']
    report=dict(passed=True,main_sha256=MAIN_SHA,cases=a.cases,bytes=a.cases*1251,trace_sha256=trace.hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='原MAIN.EXE的45FC失效函数直接执行，三个图块模式、多尺寸/双页滚动及负top，比较新行/模式/600字节图块环/未用字节/600脏标记/24列标记/全量标记全部1251字节，保留unsigned负top分支导致的真实相邻全局别名。其余滚动/合成函数尚未由此检查证明，不代表像素或原生MAIN。')
    (ROOT/'tools/official-six/verification-th02-tiles-invalidate.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH02原MAIN图块失效通过',a.cases,'组')
if __name__=='__main__':main()
