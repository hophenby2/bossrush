#!/usr/bin/env python3
"""构建可在本机启动的 macOS 测试应用，共用固定 Android 引擎与 Sub 兼容层。"""
from pathlib import Path
import argparse,hashlib,importlib.util,json,os,plistlib,re,shutil,subprocess,sys
ROOT=Path(__file__).resolve().parent
GAME=ROOT.parent
BUILD=ROOT/'build'
ENGINE=ROOT/'.cache/LuaSTG-x'
APP=ROOT/'dist/Boss Rush HD.app'
sys.path.insert(0,str(GAME/'android'))
spec=importlib.util.spec_from_file_location('bossrush_android_build',GAME/'android/build.py')
shared=importlib.util.module_from_spec(spec);spec.loader.exec_module(shared)
def run(*args,**kw):
 print('+',' '.join(map(str,args)),flush=True);subprocess.run(list(map(str,args)),check=True,**kw)
def shared_patch_hash():
 paths=[GAME/'android/engine.lock.json',GAME/'android/patch_engine.py']+sorted((GAME/'android/native').glob('*'))
 return hashlib.sha256(b''.join(p.read_bytes() for p in paths)).hexdigest()

def resources():
 shared.GAME=GAME;shared.BUILD=BUILD;shared.ENGINE=ENGINE
 # Mac 使用 Cocos 原生 Metal 后端，保留 GLES 风格 GLSL，由原生后端翻译为 MSL。
 shared.prepare_shaders=lambda target:None
 assets=shared.prepare_assets()
 config=assets/'src/config.lua';text=config.read_text();config.write_text(text.replace("local title = 'LuaSTG-x'","local title = 'Boss Rush HD · Mac 测试版'"))
 target=assets/'game/macos';shutil.copytree(ROOT/'lua',target,dirs_exist_ok=True)
 shutil.copy2(ROOT/'lua/main.lua',assets/'src/main.lua')
 # 指纹必须包含 Mac 入口，跨平台精确续玩不会误用另一条渲染 / 输入实现。
 manifest=shared.resume_fingerprint(assets/'game')
 payload=manifest+''.join(p.relative_to(target).as_posix()+p.read_text() for p in sorted(target.rglob('*.lua')))
 payload+=shared_patch_hash()+(ROOT/'patch_engine.py').read_text()
 payload+=''.join(p.name+hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted((ROOT/'native').iterdir()) if p.is_file())
 payload+=''.join(p.relative_to(GAME).as_posix()+hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted((GAME/'native/ssg').rglob('*')) if p.is_file())
 payload+=''.join(p.relative_to(GAME).as_posix()+hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted((GAME/'native/bsm').rglob('*')) if p.is_file())
 payload+=(GAME/'tools/ssg-tests/build_native.py').read_text()
 if (GAME/'Resources/LenEn').is_dir():
  payload+=hashlib.sha256((GAME/'native/lenen/bridge.cpp').read_bytes()).hexdigest()
 (assets/'game/android/resume-version.txt').write_text(hashlib.sha256(payload.encode()).hexdigest())
 return assets

def bundle_libraries(executable):
    """将非系统动态库复制到应用内，移除构建机 / Homebrew 的绝对链接。"""
    frameworks=APP/'Contents/Frameworks';frameworks.mkdir(exist_ok=True)
    copied={};pending=[(executable,executable)]
    def dependencies(path):
        return [line.strip().split(' (',1)[0] for line in subprocess.check_output(['otool','-L',str(path)],text=True).splitlines()[1:]]
    while pending:
        original,target=pending.pop()
        for name in dependencies(original):
            if name.startswith(('/System/Library/','/usr/lib/')):continue
            if name.startswith('@rpath/'):
                candidates=list((BUILD/'native').rglob(Path(name).name))
                source=next((p for p in candidates if p.is_file()),None)
            elif name.startswith('@loader_path/'):
                source=(original.parent/name[len('@loader_path/'):]).resolve()
            else:source=Path(name)
            if source is None or not source.is_file():raise RuntimeError('无法定位动态库：'+name)
            source=source.resolve();dest=frameworks/source.name
            # 动态库自身的 install name 不是依赖。
            if source==original.resolve():continue
            if source not in copied:
                if dest.exists():raise RuntimeError('动态库重名：'+str(source))
                shutil.copy2(source,dest);dest.chmod(0o755);copied[source]=dest
                run('install_name_tool','-id','@rpath/'+dest.name,dest)
                pending.append((source,dest))
                if 'Cellar' in source.parts:
                    part=source.parts.index('Cellar');prefix=Path(*source.parts[:part+3])
                    notices=APP/'Contents/Resources/licenses/Homebrew'/prefix.parent.name
                    for entry in prefix.rglob('*'):
                        if entry.is_file() and (entry.name.upper().startswith(('LICENSE','COPYING','COPYRIGHT','NOTICE','AUTHORS')) or entry.parent.name=='.brew'):
                            target_notice=notices/entry.relative_to(prefix);target_notice.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(entry,target_notice)
            prefix='@executable_path/../Frameworks/' if target==executable else '@loader_path/'
            run('install_name_tool','-change',name,prefix+copied[source].name,target)
    for path in frameworks.iterdir():run('codesign','--force','--sign','-',path)

