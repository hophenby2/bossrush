#!/usr/bin/env python3
"""以独立CPU程序重放真实原生声音轨迹，逐字节比对提交音频设备前的完整PCM。"""
import argparse,hashlib,json,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--run',type=Path,required=True);p.add_argument('--out',type=Path,required=True);a=p.parse_args();run=a.run.resolve();out=a.out.resolve();assert not out.exists();out.mkdir(parents=True);r=json.loads((run/'result.json').read_text());report=r['report'];assert report['passed']and report['finished'];manifest=json.loads((ROOT/'tools/official-six/pc98-pmd-source.json').read_text());sources=[ROOT/n for n in manifest['files']if n.endswith('.cpp')]
 for n,v in manifest['files'].items():assert hashlib.sha256((ROOT/n).read_bytes()).hexdigest()==v['sha256']
 probe=out/'replay';subprocess.run(['c++','-std=c++17','-O2','-I'+str(ROOT/'android/native'),str(ROOT/'tools/official-six/pc98_pmd_replay.cpp'),*map(str,sources),'-o',str(probe)],check=True);records=[];base=run/'data/bossrush'
 for row in report['records']:
  trace=[]
  for op in row['trace']:
   if op['kind']=='load':load=row['loads'][op['input']-1];trace.append(f'L {int(load["effects"])} {base/load["path"]}')
   elif op['kind']=='command':trace.append(f'C {op["value"]}')
   elif op['kind']=='advance':trace.append(f'A {op["value"]}')
   else:raise ValueError(op)
  path=out/f'th{row["game"]:02}.txt';path.write_text('\n'.join(trace)+'\n');pcm=path.with_suffix('.pcm');subprocess.run([str(probe),str(path),str(pcm)],check=True);want=(base/row['pcm_path']).read_bytes();got=pcm.read_bytes();assert got==want,f'TH{row["game"]} queue PCM differs';records.append(dict(game=row['game'],samples=len(got)//4,sha256=hashlib.sha256(got).hexdigest(),operations=len(trace)));print('实际队列PCM独立重放一致',row['game'],len(got)//4)
 files=[Path(__file__),ROOT/'tools/official-six/pc98_pmd_replay.cpp',*map(lambda n:ROOT/n,manifest['files'])];receipt=dict(passed=True,run=str(out),native_run=str(run),native_report_sha256=hashlib.sha256((run/'result.json').read_bytes()).hexdigest(),records=records,sha256={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()for p in files},scope='原生真实设备的全部装载字节、INT60命令与纳秒轨迹，在无设备的独立CPU进程重放；完整PCM逐字节一致。覆盖暂停时独立推进。共同使用已导入PMD/YMFM算法，不声称与实体PC-98录音相同。');(ROOT/'tools/official-six/verification-pc98-audio-replay.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
if __name__=='__main__':main()
