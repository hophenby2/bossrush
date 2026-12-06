#!/usr/bin/env python3
"""同一Sub进程入口交替对比加密/未加密ZIP；预热文件缓存，不接触玩家数据。"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import shutil
import statistics
import subprocess
import time
import zipfile
from windows_dat import create_dat,extract_dat,run_zip,source_hash

ROOT=Path(__file__).resolve().parents[1]


def prepare(package,base):
    runtime=base/'runtime';payload=base/'payload';packs=base/'packs'
    for folder in [runtime,payload,packs]:folder.mkdir(parents=True,exist_ok=True)
    dats=[]
    with zipfile.ZipFile(package) as archive:
        for info in archive.infolist():
            target=runtime/Path(info.filename).name
            if target.exists():target.unlink()
            target.write_bytes(archive.read(info))
            if target.suffix=='.dat':dats.append(target)
    for dat in dats:
        extract_dat(dat,payload)
        if dat.name!='game.dat':dat.unlink()
    for relative in ['THlib/features.lua','THlib/UI/debug_mode.lua']:
        shutil.copy2(ROOT/relative,payload/relative)
    files={p.relative_to(payload).as_posix():p for p in payload.rglob('*') if p.is_file()}
    (payload/'windows/resume-version.txt').write_text(source_hash(files,{}),encoding='ascii')
    create_dat(packs/'encrypted.dat',files,{})
    manifest=payload/'files.lst';manifest.write_text('\n'.join(sorted(files))+'\n',encoding='utf-8')
    plain=packs/'plain.dat'
    if plain.exists():plain.unlink()
    run_zip('a','-tzip','-mx=6','-mcu=on','-scsUTF-8',plain.resolve(),'@files.lst',cwd=payload)
    run_zip('t',plain)
    with zipfile.ZipFile(packs/'encrypted.dat') as a,zipfile.ZipFile(plain) as b:
        assert set(a.namelist())==set(b.namelist())
        for x in a.infolist():
            y=b.getinfo(x.filename)
            assert (x.CRC,x.file_size,x.compress_type)==(y.CRC,y.file_size,y.compress_type),x.filename
            assert x.compress_size==y.compress_size+12 and x.flag_bits&1 and not y.flag_bits&1,x.filename
    create_dat(runtime/'probe.dat',{}, {'core.lua':(ROOT/'tools/benchmark_windows_archives.lua').read_bytes(),
                                      'game-core.lua':(payload/'core.lua').read_bytes()})
    original=(runtime/'launch').read_text(encoding='utf-8-sig')
    prelude="""ArchiveBenchmarkClock=lstg.StopWatch()
ArchiveBenchmarkResult={}
local load=lstg.LoadPack
lstg.LoadPack=function(path,...)
 local start=ArchiveBenchmarkClock:GetElapsed();local archive=load(path,...)
 if path=='game.dat' then ArchiveBenchmarkResult.mount_ms=(ArchiveBenchmarkClock:GetElapsed()-start)*1000 end
 return archive
