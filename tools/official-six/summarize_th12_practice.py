#!/usr/bin/env python3
"""核验TH12正式练习/顺序结果与冻结资源，保存范围明确的原生运行凭据。"""
import argparse,hashlib,json,subprocess
from pathlib import Path
from PIL import Image,ImageStat
from native import ROOT,validate,render_errors

def read(path):return json.loads(path.read_text())
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def bundled(app,hashes):
    for name,want in hashes['code'].items():
        relative=name.replace('macos/lua/','macos/',1)if name.startswith('macos/lua/')else name
        if relative.startswith('android/lua/'):relative=relative.replace('android/lua/','android/',1)
        path=app/'Contents/Resources/game'/relative
        assert path.is_file(),name
        if path.suffix.lower()=='.png':
            from native_assets import pixel_digest
            assert pixel_digest(path)==want,name
        elif path.suffix.lower()in('.bin','.wav','.ogg'):
            assert digest(path)==want,name
        else:assert hashlib.sha256(path.read_text(encoding='utf-8-sig').encode()).hexdigest()==want,name
    assert digest(app/'Contents/MacOS/BossRushHD')==hashes['binary']
def images(root):
    out=[]
    for path in sorted((root/'data/bossrush/snapshot').rglob('*.png')):
        with Image.open(path)as image:
            image.load();assert image.width>0 and image.height>0
            out.append(dict(path=str(path.relative_to(root)),sha256=digest(path),size=list(image.size),
                mean_rgb=ImageStat.Stat(image.convert('RGB')).mean))
    return out
def run(root,sequence=False):
    request,result=read(root/'request.json'),read(root/'result.json');report=result['report']
    assert result['exit_code']==0 and not result.get('error')
    assert not render_errors(root/'stdout.log'),render_errors(root/'stdout.log')
    assert request['run_id']==report['run_id']and request['source_fingerprint']==report['source_fingerprint']
    assert report.get('passed')and report.get('finished')and not report.get('errors')
    if sequence:
        window=report['window'];assert window['visible']is False and window['focused']is False and window['activation_policy']==2
        assert report['key']==request['key']and report['machine']==request['machine']
        assert report['chapters']and all(c['stopped']and c['ticks']>0 and c['draws']>0 for c in report['chapters'])
    else:validate(report,request)
    fingerprints=read(root/'fingerprints.json')
    assert hashlib.sha256(json.dumps(fingerprints['code'],sort_keys=True).encode()).hexdigest()==request['source_fingerprint']
    app=root/'Boss Rush HD.app'
    if app.is_dir():bundled(app,fingerprints)
    return dict(output_directory=str(root),request=request,result=result,screenshots=images(root),fingerprints=fingerprints)
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--practice',type=Path)
    p.add_argument('--game',type=int,choices=(11,12),default=12)
    p.add_argument('--sequence',type=Path,action='append',default=[])
    p.add_argument('--project',type=Path,action='append',default=[]);a=p.parse_args()
    assert a.practice or a.sequence or a.project
    if a.practice:
        root=a.practice.resolve();item=run(root/'run');snapshot=read(root/'snapshot.json')
        assert snapshot['source_fingerprint']==item['request']['source_fingerprint']
        assert snapshot['code_sha256']==item['fingerprints']['code']
        assert snapshot['binary_sha256']==item['fingerprints']['binary']
        bundled(root/'Boss Rush HD.app',item['fingerprints'])
        for name,want in snapshot['code_sha256'].items():
            path=root/'source'/name
            if path.suffix.lower()=='.png':
                from native_assets import pixel_digest
                assert pixel_digest(path)==want,name
            else:assert hashlib.sha256(path.read_text(encoding='utf-8-sig').encode()).hexdigest()==want,name
        ids=[int(x)for x in subprocess.check_output(['luajit','-e',f"for _,c in ipairs(dofile('mod/GAME/original/{a.game}/catalog.lua').cases)do print(c.id)end"],cwd=root/'source',text=True).splitlines()]
        request,report=item['request'],item['result']['report']
        count=94 if a.game==11 else 78
        assert len(ids)==count and len(set(ids))==count and len(report['records'])==count*2
        assert not request.get('case_id')and not request.get('machine')and set(request['modes'])=={'timeout','defeat'}
        assert {(r['id'],r['mode'])for r in report['records']}=={(i,m)for i in ids for m in('timeout','defeat')}
        receipt=dict(scope=f'TH{a.game}全部{count}项正式符卡练习入口，默认原作机体，超时与射击击破{count*2}流程；实际无头窗口和Metal绘制、独立数据及返回标题清场。仅冻结源码版本，不代表六作整体或其他平台验收。',
            snapshot_directory=str(root),snapshot=snapshot,run=item)
        (ROOT/'tools/official-six'/f'verification-th{a.game}-practice.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
        print(f'TH{a.game}正式练习{count*2}流程已核验归档，截图',len(item['screenshots']))
    if a.sequence or a.project:
        sequences=[run(path.resolve(),True)for path in a.sequence]
        projects=[run(path.resolve())for path in a.project]
        for item in projects:
            assert item['request']['works']==[dict(game=12,code='TH45',level=43)]
            assert item['request']['machine'].startswith('project:')
        receipt=dict(scope='TH12正式顺序/关卡练习与项目自机专项；每次请求和源码指纹分别保留，只有列出的机体、章节与触发条件实测通过。项目自机条目运行前由native.py核验打包资源；其当次应用未冻结，不能重新验证其旧包。非六作完整验收。',
            sequences=sequences,project_practice=projects)
        (ROOT/'tools/official-six/verification-th12-integration.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
        print('TH12连续流程',len(sequences),'次，项目练习',len(projects),'次已核验归档')
if __name__=='__main__':main()
