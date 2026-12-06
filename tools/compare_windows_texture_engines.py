#!/usr/bin/env python3
"""在同一Windows电脑重放真实启动纹理；同时记录API与GPU回读完成耗时，不代表全游戏启动。"""
from pathlib import Path
import argparse,hashlib,json,re,shutil,statistics,subprocess,zipfile
from windows_atlases import read_atlases
from windows_dat import extract_dat
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('package',type=Path);parser.add_argument('--trace',type=Path,required=True)
    parser.add_argument('--x-engine',type=Path,required=True);parser.add_argument('--x-source',type=Path,required=True)
    parser.add_argument('--work-dir',type=Path,required=True);parser.add_argument('--output',type=Path,required=True)
    parser.add_argument('--runs',type=int,default=3)
    parser.add_argument('--gles-driver',choices=['pvr','angle'],default='pvr',help='Windows-x默认PVR，ANGLE作为单独条件记录')
    parser.add_argument('--lua51',type=Path,help='给x加载指定的LuaJIT DLL，单独记录相同VM控制条件')
    args=parser.parse_args();base=args.work_dir.resolve();assert not ROOT.is_relative_to(base)
    assert not any(base.is_relative_to(ROOT/name) for name in ['User','replay']),'不能使用玩家数据目录'
    if args.runs<1:parser.error('--runs必须大于0')
    base.mkdir(parents=True,exist_ok=True);payload=base/'payload';sub=base/'sub';x=base/'x'
    sub.mkdir(exist_ok=True);x.mkdir(exist_ok=True)
    with zipfile.ZipFile(args.package) as z:
        for info in z.infolist():
            name=Path(info.filename).name
            if name.endswith('.dat'):
                dat=base/name;dat.write_bytes(z.read(info));extract_dat(dat,payload)
            else:(sub/name).write_bytes(z.read(info))
    frames=read_atlases(payload/'windows/asset_atlases.lua')
    aliases=dict(re.findall(r'\["(.*?)"\]="(.*?)"',(payload/'windows/asset_aliases.lua').read_text(encoding='utf-8')))
    canonical={p.lower():p for p in re.findall(r'"([^"]+)"',(payload/'windows/file_index.lua').read_text(encoding='utf-8'))}
    requests=[];seen=set();source=json.loads(args.trace.read_text(encoding='utf-8'))
    for row in source['texture_requests']:
        assert row['pool']=='global','对照器当前仅覆盖启动全局池'
        path=row['path'].replace('\\','/');path=canonical.get(path.lower(),path);frame=frames.get(path)
        if frame:
            seen.add(row['name']);name,path='@atlas:'+frame[0],frame[0]
        else:name,path=row['name'],aliases.get(path,path)
        if name in seen:continue
        seen.add(name);file=payload/path;assert file.is_file(),file
        requests.append([name,file.as_posix()])
    assert requests
    shutil.copy2(args.x_engine,x/'LuaSTG-x.exe')
    for dll in args.x_engine.parent.glob('*.dll'):shutil.copy2(dll,x/dll.name)
    if args.gles_driver=='angle':
        for name in ['libEGL.dll','libGLESv2.dll']:
            shutil.copy2(args.x_source/'frameworks/external/ANGLE/prebuilt_win64'/name,x/name)
    if args.lua51:shutil.copy2(args.lua51,x/'lua51.dll')
    shutil.copytree(args.x_source/'src',x/'src',dirs_exist_ok=True);shutil.copytree(args.x_source/'res',x/'res',dirs_exist_ok=True)
    shutil.copy2(ROOT/'tools/texture_replay_sub.lua',sub/'core.lua');(sub/'launch').unlink()
    shutil.copy2(ROOT/'tools/texture_replay_x.lua',x/'main.lua')
    (x/'setting').write_text(json.dumps({'windowsize_w':960,'windowsize_h':540,'windowed':True,'vsync':False}),encoding='utf-8')
    for folder in [sub,x]:
        shutil.copy2(ROOT/'tools/texture_replay_common.lua',folder/'common.lua')
        text='return {requests={'+','.join('{'+json.dumps(n,ensure_ascii=False)+','+json.dumps(p,ensure_ascii=False)+'}' for n,p in requests)+'},capture='+json.dumps((folder/'readback.png').as_posix())+'}'
        (folder/'manifest.lua').write_text(text,encoding='utf-8')
    def run(kind):
        folder=sub if kind=='sub' else x;result=folder/'result.json'
        for file in [result,folder/'readback.png',folder/'bootstrap-error.txt',folder/'api-result.json']:
            if file.exists():file.unlink()
        for _,name in requests:
            with Path(name).open('rb') as f:
                while f.read(8*1024*1024):pass
        startup=subprocess.STARTUPINFO();startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW;startup.wShowWindow=0
        process=subprocess.Popen([str(folder/('LuaSTGSub.exe' if kind=='sub' else 'LuaSTG-x.exe'))],cwd=folder,startupinfo=startup,stdout=(folder/'stdout.log').open('w'),stderr=subprocess.STDOUT)
        try:process.wait(timeout=120)
        except subprocess.TimeoutExpired:process.kill();process.wait();raise
        if not result.is_file():raise RuntimeError((folder/'bootstrap-error.txt').read_text() if (folder/'bootstrap-error.txt').exists() else f'{kind}未产生结果，退出码{process.returncode}：{folder}')
        row=json.loads(result.read_text(encoding='utf-8'));assert row['ok'],row
        with Image.open(folder/'readback.png') as capture:
            assert capture.size==(32,32) and any(lo!=hi for lo,hi in capture.convert('RGB').getextrema()),'回读未包含纹理绘制'
        row['engine']=kind
        print(json.dumps(row,ensure_ascii=False),flush=True);return row
    for kind in ['sub','x']:run(kind)
    rows=[]
    for pair in range(args.runs):
        for kind in (['sub','x'] if pair%2==0 else ['x','sub']):rows.append(run(kind))
    report={'scope':'同机同文件，热缓存、新进程，禁用mipmap，主线程优先级统一为HIGHEST，含所有纹理绘制及GPU回读；不是全游戏启动对比',
        'requests':len(requests),'trace_requests':len(source['texture_requests']),'gles_driver':args.gles_driver,'package_sha256':hashlib.file_digest(args.package.open('rb'),'sha256').hexdigest(),
        'x_lua51_sha256':hashlib.file_digest((x/'lua51.dll').open('rb'),'sha256').hexdigest(),
        'engine_sha256':{kind:hashlib.file_digest(file.open('rb'),'sha256').hexdigest() for kind,file in [('sub',sub/'LuaSTGSub.exe'),('x',x/'LuaSTG-x.exe')]},
        'samples':rows,'summary':{kind:{key:statistics.median(r[key] for r in rows if r['engine']==kind) for key in ['api_ms','ready_ms']} for kind in ['sub','x']}}
    args.output.parent.mkdir(parents=True,exist_ok=True);args.output.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8');print(json.dumps(report['summary']),flush=True)


if __name__=='__main__':main()
