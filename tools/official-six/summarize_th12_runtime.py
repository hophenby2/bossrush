#!/usr/bin/env python3
"""校验并归档已完成的固定快照批次；不会替换成当前工作区指纹。"""
import argparse,hashlib,json
from pathlib import Path
from PIL import Image,ImageStat
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('batch',type=Path);ap.add_argument('--report',required=True,type=Path);a=ap.parse_args()
    base=a.batch.resolve();path=base/'batch.json';r=json.loads(path.read_text());app=base/'Boss Rush HD.app'
    assert r['finished']and r['passed']and not r['errors'];assert len(r['records'])==len(r['expected'])
    expected={(x['case_id'],x['mode'])for x in r['expected']};assert expected=={(x['case_id'],x['mode'])for x in r['records']}
    assert sha(app/'Contents/MacOS/BossRushHD')==r['binary_sha256']
    for name,value in r['code_sha256'].items():
        source=(base/'source'/name).read_text(encoding='utf-8-sig')
        assert hashlib.sha256(source.encode()).hexdigest()==value,name
    packed=app/'Contents/Resources/game';android_root=packed/'android'
    cleanup=None
    if not android_root.is_dir():
        cleanup=json.loads((base/'asset-cleanup.json').read_text());assert cleanup['passed']and cleanup['flows']==len(r['records'])
        android_root=base/'bundled-android';assert android_root.is_dir()
    android={'android/'+str(p.relative_to(android_root)):sha(p)for p in sorted(android_root.rglob('*.lua'))}
    records=[]
    for item in r['records']:
        case,mode=item['case_id'],item['mode'];p=Path(item['result']);result=json.loads(p.read_text());q=result['report']
        assert item['exit_code']==result['exit_code']==0 and q==item['report']and q['passed']and q['finished']
        assert q['source_fingerprint']==r['source_fingerprint']and q['case_id']==case and q['mode']==mode
        assert q['window']==dict(visible=False,focused=False,activation_policy=2)
        row=dict(case_id=case,mode=mode,frames=q['frames'],renders=q['renders'],emitted=q['emitted'],
            lasers_emitted=q['lasers_emitted'],sounds_played=q['sounds_played'],reason=q['reason'],result_sha256=sha(p))
        png=p.parent/'data/bossrush/snapshot'/f'official12-{case}-{mode}.png'
        if png.exists():
            with Image.open(png)as im:
                im=im.convert('RGBA');stats=ImageStat.Stat(im.crop((int(im.width*.65),int(im.height*.1),int(im.width*.8),int(im.height*.6))))
            row['screenshot']=dict(path=str(png),sha256=sha(png),right_hud_rgb_mean=stats.mean[:3],right_hud_alpha_mean=stats.mean[3])
        else:assert not q.get('captured'),'结果声明截图但PNG不存在'
        records.append(row)
    report=dict(diagnostic=True,passed=True,finished=True,batch_path=str(path),batch_sha256=sha(path),
        source_fingerprint=r['source_fingerprint'],code_sha256=r['code_sha256'],binary_sha256=r['binary_sha256'],
        bundled_android_lua_sha256=android,bundled_android_provenance='批次完成后直接读取冻结应用；补足旧版fingerprints未纳入android/lua的范围，不改变原批次指纹',
        cases=len(expected)//2,flows=len(records),screenshots=sum('screenshot'in x for x in records),
        frames=sum(x['frames']for x in records),renders=sum(x['renders']for x in records),wall_seconds=r['wall_seconds'],records=records,
        scope=r['scope']+' 此快照早于后续符卡历史、Boss名/星数及同帧倍率修复；图片统计只证明右栏像素存在，不证明所有像素与原作一致。')
    if cleanup:
        report['asset_cleanup']=cleanup
        report['bundled_game_manifest']=dict(path=str(base/'bundled-game-sha256.json'),sha256=sha(base/'bundled-game-sha256.json'))
    a.report.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('冻结快照',report['cases'],'项',report['flows'],'流程',report['screenshots'],'张截图，归档通过')
if __name__=='__main__':main()
