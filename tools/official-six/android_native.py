#!/usr/bin/env python3
"""在本机安卓模拟器运行六作正式入口，逐批保留APK、来源指纹、日志和截图。"""
import argparse,hashlib,io,json,os,re,subprocess,time,uuid,zipfile
from pathlib import Path
from native import WORKS,ROOT
from runtime_th12_batch import clone

PACKAGE='org.bossrush.hd';PRIVATE='files/bossrush-six-validation'
RESULTS={'practice':'official-six-result.json','war':'official-six-war.json','sequence':'official-six-sequence.json'}
GPU_ERRORS=('ERROR: 0:','Shader compilation failed','Failed to compile shader','GL_INVALID_OPERATION','GL_INVALID_ENUM','Fatal signal','FATAL EXCEPTION')
LMK_MARKER="lowmemorykiller: Kill 'org.bossrush.hd'"

def game_pid(adb,expected):
 # 模拟器忙时单次pidof可能没有输出。只重查空结果，进程号改变仍立即失败。
 for attempt in range(3):
  result=adb('shell','pidof',PACKAGE,check=False)
  raw=result.stdout.strip()
  if raw.isdigit() and not result.returncode:
   pid=raw.decode('ascii')
   if expected is not None and pid!=expected:return None,'验收中游戏进程被替换'
   return pid,None
  if raw and not result.returncode:return None,'无法确定唯一游戏进程：'+raw.decode(errors='replace')
  if attempt<2:time.sleep(.5)
 if result.returncode not in (0,1) or result.stderr.strip():
  return None,'ADB查询游戏进程失败：'+result.stderr.decode(errors='replace').strip()
 return None,None

def resume_captures(adb,get):
 # 已确认的截图必须保留。只有仍在等待确认的画面会逐帧增加 held_frames。
 names=adb('shell','run-as',PACKAGE,'ls','-1',PRIVATE+'/snapshot').stdout.decode().splitlines()
 saved={'snapshot/'+name for name in names if name.endswith('.png')}
 path=PRIVATE+'/User/official-six-capture-views.json'
 def read_views():
  for _ in range(5):
   try:return json.loads(get(path) or b'{}')
   except json.JSONDecodeError:time.sleep(.1)
  raise ValueError('接续时无法读取截图记录')
 views=read_views()
 assert saved<=set(views) and len(set(views)-saved)<=1,'接续时历史截图缺失'
 if not views:return saved
 # 宿主可能在写入 PNG 后、发送确认前中断。只重拍仍在绘制的那一帧。
 for _ in range(10):
  time.sleep(.2)
  current=read_views()
  pending={name for name,view in current.items()
           if view['held_frames']>views.get(name,{}).get('held_frames',-1)}
  if pending:
   assert len(pending)==1 and set(current)-saved<=pending,'接续时历史截图与待确认画面不匹配'
   return saved-pending
 assert set(views)==saved,'缺少旧截图且无法确认游戏正在等待该画面'
 return saved

def image_error(raw,view=None):
 from PIL import Image
 with Image.open(io.BytesIO(raw))as picture:
  picture=picture.convert('RGB')
  if max(high for low,high in picture.getextrema())<8:return '实际战斗截图全黑'
  if view:
   if view.get('input_rendered')is False and not view.get('input_loading'):return '触屏层未在截图帧执行绘制'
   if view.get('end_scene_canonical')is False:return '屏幕层绘制入口不一致'
   left,right,bottom,top=view['world'];sx=picture.width/view['width'];sy=picture.height/view['height']
   bounds=(round(left*sx),round((view['height']-top)*sy),round(right*sx),round((view['height']-bottom)*sy))
   if max(high for low,high in picture.crop(bounds).getextrema())<8:return '实际战场截图全黑'
   if view.get('input_rendered')and not view.get('input_menu'):
    for x,y in view.get('buttons',[] if view.get('portrait')else ((52,210),(52,50),(920,518))):
     px,py=round(x*sx),round((view['height']-y)*sy)
     patch=picture.crop((px-3,py-3,px+4,py+4))
     if max(high for low,high in patch.getextrema())<8:return '触屏按钮区域全黑'

