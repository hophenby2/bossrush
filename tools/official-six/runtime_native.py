#!/usr/bin/env python3
"""TH11/12执行层的原生绘制联调；明确不计作六作完整游戏验收。"""
import argparse,hashlib,json,os,subprocess,time,uuid
from pathlib import Path
from native import ROOT,fingerprints


def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--out',type=Path,required=True)
    ap.add_argument('--game',type=int,choices=(11,12),default=11)
    ap.add_argument('--stage',default='stage01');ap.add_argument('--entry',default='Boss')
    ap.add_argument('--difficulty',type=int,choices=range(5),default=3);ap.add_argument('--character',type=int,choices=range(6),default=0)
    ap.add_argument('--steps-per-draw',type=int,choices=range(1,17),default=8)
    ap.add_argument('--machine',type=int,choices=range(6));ap.add_argument('--mode',choices=('timeout','defeat'),default='timeout')
    ap.add_argument('--bomb-at',type=int,help='指定逻辑帧按一次原作灵击键')
    ap.add_argument('--capture',action='store_true',help='保存实际Metal绘制截图')
    ap.add_argument('--trace-draw',action='store_true',help='捕获截图帧的原始front绘制调用；仅用于诊断')
    ap.add_argument('--interpreter',action='store_true',help='全程关闭JIT作解释执行对照；仅用于诊断')
    ap.add_argument('--probe-atlas-gc',action='store_true',help='强制回收Lua对象后检查图集别名尺寸；仅用于诊断')
    ap.add_argument('--case-id',type=int,help='诊断指定原始阶段清单条目')
    ap.add_argument('--app',type=Path,default=ROOT/'macos/dist/Boss Rush HD.app');ap.add_argument('--timeout',type=float,default=300)
    args=ap.parse_args();out=args.out.resolve();label=f'TH{args.game}'
    if args.game==12 and args.case_id is None:ap.error('TH12联调需要指定 --case-id')
    if out.exists():ap.error('使用新的输出目录，避免旧结果混入')
    signature,hashes=fingerprints(args.app)
    out.mkdir(parents=True);data=out/'data';data.mkdir()
    request={'run_id':uuid.uuid4().hex,'source_fingerprint':signature,'fast':True,
             'stage':args.stage,'entry':args.entry,'difficulty':args.difficulty,'character':args.character,'steps_per_draw':args.steps_per_draw}
    request['mode']=args.mode
    request['capture']=args.capture
    request['trace_draw']=args.trace_draw;request['interpreter']=args.interpreter
    request['probe_atlas_gc']=args.probe_atlas_gc
    if args.machine is not None:request['machine']=args.machine
    if args.bomb_at is not None:request['bomb_at']=args.bomb_at
    if args.case_id is not None:request['case_id']=args.case_id
    config=out/'request.json';config.write_text(json.dumps(request,indent=2)+'\n')
    binary=args.app/'Contents/MacOS/BossRushHD'
    (out/'fingerprints.json').write_text(json.dumps({'code':hashes,'binary':hashlib.sha256(binary.read_bytes()).hexdigest()},indent=2)+'\n')
    env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_HEADLESS='1',BOSSRUSH_MAC_TEST=f'official{args.game}-runtime',BOSSRUSH_MAC_CASE_CONFIG=str(config))
    started=time.monotonic();path=data/f'bossrush/User/official{args.game}-runtime.json';last=None;error=None
    with (out/'stdout.log').open('w')as log:
        process=subprocess.Popen([str(binary)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT)
        while process.poll()is None and time.monotonic()-started<args.timeout:
            if path.exists():
                try:
                    report=json.loads(path.read_text());current=report.get('frames',0)//600
                    if current!=last:print(label+'真实引擎帧',report.get('frames'),'发弹',report.get('emitted'),'峰值弹数',report.get('max_bullets'),flush=True);last=current
                except (OSError,ValueError):pass
            time.sleep(.25)
        if process.poll()is None:
            process.terminate()
            try:process.wait(timeout=10)
            except subprocess.TimeoutExpired:process.kill();process.wait()
            error=label+'原生执行层超时'
    report=json.loads(path.read_text())if path.exists()else{}
    (out/'result.json').write_text(json.dumps({'exit_code':process.returncode,'wall_seconds':time.monotonic()-started,'error':error,'report':report},ensure_ascii=False,indent=2)+'\n')
    if error:raise RuntimeError(error)
    if process.returncode:raise RuntimeError(f'{label}原生进程异常退出：{process.returncode}')
    assert report.get('run_id')==request['run_id']and report.get('source_fingerprint')==signature,'结果来源不同'
    assert report.get('diagnostic')is True,'不能将执行层诊断提升为完整移植验收'
    assert report.get('case_id')==args.case_id,'实际执行的阶段与请求不同'
    assert report.get('passed')is True and report.get('finished')is True,report.get('error','检查没有完成')
    if args.game==11:
        assert report.get('remaining')==0 and len(report.get('phases',[]))>0,'阶段或清场未完成'
        assert all(p.get('finish') and p.get('renders',0)>0 for p in report['phases']),'有阶段没有结束或实际绘制'
    else:
        assert report.get('frames',0)>0 and report.get('renders',0)>0 and report.get('sounds_played',0)>0,'会话没有实际运行、绘制或播放声音'
    window=report.get('window',{});assert window.get('visible')is False and window.get('focused')is False and window.get('activation_policy')==2,'实际窗口不是无头模式'
    detail=('含原作机体射击/受弹；外部舞台效果只记录'if args.machine is not None else'固定靶点；不含原作自机与完整舞台效果')if args.game==11 else'完整会话执行层；原作文字布局、项目日文字体；HUD已接入部分显示，其余仍有记录边界'
    print(f'{label} 条目 {report.get("case_id")}真实执行/绘制联调通过；{detail}；非六作完整验收',flush=True)

if __name__=='__main__':main()