end
assert(lstg.LoadPack('probe.dat','9961'))
start_game=true
args={'benchmark',"setting.mod='东方Collection';setting.resx=960;setting.resy=540;setting.windowed=true;setting.vsync=false;setting.desktopPortrait=false"}
"""
    (runtime/'launch').write_text(prelude+original,encoding='utf-8')
    return runtime,packs,{'members':len(files),'source_hash':source_hash(files,{}),
        'encrypted_bytes':(packs/'encrypted.dat').stat().st_size,'plain_bytes':plain.stat().st_size}


def run(runtime,packs,kind):
    for name in ['User','replay','snapshot']:
        target=(runtime/name).resolve()
        assert target.is_relative_to(runtime.resolve())
        if target.exists():shutil.rmtree(target)
    for name in ['benchmark-result.json','engine.log']:
        if (runtime/name).exists():(runtime/name).unlink()
    (runtime/'game.dat').unlink(missing_ok=True)
    os.link(packs/(kind+'.dat'),runtime/'game.dat')
    # 仅比较热文件缓存下的读取/解压/解密与资源初始化；不清理系统全局缓存。
    with (runtime/'game.dat').open('rb') as file:
        while file.read(16*1024*1024):pass
    startup=subprocess.STARTUPINFO();startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW;startup.wShowWindow=0
    started=time.perf_counter()
    process=subprocess.Popen([str(runtime/'LuaSTGSub.exe')],cwd=runtime,startupinfo=startup)
    try:process.wait(timeout=150)
    except subprocess.TimeoutExpired:
        process.kill();process.wait();raise
    assert process.returncode==0,process.returncode
    path=runtime/'benchmark-result.json'
    assert path.is_file(),(runtime/'engine.log').read_text(encoding='utf-8',errors='replace')[-4000:]
    result=json.loads(path.read_text(encoding='utf-8'))
    assert result['ok'],result
    result['process_exit_ms']=(time.perf_counter()-started)*1000;result['variant']=kind
    return result


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('package',type=Path);parser.add_argument('--work-dir',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True);parser.add_argument('--runs',type=int,default=5)
    parser.add_argument('--reuse-packs',action='store_true',help='复用已生成的同内容测试包，只更新测量脚本')
    args=parser.parse_args()
    if args.runs<1:parser.error('--runs必须大于零')
    base=args.work_dir.resolve();base.mkdir(parents=True,exist_ok=True)
    if args.reuse_packs:
        runtime,packs,payload=base/'runtime',base/'packs',base/'payload'
        for relative in ['THlib/features.lua','THlib/UI/debug_mode.lua']:
            assert (payload/relative).read_bytes()==(ROOT/relative).read_bytes(),relative
        create_dat(runtime/'probe.dat',{}, {'core.lua':(ROOT/'tools/benchmark_windows_archives.lua').read_bytes(),
                                          'game-core.lua':(payload/'core.lua').read_bytes()})
        files={p.relative_to(payload).as_posix():p for p in payload.rglob('*') if p.is_file() and p.name!='files.lst'}
        info={'members':len(files),'source_hash':source_hash(files,{}),
              'encrypted_bytes':(packs/'encrypted.dat').stat().st_size,'plain_bytes':(packs/'plain.dat').stat().st_size}
    else:runtime,packs,info=prepare(args.package.resolve(),base)
    samples=[]
    for kind in ['plain','encrypted']:
        row=run(runtime,packs,kind);print('预热 '+kind+' '+str(round(row['menu_first_render_ms'],2))+' ms',flush=True)
    for pair in range(args.runs):
        order=['plain','encrypted'] if pair%2==0 else ['encrypted','plain']
        for kind in order:
            row=run(runtime,packs,kind);row['pair']=pair+1;samples.append(row)
            args.output.parent.mkdir(parents=True,exist_ok=True)
            args.output.write_text(json.dumps({'setup':info,'samples':samples},ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
            print(f"第{pair+1}组 {kind}: 菜单{row['menu_first_render_ms']:.2f} ms，资源{row['resources_ms']:.2f} ms",flush=True)
    summary={}
    for kind in ['plain','encrypted']:
        summary[kind]={}
        for key in ['mount_ms','core_ms','game_init_ms','resources_ms','menu_first_render_ms']:
            values=[s[key] for s in samples if s['variant']==kind]
            summary[kind][key]={'median':statistics.median(values),'min':min(values),'max':max(values)}
    result={'setup':info,'samples':samples,'summary':summary,'cache':'每次新进程，文件缓存预热，先各运行一次预热再交替测试',
            'source_base_commit':subprocess.check_output(['git','-C',str(ROOT),'rev-parse','HEAD'],text=True).strip()}
    args.output.write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print(json.dumps(summary,ensure_ascii=False),flush=True)


if __name__=='__main__':main()