def main():
 global GAME
 parser=argparse.ArgumentParser(description=__doc__)
 parser.add_argument('--game-root',type=Path,help='从指定的已提交源码快照复制游戏内容')
 parser.add_argument('--update-assets',action='store_true',help='更新游戏资源；原生补丁有改动时同步重建引擎')
 parser.add_argument('--texture-atlases',action=argparse.BooleanOptionalAction,default=True,help='用PyTexturePacker合并已核对的原生精灵散图（默认启用）')
 parser.add_argument('--jobs',type=int,default=min(os.cpu_count() or 4,8))
 args=parser.parse_args()
 shared.TEXTURE_ATLASES=args.texture_atlases
 if args.game_root:
  GAME=args.game_root.resolve()
  if not (GAME/'core.lua').is_file():parser.error('--game-root 必须包含 core.lua')
 if sys.platform!='darwin':parser.error('此入口需要 macOS 与 Xcode 命令行工具')
 BUILD.mkdir(parents=True,exist_ok=True)
 fingerprint=shared_patch_hash()
 native_sources=[ROOT/'patch_engine.py',*sorted((ROOT/'native').glob('*'))]
 native_hash=hashlib.sha256(fingerprint.encode()+b''.join(p.read_bytes() for p in native_sources if p.is_file())).hexdigest()
 compiled_marker=BUILD/'native/compiled-patches.sha256'
 rebuild=(not args.update_assets or not compiled_marker.is_file() or compiled_marker.read_text()!=native_hash)
 if rebuild:
  shared.CACHE=ROOT/'.cache';shared.ENGINE=ENGINE
  marker=ROOT/'.cache/shared-patch.sha256'
  if not marker.exists() or marker.read_text()!=fingerprint:
   if ENGINE.exists():shutil.rmtree(ENGINE)
   archive=GAME/'android/.cache/engine.zip'
   shared.prepare_engine(archive if archive.exists() else None)
   marker.write_text(fingerprint)
  run(sys.executable,ROOT/'patch_engine.py',ENGINE)
  run('cmake','-S',ENGINE,'-B',BUILD/'native','-G','Ninja','-DCMAKE_BUILD_TYPE=Release',
      '-DCMAKE_OSX_ARCHITECTURES=arm64','-DCMAKE_OSX_DEPLOYMENT_TARGET=13.0','-DCMAKE_POLICY_VERSION_MINIMUM=3.5',
      '-DLSTGX_NO_LIVE2D=ON','-DLSTGX_NO_VIDEO=ON','-DLSTGX_NO_YUESCRIPT=ON','-DLSTGX_USE_GFX=OFF',
      '-DFT_DISABLE_PNG=ON','-DFT_DISABLE_BZIP2=ON','-DFT_DISABLE_BROTLI=ON','-DCMAKE_CXX_SCAN_FOR_MODULES=OFF','-DALSOFT_ENABLE_MODULES=OFF','-DALSOFT_RTKIT=OFF')
  run('cmake','--build',BUILD/'native','--target','LuaSTG-x','-j',args.jobs)
  compiled_marker.write_text(native_hash)
 binaries=list((BUILD/'native').rglob('BossRushHD'))
 binary=next((p for p in binaries if p.is_file()),None)
 if not binary:raise RuntimeError('未找到原生构建产物，请先执行完整构建')
 if APP.exists():shutil.rmtree(APP)
 dest=APP/'Contents';(dest/'MacOS').mkdir(parents=True)
 shutil.copy2(binary,dest/'MacOS/BossRushHD')
 # Apple的数字版本与完整界面版本分开保存，日期版本的v2等后缀留在说明字段。
 version=shared.game_version(GAME)
 info=plistlib.loads((ROOT/'Info.plist').read_bytes())
 info['CFBundleShortVersionString']=re.match(r'^\d+(?:\.\d+){0,2}',version).group()
 info['CFBundleGetInfoString']=version
 manifest=(GAME/'android/AndroidManifest.xml').read_text(encoding='utf-8-sig')
 info['CFBundleVersion']=re.search(r'android:versionCode="(\d+)"',manifest)[1]
 (dest/'Info.plist').write_bytes(plistlib.dumps(info))
 shutil.copytree(resources(),dest/'Resources')
 # FFI库也从固定源码正式构建并随应用签名，不依赖本机ssg目录。
 sys.path.insert(0,str(GAME/'tools/ssg-tests'))
 ssg_spec=importlib.util.spec_from_file_location('bossrush_ssg_build',GAME/'tools/ssg-tests/build_native.py')
 ssg=importlib.util.module_from_spec(ssg_spec);ssg_spec.loader.exec_module(ssg)
 ssg.build(dest/'Frameworks/libbossrush_ssg.dylib',ROOT/'.cache/ssg')
 lenen=GAME/'.cache/lenen/libbossrush_lenen.dylib'
 if (GAME/'Resources/LenEn').is_dir() and lenen.is_file():
  shutil.copy2(lenen,dest/'Frameworks'/lenen.name)
 notices=dest/'Resources/third_party';notices.mkdir(exist_ok=True)
 shutil.copy2(GAME/'native/bsm/ph3/LICENSE',notices/'ph3-LICENSE.txt')
 shutil.copy2(GAME/'native/bsm/sx/LICENSE',notices/'ph3sx-LICENSE.txt')
 shutil.copy2(GAME/'native/ssg/upstream/LICENSE',notices/'ssg-LICENSE.txt')
 bundle_libraries(dest/'MacOS/BossRushHD')
 run('codesign','--force','--deep','--sign','-',APP)
 print('Mac 应用：'+str(APP))
if __name__=='__main__':main()
