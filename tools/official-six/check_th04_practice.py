#!/usr/bin/env python3
"""原作MAIN练习预推进与真实原作自机射击/超时边界，不代替原生入口。"""
import argparse,hashlib,json,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--mode',choices=('timeout','defeat'),required=True);p.add_argument('--out',type=Path,required=True);a=p.parse_args()
    assert not a.out.exists();a.out.mkdir(parents=True);log=a.out/'trace.txt'
    files=[*sorted((ROOT/'mod/GAME/original/pc98').glob('*.lua')),*sorted((ROOT/'mod/GAME/original/4').glob('*.lua')),ROOT/'tools/official-six/check_th04_practice.lua',Path(__file__)]
    def hashes():return{str(f.relative_to(ROOT)):hashlib.sha256(f.read_bytes()).hexdigest()for f in files}
    before=hashes()
    count=int(subprocess.check_output(['luajit','-e','print(#dofile("mod/GAME/original/4/practice.lua").cases)'],cwd=ROOT,text=True))
    with log.open('w')as out:r=subprocess.run(['luajit','tools/official-six/check_th04_practice.lua','1',str(count),a.mode],cwd=ROOT,stdout=out,stderr=subprocess.STDOUT,timeout=1200)
    assert r.returncode==0,log.read_text()[-2000:];assert hashes()==before,'检查期间源码发生变化'
    records=[]
    for line in log.read_text().splitlines():
        row=line.split()
        if row[0]!='CASE':continue
        records.append(dict(index=int(row[1]),id=int(row[2]),chapter=row[3],kind=row[4],boss=row[5],phase=row[6],group=row[7],preroll_refreshes=int(row[8]),game_frames=int(row[9]),refreshes=int(row[10]),mode=row[11],reason=row[12]))
    assert len(records)==count and len({r['id']for r in records})==count
    receipt=dict(passed=True,mode=a.mode,records=records,sha256=before,trace=str(log),trace_sha256=hashlib.sha256(log.read_bytes()).hexdigest(),
        scope='Lua原作Session/MAIN的全部练习预推进及完整边界。超时模式不射击；击破模式使用对应路线角色A机体满火力、实际68槽命中，显式关闭受弹消费；脚本攻击按原始定时结束。无Metal/宿主练习/项目机体/音频验收。')
    (ROOT/f'tools/official-six/verification-th04-practice-core-{a.mode}.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH04练习逻辑通过',a.mode,len(records),sum(r['game_frames']for r in records),'逻辑帧')
if __name__=='__main__':main()
