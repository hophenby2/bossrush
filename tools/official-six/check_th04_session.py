#!/usr/bin/env python3
"""完整资源/阻塞对话/索引显示烟测，明确区分原生及逐像素原作对照。"""
import argparse,hashlib,json,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--rank',type=int,choices=range(5),required=True);p.add_argument('--character',type=int,choices=range(2),required=True);p.add_argument('--out',type=Path,required=True);a=p.parse_args()
    assert not a.out.exists();a.out.mkdir(parents=True);log=a.out/'trace.txt'
    with log.open('w')as f:proc=subprocess.run(['luajit','tools/official-six/check_th04_session.lua',str(a.rank),str(a.character)],cwd=ROOT,stdout=f,stderr=subprocess.STDOUT,timeout=180)
    assert proc.returncode==0,log.read_text()[-2000:]
    rows=[line.split()for line in log.read_text().splitlines()];ends=[r for r in rows if r[0]=='END'];assert len(ends)==1;end=ends[0]
    assert end[1]==('extra'if a.rank==4 else'bad'if a.rank==0 else'good');assert int(end[5])>0 and int(end[6])>0
    phases=[dict(frame=int(r[1]),state=r[2],indexed_fnv=int(r[3]))for r in rows if r[0]=='DRAW'];reads={r[1]:dict(decoded=int(r[2]),consumed=int(r[3]))for r in rows if r[0]=='READ'}
    files=sorted((ROOT/'mod/GAME/original/pc98').glob('*.lua'))+[ROOT/'tools/official-six/check_th04_session.lua',Path(__file__),ROOT/'tools/official-six/pc98-raw-4-manifest.json']
    report=dict(passed=True,rank=a.rank,character=a.character,result=end[1],game_frames=int(end[2]),refreshes=int(end[3]),renders=int(end[4]),dialog_refreshes=int(end[5]),dialog_requests=int(end[6]),audio_requests=int(end[7]),phases=phases,read_extents=reads,trace=str(log),trace_sha256=hashlib.sha256(log.read_bytes()).hexdigest(),sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files},scope='Lua完整场景及离线原始素材烟测，显式关闭自机受弹消费；包含真实对话指令/动态图像槽、四面地毯/五面星、按64帧及阶段边界采样的索引绘制、两次Bomb每帧和重复绘制保留页不变、结束释放。无实际音频后端、无Metal、无HUD/标题/对话文字像素，非上游整屏逐像素对照或正式练习验收。')
    (ROOT/f'tools/official-six/verification-th04-session-smoke-{a.character}-{a.rank}.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04完整场景烟测通过',a.character,a.rank,report['game_frames'],'逻辑帧',report['renders'],'次采样绘制')
if __name__=='__main__':main()