def digest(path):
 with path.open('rb')as f:return hashlib.file_digest(f,'sha256').hexdigest()

def production_zip(apk):
 # 诊断更新可接续实跑；除签名、诊断及验证过的派生续玩标识外，APK条目逐字节相同。
 from importlib import util
 spec=util.spec_from_file_location('six_upgrade_policy',ROOT/'android/asset_policy.py');policy=util.module_from_spec(spec);spec.loader.exec_module(policy)
 records={}
 with zipfile.ZipFile(apk)as z:
  parts=[]
  for name in sorted(z.namelist()):
   if not name.startswith('assets/game/')or not name.endswith('.lua'):continue
   relative=name[len('assets/game/'):]
   if relative not in {'core.lua','launch.lua'}and not relative.startswith(('THlib/','mod/','Resources/System/','android/')):continue
   data=z.read(name).decode('utf-8-sig').replace('\r\n','\n').encode()
   parts.append(f'{relative}:{len(data)}:{hashlib.sha256(data).hexdigest()}')
  expected=hashlib.sha256('\n'.join(parts).encode()).hexdigest()
  assert z.read('assets/game/android/resume-version.txt').decode()==expected,'派生续玩标识与实际源码不符'
  for name in z.namelist():
   if name=='META-INF/MANIFEST.MF'or re.fullmatch(r'META-INF/[^/]+\.(?:SF|RSA|DSA|EC)',name):continue
   if name=='assets/game/android/resume-version.txt':continue
   if name.startswith('assets/game/android/')and Path(name).name in policy.DIAGNOSTIC_SCRIPTS:continue
   records[name]=hashlib.sha256(z.read(name)).hexdigest()
 return records

def fingerprint(apk,ssg=False):
 from importlib import util
 spec=util.spec_from_file_location('six_asset_policy',ROOT/'android/asset_policy.py');policy=util.module_from_spec(spec);spec.loader.exec_module(policy)
 records={}
 with zipfile.ZipFile(apk)as z:
  names=set(z.namelist())
  for folder in('THlib','mod','android/lua','core.lua','launch.lua'):
   paths=[ROOT/folder]if(ROOT/folder).is_file()else sorted((ROOT/folder).rglob('*.lua'))
   for p in paths:
    if folder!='android/lua'and not policy.include_asset(p.relative_to(ROOT)):continue
    relative=p.relative_to(ROOT).as_posix();packed=relative.replace('android/lua/','android/',1)
    name='assets/game/'+packed
    if name not in names:
     assert folder=='android/lua'and p.name in policy.DIAGNOSTIC_SCRIPTS,('包内缺脚本',relative);continue
    source=p.read_text(encoding='utf-8-sig').replace('\r\n','\n').encode()
    assert z.read(name)==source,('APK不是当前源码',relative)
    records[relative]=hashlib.sha256(source).hexdigest()
  for name in z.namelist():
   if name.startswith('lib/')and name.endswith('.so'):records[name]=hashlib.sha256(z.read(name)).hexdigest()
  from PIL import Image
  mapping=z.read('assets/game/asset_variants.lua').decode()
  pairs=re.findall(r'\[("(?:[^"\\]|\\.)*")\]\s*=\s*("(?:[^"\\]|\\.)*")',mapping)
  aliases={json.loads(k):json.loads(v)for k,v in pairs}
  if ssg:
   assert any(n.endswith('/libbossrush_ssg.so')for n in records),'APK 缺少秋霜玉原生库'
   for n in ('ssg_test.lua','ssg_sequence_test.lua'):
    assert 'assets/game/android/'+n in names,n
   for i in range(48):
    path=f'Resources/SSG/data/{i:02d}.bin'
    data=z.read('assets/game/'+path)
    assert data==(ROOT/path).read_bytes(),('秋霜玉原始关卡资源不一致',path)
    records[path]=hashlib.sha256(data).hexdigest()
   for i in range(32):
    path=f'Resources/SSG/graph/{i:02d}.png'
    with Image.open(ROOT/path)as source, Image.open(io.BytesIO(z.read('assets/game/'+aliases.get(path,path))))as image:
     pixels=image.convert('RGBA').tobytes()
     assert image.size==source.size and pixels==source.convert('RGBA').tobytes(),('秋霜玉核心贴图不一致',path)
     records[path]=hashlib.sha256(pixels).hexdigest()
  for game in(11,12,16):
   manifest=json.loads((ROOT/f'tools/official-six/th{game}-textures-manifest.json').read_text())
   for archive,info in manifest['archives'].items():
    for row in info['textures']:
     relative=f'Resources/Original/{game}/{archive}_{row["index"]}.png';packed='assets/game/'+aliases.get(relative,relative)
     with Image.open(io.BytesIO(z.read(packed)))as image:
      assert list(image.size)==row['size']and hashlib.sha256(image.convert('RGBA').tobytes()).hexdigest()==row['rgba_sha256'],('六作核心贴图像素不同',relative)
     records[relative]=row['rgba_sha256']
  assert all('assets/game/android/'+n in z.namelist()for n in('official_six.lua','official_six_test.lua','official_six_sequence_test.lua','official_pc98_sequence_test.lua','official_six_war_test.lua'))
 signature=hashlib.sha256(json.dumps(records,sort_keys=True).encode()).hexdigest()
 return signature,records

