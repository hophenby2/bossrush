#!/usr/bin/env python3
"""原版TH10闭环输入实验：观察当前弹场，回传下一帧方向键，由原版执行。

mirror原样回传录像下一帧输入，用完整原录像核对桥接时序。
solver只回传在线求解器的方向键，原版继续更新发弹、移动与碰撞。
"""
import argparse
import csv
import ctypes
import hashlib
import json
import os
from pathlib import Path
import socket
import struct
import subprocess
import sys
import time

import numpy as np
from align_refuge import canonical_rows, configure, movement_summary

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]


def receive(stream,n,allow_eof=False):
    data=bytearray()
    while len(data)<n:
        chunk=stream.recv(n-len(data))
        if not chunk:
            if allow_eof and not data:return None
            raise EOFError(f'原版消息被截断：{len(data)}/{n}')
        data.extend(chunk)
    return bytes(data)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--config',type=Path,required=True);p.add_argument('--key',required=True)
    p.add_argument('--mode',choices=['mirror','solver'],required=True)
    p.add_argument('--out',type=Path,required=True);p.add_argument('--replay',type=Path,required=True)
    p.add_argument('--game-dir',type=Path,required=True);p.add_argument('--wine-prefix',type=Path,required=True)
    p.add_argument('--game-config',type=Path,help='原目录无配置时采用已验证的任务配置')
    p.add_argument('--prefix-template',type=Path,help='新建隔离Wine目录时使用的任务模板')
    p.add_argument('--start-stage',type=int,choices=[1,2,3,5,6],help='默认直接进入目标面；四面从三面连续进入')
    p.add_argument('--setup-area',help='可选通用整位目标x,y；默认接管当前站位，不强制返回板底中央')
    p.add_argument('--initial-position',help='显式改设接管帧初始位置x,y；只设置一次，此后由原版执行方向键')
    p.add_argument('--control-first',type=int,help='从此原版计数器才接管输入；此前仍按录像播放，用于分开开卡收点整位')
    p.add_argument('--kernel-source',type=Path,help='明确记录源码指纹的求解器实验版本；默认正式内核')
    p.add_argument('--regions',action='store_true',help='保存同一次运行的15/60/120帧二维安全区，供本地HTML读取')
    a=p.parse_args();a.out=a.out.resolve();a.out.mkdir(parents=True,exist_ok=False)
    initial_position=None
    if a.initial_position:
        assert a.mode=='solver','原样录像校验不得改变初始位置'
        initial_position=list(map(float,a.initial_position.split(',')))
        assert len(initial_position)==2 and -184<=initial_position[0]<=184 and -208<=initial_position[1]<=192
    spec=next(s for s in json.loads(a.config.read_text())['cases'] if s['key']==a.key)
    spec=dict(spec)
    source_first=spec['first']
    if a.control_first is not None:
        assert source_first<=a.control_first<=spec['last']
        spec['first']=a.control_first
    start_stage=a.start_stage or (3 if spec['stage']==4 else spec['stage'])
    assert spec['game']==10,'当前闭环输入地址只核对TH10 1.00a'
    replay_hash=hashlib.sha256(a.replay.read_bytes()).hexdigest()
    kernel=a.kernel_source or ROOT/'tools/threat_v2/refuge_kernel.cpp';kernel_hash=hashlib.sha256(kernel.read_bytes()).hexdigest()
    (a.out/'refuge_kernel.cpp').write_bytes(kernel.read_bytes())
    library=a.out/'librefuge.dylib'
    if a.mode=='solver':
        subprocess.run(['clang++','-O3','-std=c++17','-ffp-contract=off','-DREFUGE_LIBRARY','-dynamiclib',str(a.out/'refuge_kernel.cpp'),'-lz','-o',str(library)],check=True)
    lib,ptr=configure(library) if a.mode=='solver' else (None,None)
    server=socket.socket();server.bind(('127.0.0.1',0));server.listen(1);server.settimeout(1)
    port=server.getsockname()[1]
    env=dict(os.environ,NATIVE_CONTROL_RANGE=f"{spec['stage']}:{spec['first']}:{spec['last']}",NATIVE_CONTROL_PORT=str(port),
             NATIVE_CONTROL_STOP_ATTACK_END='1' if a.mode=='solver' else '0',
             BOSSRUSH_REFUGE_MARGIN='1',BOSSRUSH_REFUGE_TARGET_POLICY='reserve',BOSSRUSH_REFUGE_AREA_X='0',BOSSRUSH_REFUGE_AREA_Y='-208')
    os.environ.update({k:v for k,v in env.items() if k.startswith('BOSSRUSH_REFUGE_')})
    if a.regions:os.environ['BOSSRUSH_REFUGE_REGIONS']=str(a.out/'safety-regions.bin.gz')
    else:os.environ.pop('BOSSRUSH_REFUGE_REGIONS',None)
    env.pop('NATIVE_CONTROL_INITIAL_POSITION',None)
    if initial_position:env['NATIVE_CONTROL_INITIAL_POSITION']=a.initial_position
    args=[sys.executable,str(HERE/'run.py'),str(a.replay),'--game-dir',str(a.game_dir),'--run-dir',str(a.out/'native'),
          '--wine-prefix',str(a.wine_prefix),'--scene','--start-stage',str(start_stage),'--stop',f"{spec['stage']}:{spec['last']}"]
    if a.game_config:args.extend(['--config',str(a.game_config)])
    if a.prefix_template:args.extend(['--prefix-template',str(a.prefix_template)])
    with (a.out/'launcher.log').open('w') as log:
        process=subprocess.Popen(args,env=env,stdout=log,stderr=subprocess.STDOUT)
        try:
            print('等待原版进入选段',a.key,a.mode,'后台窗口',flush=True)
            deadline=time.monotonic()+600
            while True:
                try:stream,_=server.accept();break
                except socket.timeout:
                    native_log=a.out/'native/wine-run.log'
                    if native_log.exists():
                        with native_log.open('rb') as failed:
                            failed.seek(0,2);failed.seek(max(0,failed.tell()-65536));tail=failed.read()
                        if b'wine: Unhandled page fault' in tail:
                            raise RuntimeError('原版Wine进程在进入选段前崩溃，见native/wine-run.log；不等待600秒超时，也不记作求解器通过')
                    assert process.poll() is None,'原版进入选段前退出，见launcher.log'
                    assert time.monotonic()<deadline,'等待原版选段超时'
            stream.settimeout(90);stream.setsockopt(socket.IPPROTO_TCP,socket.TCP_NODELAY,1)
            identities={};positions=[];states=[];commands=[];contexts=[];feedback=[];first=True;expected=None
            motion=ctypes.CDLL(str(library.resolve())) if lib else None
            if motion:motion.refuge_motion_sample.argtypes=[ctypes.c_int]+[ctypes.c_double]*3+[ctypes.c_uint,ptr]
            if lib:lib.refuge_move_rate.argtypes=[ctypes.c_double]
            point=(ctypes.c_double*2)();sample=(ctypes.c_double*2)()
            with stream,(a.out/'input-feedback.tsv').open('w') as f:
                f.write('frame\tcounter\tx\ty\tstate\toriginal_next\tselected_next\tpredicted_x\tpredicted_y\tfeedback_error\tspell\tspell_flags\tmove_rate\n')
                while True:
                    header=receive(stream,64,True)
                    if header is None:break
                    version,stage,tick,x,y,state,n,original=struct.unpack('<8d',header)
                    assert version in [1,2,3] and stage==spec['stage'] and tick==spec['first']+len(positions)
                    sid,flags=struct.unpack('<2d',receive(stream,16)) if version>=2 else (-1,0)
                    rate=struct.unpack('<d',receive(stream,8))[0] if version>=3 else 1.
                    if version>=2:x=x/100.;y=224-y/100.
                    assert 0<=n<=6000 and n==int(n)
                    raw=np.frombuffer(receive(stream,int(n)*160),dtype='<f8').reshape(-1,20)
                    assert np.isfinite(raw).all()
                    error=0. if expected is None else float(np.linalg.norm(np.array([x,y])-expected));feedback.append(error)
                    if first:
                        if lib:
                            setup=tuple(map(float,a.setup_area.split(','))) if a.setup_area else (x,y)
                            assert len(setup)==2
                            os.environ.update(BOSSRUSH_REFUGE_AREA_X=str(setup[0]),BOSSRUSH_REFUGE_AREA_Y=str(setup[1]))
                            lib.refuge_reset(33);lib.refuge_host_float_storage(0)
                            lib.refuge_synchronous_observations(1)
                        first=False
                    if lib:
                        lib.refuge_move_rate(rate)
                        rows=canonical_rows(raw,10,identities,len(positions))
                        assert len({(r[1],r[2]) for r in rows})==len(rows),'同步观测中存在同一物体的多个采样时刻'
                        lib.refuge_observe(rows.ctypes.data_as(ptr),len(rows));lib.refuge_step(x,y,point)
                        # 与原版方向键表反查，不能把连续坐标直接写给原版。
                        selected=None
                        for keys in [4,0]+[focus+vertical+horizontal for focus in [4,0] for vertical in [0,16,32] for horizontal in [0,64,128] if vertical or horizontal]:
                            motion.refuge_motion_sample(33,rate,x,y,keys,sample)
                            if np.linalg.norm(np.array(point)-sample)<1e-4:selected=keys|0x101;break
                        assert selected is not None,f'求解器产生了原版按键不能执行的位移：当前{(x,y)}，目标{list(point)}，倍率{rate}'
                        expected=np.array(sample)
                    else:
                        selected=int(original);point[0]=x;point[1]=y;expected=None
                    stream.sendall(struct.pack('<H',selected))
                    positions.append([x,y]);states.append(int(state));commands.append(selected);contexts.append([int(sid),int(flags)])
                    f.write(f'{len(positions)-1}\t{int(tick)}\t{x:.8f}\t{y:.8f}\t{int(state)}\t{int(original)}\t{selected}\t{point[0]:.8f}\t{point[1]:.8f}\t{error:.8f}\t{int(sid)}\t{int(flags)}\t{rate:.8f}\n');f.flush()
                    if len(positions)%120==0:print(a.key,a.mode,'frame',len(positions),'state',int(state),'位置',round(x,2),round(y,2),'反馈误差',round(error,6),flush=True)
            code=process.wait(timeout=90);assert code==0,f'原版实验退出码{code}，见launcher.log'
            terminal=json.loads((a.out/'native/native-range-complete.json').read_text())
            full_window=len(positions)==spec['last']-spec['first']+1
            attack_finished=terminal['termination'] in ['observed_attack_ended','observed_target_defeated']
            assert full_window or a.mode=='solver' and attack_finished and terminal['last_control_counter']==spec['first']+len(positions)-1,'原版选段未完整运行，不能当完整结果'
            if lib:lib.refuge_finish(str(a.out/'solver').encode())
            trace_rows=list(csv.DictReader((a.out/'native/native-replay.tsv').open(),delimiter='\t'))
            actual_inputs={(int(r['stage']),int(r['counter'])):int(r['input']) for r in trace_rows}
            input_mismatches=[i for i in range(1,len(commands)) if actual_inputs[spec['stage'],spec['first']+i]!=commands[i-1]]
            assert not input_mismatches,f'原版没有逐帧执行回传按键：{input_mismatches[:5]}'
            initial_condition=None
            if initial_position:
                initial_condition=json.loads((a.out/'native/native-initial-condition.json').read_text())
                assert initial_condition['applied_once'] and initial_condition['counter']==spec['first']
                expected_initial=[initial_condition['after_x100']/100,224-initial_condition['after_y100']/100]
                assert np.max(np.abs(np.array(positions[0])-expected_initial))<1e-4
            result=dict(kind='original_th10_live_solver_inputs' if lib else 'original_th10_replay_input_mirror',mode=a.mode,case=spec,
                        source_first=source_first,opening_replay_frames=spec['first']-source_first,setup_area=a.setup_area or '接管时实际位置；不强制整位',
                        initial_position=initial_position,initial_condition=initial_condition,
                        frames=len(positions),movement=movement_summary(np.array(positions)),states={s:states.count(s) for s in set(states)},
                        native_dead_frames=sum(s in [2,4] for s in states),maximum_input_feedback_error=max(feedback,default=0),
                        attack_finished=attack_finished,
                        termination=terminal,complete_requested_window=full_window,contexts=sorted(set(map(tuple,contexts))),native_input_mismatches=len(input_mismatches),
                        future_trajectory_input=False,acceleration_assumed=0,replay_sha256=replay_hash,
                        kernel_sha256=kernel_hash if lib else None,library_sha256=hashlib.sha256(library.read_bytes()).hexdigest() if lib else None,
                        note=('显式初始位置仅设置一次；' if initial_position else '')+'随后只更改下一帧的解压按键；自机位置、发弹、自机狙、碰撞和伤害均由原版实际更新。')
            assert hashlib.sha256(a.replay.read_bytes()).hexdigest()==replay_hash,'源录像被改变'
            if a.mode=='mirror':
                trace={(int(r['stage']),int(r['counter'])):(int(r['x100'])/100,224-int(r['y100'])/100) for r in csv.DictReader((Path(spec['reference'])/'native-replay.tsv').open(),delimiter='\t')}
                result['mirror_trace_max_error']=max(np.linalg.norm(np.array(v)-trace[spec['stage'],spec['first']+i]) for i,v in enumerate(positions))
                assert result['mirror_trace_max_error']<1e-4,'原样回传输入却改变了原版位置'
                original={(int(r['stage']),int(r['counter'])):(int(r['x100']),int(r['y100'])) for r in csv.DictReader((Path(spec['reference'])/'native-replay.tsv').open(),delimiter='\t')}
                control=list(csv.DictReader((a.out/'native/native-control.tsv').open(),delimiter='\t'))
                assert len(control)==len(positions)
                assert all((int(r['x100']),int(r['y100']))==original[int(r['stage']),int(r['counter'])] for r in control),'原样输入改变了原版整数坐标'
                result['mirror_native_integer_positions_equal']=True
            (a.out/'live-result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
            print(a.key,a.mode,'完整运行',len(positions),'死亡帧',result['native_dead_frames'],'反馈误差',result['maximum_input_feedback_error'],flush=True)
        except BaseException as error:
            (a.out/'INCOMPLETE.json').write_text(json.dumps(dict(case=spec,mode=a.mode,error_type=type(error).__name__,
                error=str(error),received_frames=len(locals().get('positions',[])),complete=False),ensure_ascii=False,indent=2)+'\n')
            raise
        finally:
            server.close()
            if process.poll() is None:process.terminate();process.wait(timeout=10)


if __name__=='__main__':main()
