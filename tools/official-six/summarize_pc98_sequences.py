#!/usr/bin/env python3
"""核验PC-98正式顺序路线的同一MAIN跨章延续及最后释放。"""
import argparse,hashlib,json
from pathlib import Path
from native import ROOT,render_errors
from summarize_th12_practice import bundled,read,images
def inspect(path):
    root=path.resolve();request=read(root/'request.json');result=read(root/'result.json');report=result['report'];fingerprints=read(root/'fingerprints.json')
    assert result['exit_code']==0 and not render_errors(root/'stdout.log')and report['passed']and report['finished']and not report['errors']
    assert report['run_id']==request['run_id']and report['source_fingerprint']==request['source_fingerprint']and report['key']==request['key']and report['machine']==request['machine']
    assert hashlib.sha256(json.dumps(fingerprints['code'],sort_keys=True).encode()).hexdigest()==request['source_fingerprint'];bundled(root/'Boss Rush HD.app',fingerprints)
    assert report['window']==dict(visible=False,focused=False,activation_policy=2)
    chapters=report['chapters'];extra=request['key'].endswith('extra');count=1 if extra else 5 if request['key'].startswith('th02')else 6
    assert len(chapters)==count and all(c['ticks']>0 and c['draws']>0 and c['captured']for c in chapters)
    assert all(c['held']and not c['stopped']for c in chapters[:-1])and chapters[-1]['stopped']and not chapters[-1]['held']
    assert len({c['root_name']for c in chapters})==1 and all(c['same_root']for c in chapters[1:])
    return dict(snapshot_directory=str(root),request=request,result=result,fingerprints=fingerprints,screenshots=images(root),result_sha256=hashlib.sha256((root/'result.json').read_bytes()).hexdigest())
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--run',type=Path,action='append',required=True);a=p.parse_args();runs=[inspect(p)for p in a.run]
    report=dict(passed=True,diagnostic=True,scope='列出冻结快照中TH02/TH04正式顺序入口的原作自机路线。普通关卡前各章持有同一原作MAIN，最后一章停止、释放并返回标题；Extra独立停止。检查包含实际无头窗口/Metal绘制、章节截图和工具内的敌弹/执行体释放断言。不同快照分别绑定，不代表当前统一版本、项目机体、实际声音、其它平台或六作完成。',runs=runs)
    output=ROOT/'tools/official-six/verification-pc98-sequences.json';output.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('PC-98正式顺序已归档',len(runs),'条路线、',sum(len(x['result']['report']['chapters'])for x in runs),'章')
if __name__=='__main__':main()
