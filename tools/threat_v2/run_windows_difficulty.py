"""Windows 原生练习逐卡测试。只在仓库外的独立桌面和数据目录运行。"""
import argparse
import ctypes as ct
from ctypes import wintypes as w
import hashlib
import json
import os
from pathlib import Path
import shutil
import sys
import threading
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(ROOT / 'tools/th3x-tests'))
import native_engine


class Startup(ct.Structure):
    _fields_ = [('cb', w.DWORD), ('reserved', w.LPWSTR), ('desktop', w.LPWSTR),
                ('title', w.LPWSTR), ('params', w.DWORD*8), ('show', w.WORD),
                ('size', w.WORD), ('ptr', w.LPVOID), ('io', w.HANDLE*3)]


class Info(ct.Structure):
    _fields_ = [('handle', w.HANDLE), ('thread', w.HANDLE), ('pid', w.DWORD), ('tid', w.DWORD)]


def available_mb():
    # Windows 的提交限额与空闲物理内存是两条独立限制。
    state = (ct.c_ulonglong*8)()
    state[0] = ct.sizeof(state)
    if not ct.windll.kernel32.GlobalMemoryStatusEx(ct.byref(state)):
        raise ct.WinError()
    return min(state[2],state[4])//1048576


startup_lock = threading.Lock()


def engine(cwd, env, timeout):
    u, k = ct.windll.user32, ct.windll.kernel32
    u.CreateDesktopW.restype = w.HANDLE
    desk = f'Refuge{os.getpid()}_{threading.get_native_id()}'
    desktop = u.CreateDesktopW(desk, None, None, 0, 0x1ff, None)
    if not desktop:
        raise ct.WinError()
    si, pi = Startup(), Info()
    si.cb, si.desktop = ct.sizeof(si), desk
    exe = str(cwd / 'LuaSTGSub.exe')
    block = ct.create_unicode_buffer(''.join(a+'='+b+'\0' for a, b in sorted(env.items())))
    try:
        with startup_lock:
            while available_mb()<3600:
                time.sleep(3)
            if not k.CreateProcessW(exe, ct.create_unicode_buffer('"'+exe+'"'), None, None,
                                    False, 1024, block, str(cwd), ct.byref(si), ct.byref(pi)):
                raise ct.WinError()
            time.sleep(1)
        h = w.HANDLE(pi.handle)
        end=time.monotonic()+timeout
        while k.WaitForSingleObject(h, 2000)==258:
            if time.monotonic()>end or available_mb()<1500:
                k.TerminateProcess(h, 124)
                k.WaitForSingleObject(h, 10000)
                return 124
        code = w.DWORD()
        k.GetExitCodeProcess(h, ct.byref(code))
        return code.value
    finally:
        for v in (pi.thread, pi.handle):
            if v:
                k.CloseHandle(w.HANDLE(v))
        u.CloseDesktop(w.HANDLE(desktop))


def prepare(home, zlib, snapshot=None):
    cwd = home / 'bossrush'
    if not cwd.exists():
        if snapshot:
            cwd.mkdir(parents=True)
            for name in ('THlib', 'mod', 'Resources', 'music', 'shader'):
                shutil.copytree(snapshot/name, cwd/name, copy_function=os.link)
            for name in ('User', 'replay', 'snapshot'):
                (cwd/name).mkdir()
            for f in snapshot.iterdir():
                if f.is_file() and f.suffix.lower() not in ('.txt', '.log'):
                    shutil.copy2(f, cwd)
        else:
            native_engine.prepare(cwd)
        (home/'.isolated').touch()
    if not (home/'.isolated').is_file() or cwd.is_junction() or cwd.is_symlink():
        raise ValueError('请指定新的隔离目录')
    (cwd/'macos').mkdir(exist_ok=True)
    shutil.copy2(ROOT/'macos/lua/threat_capture_geometry.lua', cwd/'macos')
    shutil.copy2(ROOT/'macos/lua/threat_capture.lua', cwd/'native_test.lua')
    shutil.copy2(zlib, cwd/'zlib1.dll')
    return cwd


