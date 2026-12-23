"""Run the exported entries through the native VM without a graphics context."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import argparse
import re
import subprocess
from export import ROOT, OUT


def cases():
    data=(ROOT/'mod/GAME/original/bsm/catalog.lua').read_text()
    for number,rank,script in re.findall(r'id=(\d+),rank=(\d+).*?source="([^"]+)"',data):
        craft=next((int(c) for c,ids in re.findall(r'\["\d:(\d):\d"\]=\{([^}]+)\}',data)
                    if number in ids.split(',')),0)
        yield number,rank,script,str(craft)


def run(case):
    number,rank,script,craft=case
    cmd=[args.probe,OUT/'script.bin',script,rank,craft,'36000',str(args.keys)]
    result=subprocess.run(cmd,capture_output=True,text=True,timeout=300)
    ok=result.returncode==0 and result.stdout.rstrip().endswith(' done') and int(result.stdout.split()[4])>0
    print('PASS' if ok else 'FAIL',number,result.stdout.strip() or script,result.stderr.strip(),flush=True)
    return ok


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('probe',type=Path)
    parser.add_argument('--keys',type=int,default=0)
    parser.add_argument('--jobs',type=int,default=5)
    args=parser.parse_args()
    with ThreadPoolExecutor(args.jobs) as pool:
        checks=list(pool.map(run,cases()))
    print(sum(checks),'/',len(checks))
    raise SystemExit(int(not all(checks)))
