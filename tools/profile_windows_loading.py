#!/usr/bin/env python3
"""在仅有加密DAT的独立目录采样Windows启动，可显式叠加待测源码。"""
from pathlib import Path
import argparse,hashlib,json,shutil,subprocess,zipfile
from windows_dat import create_dat

ROOT=Path(__file__).resolve().parents[1]


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('package',type=Path);parser.add_argument('--work-dir',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True);parser.add_argument('--source-files',nargs='*',default=[])
    parser.add_argument('--engine',type=Path,help='显式使用待测原生引擎，资源仍取自指定发行包')
    parser.add_argument('--cpu-timing',action='store_true',help='额外记录纹理加载的当前线程CPU时间')
    parser.add_argument('--trace-textures',action='store_true',help='记录实际纹理请求，供其他引擎重放相同输入')
    args=parser.parse_args();work=args.work_dir.resolve();work.mkdir(parents=True,exist_ok=True)
    assert not ROOT.is_relative_to(work) and work not in {ROOT/'User',ROOT/'replay'},'采样目录不能覆盖源码或玩家数据'
    with zipfile.ZipFile(args.package) as archive:
        for info in archive.infolist():
            target=work/Path(info.filename).name
            if target.exists():target.unlink()
            target.write_bytes(archive.read(info))
    if args.engine:shutil.copy2(args.engine,work/'LuaSTGSub.exe')
    for name in ['User','replay','snapshot']:
        target=(work/name).resolve();assert target.is_relative_to(work)
        if target.exists():shutil.rmtree(target)
    generated={'core.lua':(ROOT/'tools/profile_windows_loading.lua').read_bytes(),'game-core.lua':(ROOT/'core.lua').read_bytes()}
    for name in args.source_files:generated[name]=(ROOT/name).read_bytes()
    create_dat(work/'probe.dat',{},generated)
    original='LoadingProfileTrace='+str(args.trace_textures).lower()+'\n'+(work/'launch').read_text(encoding='utf-8-sig')
    (work/'launch').write_text('LoadingProfileCPU='+str(args.cpu_timing).lower()+"\nLoadingProfileClock=lstg.StopWatch()\nassert(lstg.LoadPack('probe.dat','9961'))\nstart_game=true\nargs={'profile',\"setting.mod='东方Collection';setting.resx=960;setting.resy=540;setting.windowed=true;setting.vsync=false;setting.desktopPortrait=false\"}\n"+original,encoding='utf-8')
    result=work/'loading-profile.json'
    if result.exists():result.unlink()
    for dat in work.glob('*.dat'):
        with dat.open('rb') as file:
            while file.read(16*1024*1024):pass
    startup=subprocess.STARTUPINFO();startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW;startup.wShowWindow=0
    process=subprocess.Popen([str(work/'LuaSTGSub.exe')],cwd=work,startupinfo=startup)
    try:process.wait(timeout=180)
    except subprocess.TimeoutExpired:process.kill();process.wait();raise
    assert process.returncode==0,process.returncode
    assert result.is_file(),(work/'engine.log').read_text(encoding='utf-8',errors='replace')[-4000:]
    data=json.loads(result.read_text(encoding='utf-8'));assert data['ok'],data
    data['engine_sha256']=hashlib.file_digest((work/'LuaSTGSub.exe').open('rb'),'sha256').hexdigest()
    data['package']=str(args.package.resolve());data['source_overlays']=args.source_files
    data['scope']='Windows原生、独立玩家目录、热文件缓存、960x540窗口、关闭垂直同步与调试入口'
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print(json.dumps({k:data[k] for k in ['total_ms','initialize_ms','resources_ms','loading_frame_ms','render_ms','loading_frames']},ensure_ascii=False))
    print(json.dumps(sorted(data['categories'].items(),key=lambda x:-x[1]['self_ms'])[:14],ensure_ascii=False))
    print(json.dumps(sorted(data['paths'].items(),key=lambda x:-x[1]['total_ms'])[:20],ensure_ascii=False))


if __name__=='__main__':main()
