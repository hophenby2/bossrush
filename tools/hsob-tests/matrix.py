"""按实际入口执行 ph3 脚本，隔离进程，记录脚本终点及发弹量。"""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import argparse
import re
import subprocess
from import_game import OUT


def rows():
    script=(OUT/'catalog.lua').read_text(encoding='utf8')
    for number,rank,stage,source,role in re.findall(
            r'id=(\d+),rank=(\d+),stage=(\d+),chapter=".*?",source="(.+?)",role="(\w+)"',script):
        yield int(number),int(rank),int(stage),source,role


def run(row):
    number,rank,stage,script,role=row
    craft=(number-1)%4
    if args.sequence:
        script=f'stg/stage{stage}/road0{stage}.dnh'
        craft=(stage-1)%4
    cmd=[args.probe,OUT/'script.bin',script,str(rank),str(craft),
         str(160000 if args.sequence else 40000),str(args.keys)]
    if args.sequence:cmd.append('sequence')
    try:
        result=subprocess.run(cmd,capture_output=True,text=True,timeout=380)
        output=result.stdout.strip().split()
        ok=result.returncode==0 and len(output)==7 and output[-1]=='done' and int(output[4])>0
        if args.sequence and '/boss/' not in result.stderr:ok=False
        desc=result.stdout.strip() or script
        problem='' if ok else result.stderr[-450:].replace('\n',' ')
    except subprocess.TimeoutExpired:
        ok,desc,problem=False,script,'timeout'
    print('PASS' if ok else 'FAIL',number,desc,problem,flush=True)
    return ok


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('probe',type=Path)
    parser.add_argument('--jobs',type=int,default=6)
    parser.add_argument('--keys',type=int,default=0)
    parser.add_argument('--sequence',action='store_true')
    parser.add_argument('--cases',type=int,nargs='+')
    args=parser.parse_args()
    entries=list(rows())
    if len(entries)!=340:parser.error('真珠岛 1.12 练习表应有 340 个入口')
    if args.sequence:
        entries=[r for r in entries if r[1] in (3,4,5) and re.search(r'/road0\d\.dnh$',r[3])]
    if args.cases:entries=[r for r in entries if r[0] in args.cases]
    if not entries or args.cases and set(args.cases)!={r[0] for r in entries}:
        parser.error('验证编号不存在')
    with ThreadPoolExecutor(args.jobs) as pool:
        checks=list(pool.map(run,entries))
    print(sum(checks),'/',len(checks))
    raise SystemExit(int(not all(checks)))