def launch(home, level, keys, seed, fingerprint, timeout, library=None, shoot=False):
    cwd = home/'bossrush'
    env = {k:v for k,v in os.environ.items() if not k.startswith('BOSSRUSH_')}
    env.update(BOSSRUSH_CAPTURE_LEVEL=str(level), BOSSRUSH_CAPTURE_KEYS=','.join(map(str, keys)),
               BOSSRUSH_CAPTURE_SEED=str(seed), BOSSRUSH_CAPTURE_FINGERPRINT=fingerprint,
               BOSSRUSH_MAC_DATA=home.as_posix(), BOSSRUSH_CAPTURE_SHOOT=str(int(shoot)))
    if library:
        env.update(BOSSRUSH_REFUGE_LIBRARY=library.as_posix(), BOSSRUSH_REFUGE_MARGIN='1')
    else:
        env.update(BOSSRUSH_CAPTURE_CATALOGUE_ONLY='1')
    err = cwd/'capture-error.txt'
    err.write_bytes(b'')
    # CreateDesktop 与系统桌面堆、图形设备初始化有关，失败时不能当作本卡已执行。
    for attempt in range(3):
        try:
            result = engine(cwd, env, timeout)
        except OSError as exc:
            if attempt==2:
                return 125, str(exc)
            print('启动失败',home,exc,flush=True)
            result=125
        if result not in (125,0xc0000142):
            break
        time.sleep(3+attempt*4)
    logs = [p.read_text('utf8', errors='replace') for p in [err, cwd/'native-boot.log'] if p.exists()]
    return result, ''.join(logs)


def selected(cards):
    # 项目练习菜单里还有同一组攻击的整场入口，不能重复参加难度排行。
    return [c for c in cards if c['level'] not in (31, 100) and c.get('role') != 'road'
            and not c.get('aggregate')]


def covered(data):
    # 只有碰到自机后才记录到光柱会严重低估占用。单靠 checks 非零不足以证明覆盖。
    return data['complete'] and not any(
        'th39/runtime.lua' in source and item['unframed_active_records'] > item['checks']
        for source,item in data.get('manual_classes',{}).items())


def measurements_complete(folder,key):
    # 进程中断后不得沿用缺少视野文件的新版采样，也不要求旧版补列。
    meta=folder/f'{key}.refuge.json'
    if not meta.is_file():
        return False
    try:
        info=json.loads(meta.read_text('utf8'))
        frames=info['frames']
        schema=info.get('vision_schema',0)
        motor=info.get('motor_schema',0)
        motor_columns={0:0,1:6,2:13}[motor]
        actions=info.get('action_schema',0)
        action_columns={0:0,1:58,2:98,3:99}[actions]
        reading=info.get('reading_schema',0)
        return (schema in (0,1) and frames>0 and
                (folder/f'{key}.difficulty.f32').stat().st_size==frames*17*4 and
                (not motor or (schema==1 and (folder/f'{key}.motor.f32').stat().st_size==frames*motor_columns*4)) and
                (not actions or (motor==2 and (actions==1 or reading==1) and
                    (folder/f'{key}.actions.f32').stat().st_size==frames*action_columns*4)) and
                (not reading or (reading==1 and actions>0 and
                    (folder/f'{key}.reading.f32').stat().st_size==frames*27*4)) and
                (not schema or (folder/f'{key}.vision.f32').stat().st_size==frames*8*4))
    except (KeyError, OSError, ValueError):
        return False


def rotation_independent(data):
    """复核旧矩形口径时只复用没有额外矩形的样本。超出已知观测列数就重跑。"""
    level=data['spec']['level']
    if level<=33:
        return True
    # 灵梦输出观测每帧两个固定框，幕华祭另有固定观测。按整卡逐组核算。
    base=4 if level in (35,37) else 2
    return data['shapes'].get('2',0)==base*data['sampled_frames']


def contact_independent(data):
    # 祈华梦的镜像半轴与栖霞园的光背绑定均影响实际弹场或路线，两作必须重跑。
    # 其他作品只变更事后触碰复核。旧结果仍需逐帧对照，不能只核对总帧数。
    return data['spec']['level'] not in (39,41)


