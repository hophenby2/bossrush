#!/usr/bin/env python3
"""复核已冻结的核心、练习、连续与战记记录，生成有版本范围的验收凭据。"""
import argparse,hashlib,json,subprocess,sys
from pathlib import Path

ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'tools/official-six'))
from native import fingerprints,render_errors
from summarize_th12_practice import bundled,images

def read(p):return json.loads(p.read_text())
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()

def main():
 p=argparse.ArgumentParser(description=__doc__)
 p.add_argument('--practice',type=Path,required=True)
 p.add_argument('--core',type=Path,required=True)
 p.add_argument('--differential',type=Path,required=True)
 p.add_argument('--sequence',type=Path,action='append',required=True)
 p.add_argument('--war',type=Path,action='append',required=True)
 p.add_argument('--mechanics',type=Path,action='append',required=True)
 p.add_argument('--out',type=Path,default=ROOT/'tools/ssg-tests/verification.json')
 a=p.parse_args();versions={}
 current_signature,current_hashes=fingerprints(ROOT/'macos/dist/Boss Rush HD.app')
 def frozen(folder,war=False):
  if war:
   f=read(folder/'fingerprints.json');app=folder/'Boss Rush HD.app';hashes=f['code'];core=f['ssg_core']
  else:
   f=read(folder/'frozen.json');app=folder/'SSG.app';hashes=f['source_hashes'];core=f['core_sha256']
   f=dict(code=hashes,binary=f.get('binary_sha256')or digest(app/'Contents/MacOS/BossRushHD'))
  signature=hashlib.sha256(json.dumps(hashes,sort_keys=True).encode()).hexdigest()
  bundled(app,f);assert digest(app/'Contents/Frameworks/libbossrush_ssg.dylib')==core
  assert not render_errors(folder/'stdout.log')
  key=signature+'/'+core[:16]
  versions[key]=dict(source_fingerprint=signature,binary_sha256=f['binary'],core_sha256=core,source_hashes=hashes,
   differences_from_final=[name for name in sorted(set(hashes)|set(current_hashes))if current_hashes.get(name)!=hashes.get(name)])
  return signature,key
 def report(folder,war=False):
  signature,key=frozen(folder,war);d=read(folder/('result.json'if war else'verification.json'));q=read(folder/'request.json');r=d['report']
  assert d['exit_code']==0 and not d.get('error')and not d.get('errors')
  assert r['passed']and r['finished']and not r.get('error')and not r.get('errors')
  assert q['run_id']==r['run_id']and q['source_fingerprint']==r['source_fingerprint']==signature
  assert r['window']==dict(visible=False,focused=False,activation_policy=2)
  return dict(version=key,request=q,report=r,wall_seconds=d['wall_seconds'],screenshots=images(folder))
 ids=[int(x)for x in subprocess.check_output(['luajit','-e',"for _,r in ipairs(dofile('mod/GAME/original/ssg/catalogue.lua'))do print(r.id)end"],cwd=ROOT,text=True).splitlines()]
 assert len(ids)==len(set(ids))==224
 core=read(a.core);assert core['cases']==224 and core['flows']==1344
 assert {(r['id'],r['weapon'],r['mode'])for r in core['records']}=={(i,w,m)for i in ids for w in range(3)for m in('defeat','timeout')}
 differential=read(a.differential);assert differential['passed']and differential['frames']>1800000 and differential['pool_samples']>30000 and differential['draw_samples']>10000
 practice=report(a.practice);r=practice['report'];machines=('original:wide','original:homing','original:laser','project:reimu_player')
 expected={str(i)+'/'+m for i in ids for m in machines}
 assert set(r['expected'])=={x['key']for x in r['records']}==expected and len(r['records'])==896
 assert all(x['passed']and x['remaining']==0 and x['ticks']>0 and x['source_renders']>0 and x['project']==x['machine'].startswith('project:')for x in r['records'])
 sequences=[report(d)for d in a.sequence]
 for item in sequences:
  q,r=item['request'],item['report'];assert len(r['chapters'])==(1 if q.get('chapter')or q['key']=='ssg_extra'else 6)
  assert all(c['ticks']>0 and c['renders']>0 for c in r['chapters'])and r['remaining']==0
 routes={(x['request']['key'],x['request']['machine'])for x in sequences if not x['request'].get('chapter')}
 assert {(k,m)for k in('ssg_lunatic','ssg_extra')for m in('wide','homing','laser','project:reimu_player')}<=routes
 assert {('ssg_'+k,'wide')for k in('easy','normal','hard')}<=routes
 wars=[report(d,True)for d in a.war];suite=False
 for item in wars:
  q,r=item['request'],item['report'];rows=r['records']
  assert q['game']==100 and len(rows)==r['completed']==len(r['route'])==38
  assert [x['index']for x in rows]==list(range(1,39))and[x['key']for x in rows]==[x['key']for x in r['route']]
  assert all(x['passed']and x['affixes_active']and x['damage_probe']and x['ticks']>0 and x['draws']>0 for x in rows)
  if q.get('suite')=='all-affixes':
   suite=True;assert len({t for x in rows for t in x['tags']})==33
   assert all(r['native_stats'][key]>0 for key in('moves','scaled','chaos','giants','tints'))
 assert suite
 mechanics=[report(d)for d in a.mechanics]
 assert {x['request']['machine']for x in mechanics}=={'wide','project:reimu_player'}
 for item in mechanics:
  r=item['report'];assert r['bomb']['after']==r['bomb']['before']-1 and r['remaining']==0 and r['ticks']>0 and r['renders']>0
  assert r['hit']['dead']>r['initial']['dead']if r['initial']['project']else r['hit']['lives']<r['initial']['lives']
 manifest=read(ROOT/'native/ssg/source_manifest.json')
 assert all(digest(ROOT/'native/ssg/upstream'/r['path'])==r['sha256']for r in manifest['files'])
 out=dict(scope='macOS arm64 / Metal真实无头；固定输入、诊断无敌；不代表其他平台、无敌关闭的难度或全部词条组合。',
  current_source_fingerprint=current_signature,current_core_sha256=digest(ROOT/'macos/dist/Boss Rush HD.app/Contents/Frameworks/libbossrush_ssg.dylib'),versions=versions,core=core,differential=differential,practice=practice,sequences=sequences,wars=wars,mechanics=mechanics,
  version_scope='每批使用冻结的应用完成，版本差异逐文件列出。完整练习使用菜单类重复注册修复后的版本；连续及战记保留各自已运行版本，不把菜单重载修复描述为攻击逻辑变化。',
  source_manifest_sha256=digest(ROOT/'native/ssg/source_manifest.json'),assets_manifest_sha256=digest(ROOT/'tools/ssg-tests/assets_manifest.json'),music_manifest_sha256=digest(ROOT/'tools/ssg-tests/music_manifest.json'))
 a.out.write_text(json.dumps(out,ensure_ascii=False,indent=2)+'\n');print('已复核：1344核心、896真实练习、',len(sequences),'条顺序/关卡路线、',len(wars)*38,'战战记')

if __name__=='__main__':main()
