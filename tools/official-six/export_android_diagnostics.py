#!/usr/bin/env python3
"""复用六作运行验收；适配安卓路径、平台状态和战斗截图时点。"""
import argparse,hashlib,json,re
from pathlib import Path

ROOT=Path(__file__).resolve().parents[2]
NAMES=('official_six_test.lua','official_six_sequence_test.lua','official_pc98_sequence_test.lua','official_six_war_test.lua','ssg_test.lua','ssg_sequence_test.lua','bsm_test.lua','bsm_sequence_test.lua')

def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--check',action='store_true');a=p.parse_args();records={}
 for name in NAMES:
  source=ROOT/'macos/lua'/name;text=source.read_text()
  text=text.replace("assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG'))","'User/official-six-request.json'")
  if name in ('ssg_test.lua','bsm_test.lua'):
   text,n=re.subn(r"report.window=assert\(lstg.MacWindowState\)\(\);assert\([^\n]+","report.window=AndroidSixValidation.state()",text)
   assert n==1
   text=text.replace('report.window=lstg.MacWindowState()','report.window=AndroidSixValidation.state()')
   text=text.replace('cc.Director:getInstance():setAnimationInterval(1/1000)','if request.fast then cc.Director:getInstance():setAnimationInterval(1/1000)end')
   text=text.replace('if not current then return end','if not current or request.probe_touch then return end',1)
  elif name in ('ssg_sequence_test.lua','bsm_sequence_test.lua'):
   text,n=re.subn(r"r.window=assert\(lstg.MacWindowState\)\(\);assert\([^\n]+","r.window=AndroidSixValidation.state()",text)
   assert n==1
  elif name=='official_six_war_test.lua':
   before="report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2);save()"
   assert text.count(before)==1;text=text.replace(before,'report.window=AndroidSixValidation.state();save()')
  else:
   text,n=re.subn(r'local function window\(\).*?\bend\b','local function window()return AndroidSixValidation.state()end',text,count=1,flags=re.S);assert n==1
  if name=='official_six_test.lua':
   before="local pc98_capture=pc98_ready and(current.game~=2 or pc98.renders>=3)"
   assert text.count(before)==1
   text=text.replace(before,"local pc98_capture=pc98_ready and pc98.ticks>=180")
   before='if request.capture and not current.captured and('
   assert text.count(before)==1
   text=text.replace(before,'if request.capture and not current.captured and not allEnded()and not(ui.ResourceLoading and ui.ResourceLoading.state)and mask_fader.time<=0 and(')
  assert 'MacWindowState'not in text and 'BOSSRUSH_MAC'not in text
  text='-- 由tools/official-six/export_android_diagnostics.py生成，来源macos/lua/'+name+'；实际安卓运行，不伪造Mac窗口状态。\n'+text.replace('Metal','原生GPU')
  target=ROOT/'android/lua'/name
  if a.check:assert target.read_text()==text,('安卓验收脚本未更新',name)
  else:target.write_text(text)
  records[name]=dict(source_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),android_sha256=hashlib.sha256(text.encode()).hexdigest())
 manifest=ROOT/'tools/official-six/android-diagnostics-manifest.json';payload=json.dumps(records,ensure_ascii=False,indent=2)+'\n'
 if a.check:assert manifest.read_text()==payload
 else:manifest.write_text(payload)
 print('六作安卓验收脚本已'+('核对'if a.check else'生成'))

if __name__=='__main__':main()