def run_all(args, base, cards):
    from concurrent.futures import ThreadPoolExecutor
    from queue import Queue, Empty
    jobs = Queue()
    library = args.library.resolve()
    fingerprint = hashlib.sha256(library.read_bytes()+str(args.seed).encode()+
        (ROOT/'macos/lua/threat_capture.lua').read_bytes()+
        (ROOT/'macos/lua/threat_capture_geometry.lua').read_bytes()+
        (base/'snapshot/bossrush/mod/GAME/th43.lua').read_bytes()).hexdigest()
    modes = [False,True] if args.both else [args.shoot]
    outputs = {mode:base/f'{"shoot" if mode else "run"}-{args.seed}' for mode in modes}
    def archive(user,key,output):
        for ext in ('difficulty.f32','vision.f32','motor.f32','actions.f32','reading.f32','refuge.json','hits.tsv','capture.json'):
            f=user/f'{key}.{ext}'
            if f.exists():
                shutil.copy2(f,output)
    for output in outputs.values():
        output.mkdir(exist_ok=True)
    def reusable(data,path):
        version = data.get('fingerprint')
        if version==fingerprint or (version and version==args.previous_visual):
            return True
        if not version or version not in (args.previous_rotation,args.previous_contact):
            return False
        if version==args.previous_rotation and not rotation_independent(data):
            return False
        if args.previous_contact:
            path=path.with_name(str(data['spec']['key'])+'.hits.tsv')
            if not contact_independent(data) or not path.is_file():
                return False
            hits={int(line.split()[0]) for line in path.read_text('utf8').splitlines()[1:] if line}
            if hits!=set(data.get('native_collision_ticks',[])):
                return False
        return True
    # 进程中途退出仍可回收已关闭文件的卡。只接收已复核的版本，拒绝半写入。
    if args.recover:
        for path in base.glob('[ws][0-9][0-9]/bossrush/User/*.capture.json'):
            try:
                data=json.loads(path.read_text('utf8'))
            except (ValueError, PermissionError):
                continue
            if not reusable(data,path) or data.get('firing') not in modes or not covered(data):
                continue
            key=data['spec']['key']
            dest=outputs[data['firing']]
            if (not (dest/path.name).exists() or not measurements_complete(dest,key)) and measurements_complete(path.parent,key):
                archive(path.parent,key,dest)
    done = set()
    for mode,output in outputs.items():
        for path in output.glob('*.capture.json'):
            data = json.loads(path.read_text('utf8'))
            if not reusable(data,path):
                if data['fingerprint'] not in (args.previous_rotation,args.previous_contact,args.refresh_fingerprint):
                    raise ValueError('旧结果来自其他版本，请指定新的隔离目录')
                continue
            if covered(data) and data['firing']==mode and measurements_complete(output,data['spec']['key']):
                done.add((mode,data['spec']['key']))
    chosen = set(map(int,args.keys.split(','))) if args.keys else set()
    levels = list(map(int,args.levels.split(','))) if args.levels else sorted({c['level'] for c in cards})
    chunks = []
    for mode in modes:
        for level in levels:
            keys = [c['key'] for c in cards if c['level']==level and (mode,c['key']) not in done
                    and (not chosen or c['key'] in chosen)]
            for i in range(0,len(keys),args.batch):
                chunks.append((i,mode,level,keys[i:i+args.batch]))
    print('待采集', sum(len(row[-1]) for row in chunks),'组',flush=True)
    for _,mode,level,keys in sorted(chunks,key=lambda r:r[0]):
        jobs.put((mode,level,keys))

    def worker(index):
        home = base/f'{"s" if args.shoot else "w"}{index+args.offset:02d}'
        cwd = prepare(home,args.zlib,base/'snapshot/bossrush')
        user = cwd/'User'
        while True:
            try:
                shoot, level, keys = jobs.get_nowait()
                output=outputs[shoot]
            except Empty:
                return
            # 只缩小隔离进程的载入范围，练习注册索引、攻击脚本及资源保持原样。
            path = cwd/'mod/content.lua'
            src = (base/'snapshot/bossrush/mod/content.lua').read_text('utf8')
            stages = f"'{level+2}'"
            if level==37:
                # 两部幕华祭通过同一组类接入手写光柱，保持发布版两套运行时的注册顺序。
                stages="'37','39'"
            if level<=33 or level in (38,39,40):
                # OriginalStageFlow.install 同时查找妖妖梦与风神录的道中切分来源。
                stages = ','.join(f"'{i}'" for i in sorted({34,35,level+2}))
            content = src[:src.index('stages={')]+'stages={'+stages+'}'+src[src.index(',ports='):]
            if os.path.samefile(path,base/'snapshot/bossrush/mod/content.lua'):
                path.unlink()
            path.write_text(content,'utf8')
            # 两个移植作的整关入口直接访问 ports 表，只注册本进程已加载的作品。
            path = cwd/'mod/main_stage.lua'
            source = base/'snapshot/bossrush/mod/main_stage.lua'
            if os.path.samefile(path,source):
                path.unlink()
            ports = str(level) if level in (39,40) else ''
            path.write_text(source.read_text('utf8').replace('ipairs({39,40})','ipairs({'+ports+'})'),'utf8')
            for key in keys:
                path = user/f'{key}.capture.json'
                if path.is_file():
                    path.unlink()
            while keys:
                started=time.time()
                print('开始',index,level,len(keys),keys[0],shoot,flush=True)
                (home/'batch.json').write_text(json.dumps(keys),'utf8')
                status,error = launch(home,level,keys,args.seed,fingerprint,args.timeout,library,shoot)
                pending=[]
                for key in keys:
                    path=user/f'{key}.capture.json'
                    if not path.is_file():
                        pending.append(key)
                        continue
                    c=json.loads(path.read_text('utf8'))
                    print('结束',index,key,c['last_frame'],c['ended'],str(c['issues'])[:180],flush=True)
                    if c['firing']!=shoot or c['fingerprint']!=fingerprint:
                        raise ValueError('组别或采样版本不一致')
                    archive(user,key,output)
                    if c['complete']:
                        (output/f'{key}.error.txt').unlink(missing_ok=True)
                if status or error or pending:
                    print('异常',index,status,pending[:1],error[:800],flush=True)
                    if pending:
                        (output/f'{pending[0]}.error.txt').write_text(str(status)+'\n'+error,'utf8')
                    if ('loading.lua' in error or 'in function \'catalogue\'' in error) and len(pending)==len(keys):
                        raise RuntimeError(error)
                print('批次耗时',index,round(time.time()-started,1),flush=True)
                keys=pending[1:]
    def guarded_worker(index):
        try:
            worker(index)
        except Exception:
            import traceback
            traceback.print_exc()
            raise
    with ThreadPoolExecutor(args.jobs) as pool:
        list(pool.map(guarded_worker,range(min(args.jobs,jobs.qsize()))))
    def finished(mode,output,key):
        path=output/f"{key}.capture.json"
        if not path.exists() or not measurements_complete(output,key):
            return False
        data=json.loads(path.read_text('utf8'))
        return reusable(data,path) and covered(data) and data['firing']==mode
    missing=[(mode,c['key']) for mode,output in outputs.items() for c in cards if c['level'] in levels
             and (not chosen or c['key'] in chosen) and not finished(mode,output,c['key'])]
    if missing:
        raise RuntimeError(f'缺少 {len(missing)} 张 {missing}')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('home', type=Path)
    p.add_argument('--zlib', type=Path, required=True)
    p.add_argument('--seed', type=int, default=20260916)
    p.add_argument('--jobs', type=int, default=4)
    p.add_argument('--offset', type=int, default=0)
    group=p.add_mutually_exclusive_group()
    group.add_argument('--shoot', action='store_true')
    group.add_argument('--both', action='store_true')
    p.add_argument('--recover', action='store_true')
    p.add_argument('--previous-rotation', help='仅修订旋转矩形适配时的前版完整指纹')
    p.add_argument('--previous-contact', help='修订圆周触碰、镜像轴和光背绑定前的完整指纹')
    p.add_argument('--previous-visual', help='仅剔除非有限消弹特效前的完整指纹，旧版遇此特效会中止采集')
    p.add_argument('--refresh-fingerprint', help='指定需要整组重测的旧版完整指纹，重测失败时不复用')
    p.add_argument('--batch', type=int, default=12)
    p.add_argument('--timeout', type=int, default=900)
    p.add_argument('--levels')
    p.add_argument('--keys')
    p.add_argument('--library', type=Path)
    args = p.parse_args()
    base = args.home.resolve()
    if base.is_relative_to(ROOT) or ROOT.is_relative_to(base):
        p.error('请在仓库外为本轮创建独立目录')
    if args.library and (base/'catalogue.json').exists():
        cards = json.loads((base/'catalogue.json').read_text('utf8'))['cards']
        return run_all(args,base,selected(cards))
    home = base/'snapshot'
    cwd = prepare(home, args.zlib)
    status, error = launch(home, 0, [], args.seed, 'catalogue', 180)
    if status or error:
        raise RuntimeError(f'{status} {error}')
    manifest = cwd/'User/capture-manifest.json'
    cards = json.loads(manifest.read_text('utf8'))['cards']
    print('练习入口', len(cards), flush=True)
    shutil.copy2(manifest, base/'catalogue.json')
    print('独立符卡和非符',len(selected(cards)),flush=True)
    if args.library:
        run_all(args,base,selected(cards))


if __name__ == '__main__':
    main()