def main():
 p=argparse.ArgumentParser(description=__doc__)
 p.add_argument('--serial',default='emulator-5554');p.add_argument('--adb',default=str(Path.home()/'Library/Android/sdk/platform-tools/adb'))
 p.add_argument('--attach-pid',help='宿主中断后接回仍在原进程中运行的批次，沿用原请求、截图和日志')
 p.add_argument('--apk',type=Path,required=True);p.add_argument('--out',type=Path,required=True)
 p.add_argument('--kind',choices=RESULTS,required=True);p.add_argument('--game',type=int,choices=(0,2,4,5,11,12,16,100))
 p.add_argument('--machine');p.add_argument('--key');p.add_argument('--chapter');p.add_argument('--case-id',type=int)
 p.add_argument('--modes',default='timeout,defeat');p.add_argument('--suite',action='store_true');p.add_argument('--capture',action='store_true')
 p.add_argument('--profile',action='store_true',help='仅定位耗时，函数采样与普通运行结果分开保存')
 p.add_argument('--render-probe',action='store_true',help='只读记录上一显示帧的实际GLES状态')
 p.add_argument('--probe-touch',action='store_true',help='实际ADB拖动并记录原作坐标；独立于全量矩阵')
 p.add_argument('--probe-no-depth',action='store_true',help='仅定位：关闭深度，不能作为验收')
 p.add_argument('--probe-no-clip',action='store_true',help='仅定位：关闭提交前裁剪，不能作为验收')
 p.add_argument('--probe-no-uniform-cache',action='store_true',help='仅定位：关闭只读UBO共享，不能作为验收')
 p.add_argument('--probe-no-ia-cache',action='store_true',help='仅定位：关闭IA绑定复用，不能作为验收')
 p.add_argument('--probe-no-mesh',action='store_true',help='仅定位：暂不绘制TH11网格捕获，不能作为验收')
 p.add_argument('--probe-no-background',action='store_true',help='仅定位：暂不绘制TH11舞台，不能作为验收')
 p.add_argument('--steps',type=int,choices=range(1,17),help='每次绘制的逻辑步数：练习/顺序默认16，战记基准固定8');p.add_argument('--timeout',type=int,default=7200);p.add_argument('--install',action='store_true')
 p.add_argument('--portrait',action='store_true');p.add_argument('--realtime',action='store_true')
 a=p.parse_args()
 if a.steps is None:a.steps=8 if a.kind=='war'else 16
 assert a.kind!='war'or a.steps==8,'同源战记基准固定每次绘制8步'
 assert not a.realtime or a.kind=='practice','正常帧率选项仅适用于练习入口'
 out=a.out.resolve()
 source_apk=a.apk.resolve();a.apk=out/'application.apk'
 if a.attach_pid:
  assert a.attach_pid.isdigit() and not a.install and not a.probe_touch
  assert not (out/'result.json').exists() and not (out/'snapshot').exists(),'不能覆盖已收尾的批次'
 else:
  out.mkdir(parents=True,exist_ok=False);clone(source_apk,a.apk)
 ssg=a.key.startswith('ssg_')if a.kind=='sequence'and a.key else a.game==100
 signature,hashes=fingerprint(a.apk,ssg);base=[a.adb,'-s',a.serial]
 def adb(*words,data=None,check=True):
  r=subprocess.run(base+list(words),input=data,capture_output=True)
  if check and r.returncode:raise RuntimeError((r.stdout+r.stderr).decode(errors='replace'))
  return r
 def put(path,data):adb('shell','run-as',PACKAGE,'tee',path,data=data)
 def get(path):
  # shell-v2返回远端退出码；exec-out会把缺文件报错当成成功的二进制内容。
  r=adb('shell','-T','run-as',PACKAGE,'cat',path,check=False);return r.stdout if r.returncode==0 else b''
 if not a.attach_pid:
  if a.install:adb('install','-r','-d',str(a.apk.resolve()))
  adb('shell','am','force-stop',PACKAGE)
  adb('shell','run-as',PACKAGE,'rm','-rf',PRIVATE+'/snapshot')
  adb('shell','run-as',PACKAGE,'mkdir','-p',PRIVATE+'/User',PRIVATE+'/snapshot')
  put('files/lstg_log.txt',b'')
  put('files/official-six-validation',b'1')
  put(PRIVATE+'/User/android-diagnostics',b'official-six')
 assert not a.realtime or a.steps==1,'正常帧率检查须使用--steps 1'
 request=dict(kind=a.kind,run_id=uuid.uuid4().hex,source_fingerprint=signature,seed=20261211,steps_per_draw=a.steps,capture=a.capture,fast=not a.realtime,portrait=a.portrait,diagnostic=True)
 if a.kind=='practice'and ssg:
  machine=a.machine or 'wide'
  if machine in ('wide','homing','laser'):machine='original:'+machine
  request.update(game=100,machines=[machine])
  if a.case_id:request['cases']=[a.case_id]
 elif a.kind=='practice':
  assert a.game not in(None,0);request.update(works=[w for w in WORKS if w['game']==a.game],modes=a.modes.split(','),strict_manifest=True,max_case_frames=120000)
  if a.case_id:request['case_id']=a.case_id
 elif a.kind=='sequence':
  assert a.key and a.machine;request.update(key=a.key,machine=a.machine,max_frames=600000)
  if a.chapter:request['chapter']=a.chapter
 else:
  assert a.game is not None;request['game']=a.game
  if a.suite:request['suite']='all-affixes'
 if a.machine:request['machine']=a.machine
 if a.profile:request['profile']=True
 if a.render_probe:request['render_probe']=True
 if a.probe_touch:
  assert a.kind=='practice'and a.realtime and a.steps==1
  request['probe_touch']=True
 if a.probe_no_depth:request['probe_no_depth']=True
 if a.probe_no_clip:request['probe_no_clip']=True
 if a.probe_no_uniform_cache:request['probe_no_uniform_cache']=True
 if a.probe_no_ia_cache:request['probe_no_ia_cache']=True
 if a.probe_no_mesh:request['probe_no_mesh']=True
 if a.probe_no_background:request['probe_no_background']=True
 metadata=dict(apk=str(a.apk.resolve()),source_apk=str(source_apk),apk_sha256=digest(a.apk),source_fingerprint=signature,hashes=hashes,
  serial=a.serial,avd=adb('emu','avd','name',check=False).stdout.decode(errors='replace').splitlines()[0],
  device={key:adb('shell','getprop',key).stdout.decode().strip()for key in('ro.product.model','ro.product.cpu.abi','ro.build.version.sdk','ro.build.fingerprint')})
 metadata['guest_memory']=adb('shell','cat','/proc/meminfo').stdout.decode().splitlines()[0]
 result=RESULTS[a.kind]
 if ssg and a.kind!='war':result='ssg-result.json'if a.kind=='practice'else'ssg-sequence.json'
 if a.kind=='sequence'and a.key.startswith(('th02_','th04_','th05_')):result='official-pc98-sequence.json'
 last=None;report={};error=None;process_id=a.attach_pid;checked_images=set();memory=[];memory_at=0;touch_gestures=None
 if a.attach_pid:
  frozen=json.loads((out/'frozen.json').read_text())
  assert metadata==frozen and digest(source_apk)==frozen['apk_sha256'],'接续设备、程序或源码与原批次不同'
  saved=json.loads((out/'request.json').read_text());request['run_id']=saved['run_id']
  assert request==saved==json.loads(get(PRIVATE+'/User/official-six-request.json')),'接续请求不同'
  assert game_pid(adb,process_id)==(process_id,None),'原游戏进程已退出或被替换'
  report=json.loads(get(PRIVATE+'/User/'+result))
  assert report['run_id']==request['run_id'] and report['source_fingerprint']==signature and not report.get('finished')
  memory=json.loads((out/'memory.json').read_text())
  start=time.monotonic()-(time.time()-(out/'frozen.json').stat().st_mtime)
  if a.capture:checked_images=resume_captures(adb,get)
  print('接续原游戏进程',process_id,request['run_id'],len(checked_images),flush=True)
 else:
  put(PRIVATE+'/User/official-six-request.json',json.dumps(request,ensure_ascii=False).encode())
  (out/'request.json').write_text(json.dumps(request,ensure_ascii=False,indent=2)+'\n')
  (out/'frozen.json').write_text(json.dumps(metadata,ensure_ascii=False,indent=2)+'\n')
  adb('shell','run-as',PACKAGE,'rm','-f',PRIVATE+'/User/'+result)
  if a.probe_touch:adb('shell','run-as',PACKAGE,'rm','-f',PRIVATE+'/User/official-six-touch.json')
  adb('shell','run-as',PACKAGE,'rm','-f',PRIVATE+'/User/official-six-gl.json',PRIVATE+'/User/official-six-profile.json',PRIVATE+'/User/official-six-profile-partial.json',PRIVATE+'/User/official-six-capture-views.json',PRIVATE+'/User/official-six-capture-ack.json')
  adb('logcat','-c');start=time.monotonic()
 try:
  if not a.attach_pid:adb('shell','am','start','-n',PACKAGE+'/.BossRushActivity')
  while time.monotonic()-start<a.timeout:
   if a.probe_touch and touch_gestures is None:
    try:touch=json.loads(get(PRIVATE+'/User/official-six-touch.json')or b'{}')
    except json.JSONDecodeError:touch={}
    if touch.get('ready') and a.capture:
     # 截图确认期间逻辑暂停；先完成下方确认，避免把冻结帧上的手势误报为不能移动。
     try:pending_views=json.loads(get(PRIVATE+'/User/official-six-capture-views.json')or b'{}')
     except json.JSONDecodeError:pending_views={}
     if not checked_images or any(name not in checked_images for name in pending_views):touch['ready']=False
    if touch.get('ready'):
     from PIL import Image
     raw_screen=adb('exec-out','screencap','-p').stdout
     with Image.open(io.BytesIO(raw_screen))as picture:width,height=picture.size
     left,right,bottom,top=touch['world'];sx,sy=width/touch['width'],height/touch['height']
     x1,x2=round((left+(right-left)*.3)*sx),round((left+(right-left)*.7)*sx)
     y=round((touch['height']-(bottom+top)/2)*sy)
     touch_gestures=[]
     for ax,bx in((x1,x2),(x2,x1)):
      before=json.loads(get(PRIVATE+'/User/official-six-touch.json'))
      adb('shell','input','touchscreen','swipe',str(ax),str(y),str(bx),str(y),'900')
      time.sleep(.3)
      after=json.loads(get(PRIVATE+'/User/official-six-touch.json'))
      active=[row for row in after['samples'] if row['frame']>before['samples'][-1]['frame'] and row.get('target_x')is not None]
      touch_gestures.append(dict(start=[ax,y],end=[bx,y],duration_ms=900,before=before['samples'][-1],after=after['samples'][-1],active_samples=active))
     (out/'touch-gestures.json').write_text(json.dumps(touch_gestures,ensure_ascii=False,indent=2)+'\n')
   raw=get(PRIVATE+'/User/'+result)
   if raw:
    try:
     report=json.loads(raw)
     if report.get('run_id')!=request['run_id']:raise AssertionError('结果来自其他批次')
     progress=(len(report.get('records',report.get('chapters',[]))),report.get('current'))
     if progress!=last:print(a.kind,a.game or a.key,a.machine,progress,flush=True);last=progress
     if report.get('finished'):
      # 给Director清理后的Java GL回调留下观察窗口，不能立刻force-stop掩盖退出崩溃。
      time.sleep(2);break
    except json.JSONDecodeError:pass
   log=adb('exec-out','run-as',PACKAGE,'tail','-c','65536','files/lstg_log.txt',check=False).stdout.decode(errors='replace')
   if any(x in log for x in('BOSSRUSH_ERROR:','BOSSRUSH_BOOT_ERROR:')):
    error='安卓引擎报错';break
   if a.capture:
    try:views=json.loads(get(PRIVATE+'/User/official-six-capture-views.json')or b'{}')
    except json.JSONDecodeError:views={}
    for name,view in views.items():
     if name in checked_images:continue
     if view.get('capture_method')=='adb-screencap':
      if view.get('held_frames',0)<3:continue
      raw_image=adb('exec-out','screencap','-p').stdout
      put(PRIVATE+'/'+name,raw_image)
     else:raw_image=get(PRIVATE+'/'+name)
     if not raw_image:continue
     try:problem=image_error(raw_image,view)
     except Exception:continue # PNG由引擎异步写入，完整性在批次结束后再严格核对。
     checked_images.add(name)
     if problem:error=problem+'：'+name;break
     if view.get('capture_method')=='adb-screencap':
      # GL线程会同时读取确认文件；先写临时文件，再在同目录原子替换。
      ack=PRIVATE+'/User/official-six-capture-ack.json'
      put(ack+'.tmp',json.dumps({'path':name}).encode())
      adb('shell','run-as',PACKAGE,'mv',ack+'.tmp',ack)
    if error:break
   pid,error=game_pid(adb,process_id)
   if error:break
   if pid:process_id=pid
   now=time.monotonic()
   if pid and now-memory_at>=60:
    text=adb('shell','dumpsys','meminfo',PACKAGE,check=False).stdout.decode(errors='replace')
    memory.append(dict(seconds=round(now-start,2),completed=len(report.get('records',report.get('chapters',[]))),
     totals=[line.strip()for line in text.splitlines()if any(key in line for key in('TOTAL PSS:','TOTAL RSS:','TOTAL SWAP PSS:'))]))
    (out/'memory.json').write_text(json.dumps(memory,ensure_ascii=False,indent=2)+'\n');memory_at=now
   if not pid and (process_id is not None or time.monotonic()-start>25):
    error='安卓进程提前退出';break
   time.sleep(1)
  else:error='安卓验收超过时间上限'
 finally:
  (out/'runtime.log').write_bytes(get('files/lstg_log.txt'))
  (out/'logcat.log').write_bytes(adb('logcat','-d',check=False).stdout)
  if process_id:(out/'app-logcat.log').write_bytes(adb('logcat','-d','--pid='+process_id,check=False).stdout)
  (out/'screen.png').write_bytes(adb('exec-out','screencap','-p',check=False).stdout)
  (out/'window.txt').write_bytes(adb('shell','dumpsys','window',check=False).stdout)
  if a.profile:(out/'profile.json').write_bytes(get(PRIVATE+'/User/official-six-profile.json'))
  if a.render_probe:(out/'gl.json').write_bytes(get(PRIVATE+'/User/official-six-gl.json'))
  if a.probe_touch:(out/'touch.json').write_bytes(get(PRIVATE+'/User/official-six-touch.json'))
  if a.capture:(out/'capture-views.json').write_bytes(get(PRIVATE+'/User/official-six-capture-views.json'))
  screenshot_dir=out/'snapshot';screenshot_dir.mkdir()
  names=adb('shell','run-as',PACKAGE,'ls','-1',PRIVATE+'/snapshot',check=False).stdout.decode().splitlines()
  for name in names:
   if name.endswith('.png'):(screenshot_dir/name).write_bytes(get(PRIVATE+'/snapshot/'+name))
  adb('shell','am','force-stop',PACKAGE,check=False)
 for log in('runtime.log','app-logcat.log'):
  path=out/log
  if path.exists()and any(x in path.read_text(errors='replace')for x in GPU_ERRORS):error=error or '原生渲染或进程日志报错：'+log
 if LMK_MARKER in(out/'logcat.log').read_text(errors='replace'):error=error or '系统低内存回收了游戏进程'
 if a.capture:
  views=json.loads((out/'capture-views.json').read_bytes()or b'{}')
  if report.get('passed')and report.get('finished')and not list((out/'snapshot').glob('*.png')):error=error or '未取得实际战斗截图'
  for path in (out/'snapshot').glob('*.png'):
   try:
    problem=image_error(path.read_bytes(),views.get('snapshot/'+path.name))
    if problem:error=error or problem+'：'+path.name
   except Exception as exc:error=error or '实际截图损坏：'+path.name+' '+str(exc)
 receipt=dict(request=request,report=report,error=error,wall_seconds=time.monotonic()-start,apk_sha256=metadata['apk_sha256'],process_id=process_id)
 (out/'result.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
 assert not error,error
 assert report.get('passed')and report.get('finished')and not report.get('error')and not report.get('errors'),report.get('error')or report.get('errors')
 assert report['source_fingerprint']==signature and report['window']['platform']=='Android'
 assert report['window']['portrait']==a.portrait,'实际横竖屏状态与请求不同'
 if a.probe_touch:
  assert touch_gestures and len(touch_gestures)==2,'没有实际发送触屏拖动'
  rows=json.loads((out/'touch.json').read_bytes())['samples']
  active=[row for gesture in touch_gestures for row in gesture.get('active_samples',[])]
  assert any(row.get('target_x')is not None for row in rows+active),'游戏没有收到触屏目标'
  assert touch_gestures[0]['after']['x']-touch_gestures[0]['before']['x']>20,'右拖没有移动原作自机'
  assert touch_gestures[1]['after']['x']-touch_gestures[1]['before']['x']< -20,'左拖没有移动原作自机'
 if a.kind=='practice':
  expected=set(report['expected'])if ssg else {x['key']for x in report['expected']};rows=report['records']
  if ssg:
   assert len(expected)==(1 if a.case_id else 224)and all(r['ticks']>0 and r['source_renders']>0 for r in rows)
  assert expected=={x['key']for x in rows}and len(rows)==len(expected)
  assert all(r['passed']and r['remaining']==0 and r['renders']>0 and r['initialized']==r['ended']for r in rows)
 elif a.kind=='war':
  assert len(report['records'])==report['completed']==38
  assert all(r['passed']and r['damage_probe']and r['ticks']>0 and r['draws']>0 for r in report['records'])
  if a.suite:assert len({t for r in report['records']for t in r['tags']})==33
 elif ssg:
  assert len(report['chapters'])==(1 if a.chapter or a.key=='ssg_extra'else 6)
  assert all(c['ticks']>0 and c['renders']>0 for c in report['chapters'])
  if a.capture:
   for c in report['chapters']:assert (out/'snapshot'/('ssg-sequence-'+c['name']+'.png')).is_file()
 else:assert report['chapters']and all(c['ticks']>0 and c['draws']>0 for c in report['chapters'])
 print('安卓实际运行通过',a.kind,a.game or a.key,a.machine,flush=True)

if __name__=='__main__':main()
