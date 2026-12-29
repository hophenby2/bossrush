"""用共享的 ph3sx 运行层执行练习或整面，并读取实际渲染队列。"""
from concurrent.futures import ThreadPoolExecutor
import argparse
import re
import subprocess
from pathlib import Path
from import_game import OUT


def cases():
    for case,rank,stage,path,role in re.findall(
            r'id=(\d+),rank=(\d+),stage=(\d+),chapter=".*?",source="(.+?)",role="(\w+)"',
            (OUT/'catalog.lua').read_text(encoding='utf-8')):
        yield int(case),int(rank),int(stage),path,role


def run(row):
    case,rank,stage,path,role=row
    variant=re.search(r'spell\d+([rmsh])\.dnh$',path)
    player='rmsh'.index(variant[1]) if variant else (case-1)%4
    cmd=[args.probe,OUT/'script.bin',path,str(rank),str(player)]
    if args.sequence:cmd.append('sequence')
    try:
        r=subprocess.run(cmd,capture_output=True,text=True,timeout=600)
        print('PASS' if not r.returncode else 'FAIL',case,path,rank,player,r.stdout.strip(),
              r.stderr.strip().replace('\n',' ')[-360:],flush=True)
        return not r.returncode
    except subprocess.TimeoutExpired:
        print('TIMEOUT',case,path,flush=True)
        return False


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('probe',type=Path)
    parser.add_argument('--sequence',action='store_true')
    parser.add_argument('--jobs',type=int,default=5)
    parser.add_argument('--cases',nargs='+',type=int)
    args=parser.parse_args()
    entries=list(cases())
    if args.sequence:entries=[r for r in entries if r[1] in (3,4,5) and re.search('/stage0[1-8].dnh$',r[3])]
    if args.cases:
        entries=[r for r in entries if r[0] in args.cases]
        if len(entries)!=len(set(args.cases)):parser.error('未知编号')
    assert entries
    with ThreadPoolExecutor(args.jobs) as executor:checks=list(executor.map(run,entries))
    print(sum(checks),'/',len(checks))
    raise SystemExit(int(not all(checks)))
