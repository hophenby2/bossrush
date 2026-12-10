#!/usr/bin/env python3
"""核验指定作品的实际顺序入口快照，保留各自源码/应用身份与章节记录。"""
import argparse,json
from pathlib import Path
from native import ROOT
from summarize_th12_practice import run
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--game',type=int,choices=(11,12),required=True)
    p.add_argument('--run',type=Path,action='append',required=True);a=p.parse_args()
    rows=[run(path.resolve(),True)for path in a.run]
    for item in rows:
        assert item['request']['key']in(f'th{a.game}_lunatic',f'th{a.game}_extra')
        assert item['result']['report'].get('game',a.game)==a.game
    receipt=dict(scope=f'TH{a.game}正式顺序入口的实际无头/Metal运行，只覆盖列出的机体、路线和固定源码；阶段记录保留非攻击退场程序，不能把它们当作额外符卡。不是其他平台或六作完整验收。',runs=rows)
    output=ROOT/f'tools/official-six/verification-th{a.game}-sequence.json'
    output.write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print(f'TH{a.game}顺序流程已核验归档',len(rows),'次，共',sum(len(r['result']['report']['chapters'])for r in rows),'章')
if __name__=='__main__':main()
