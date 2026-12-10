"""实际按键序列在实测弹场中的前移/后移窗口；仅用于事后评分。"""
import ctypes
import gzip
import hashlib
import json
import os
from pathlib import Path
import subprocess

import numpy as np

HERE=Path(__file__).resolve().parent


def sha(path):
    with Path(path).open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()


def geometry_library(kernel,folder,level,host):
    cpp=HERE/'actual_windows.cpp'
    digest=hashlib.sha256((sha(cpp)+sha(kernel)).encode()).hexdigest()
    target=Path(folder)/f'actual-windows-{digest[:16]}.dylib'
    if not target.exists():
        temporary=target.with_name(target.stem+f'-{os.getpid()}.dylib')
        subprocess.run(['clang++','-O3','-std=c++17','-ffp-contract=off','-dynamiclib',
                        f'-DAUDIT_GEOMETRY_KERNEL="{Path(kernel).resolve()}"',str(cpp),'-lz','-o',str(temporary)],check=True)
        temporary.replace(target)
    lib=ctypes.CDLL(str(target.resolve()));ptr=ctypes.POINTER(ctypes.c_double)
    lib.actual_window_motion.argtypes=[ctypes.c_int,ctypes.c_int]
    lib.actual_window_simulate.argtypes=[ctypes.POINTER(ctypes.c_int),ptr,ctypes.c_int,ctypes.c_double,ctypes.c_double,ptr]
    lib.actual_window_frame.argtypes=[ptr,ctypes.c_int,ctypes.c_int];lib.actual_window_frame.restype=ctypes.c_void_p
    lib.actual_window_hit.argtypes=[ctypes.c_void_p]+[ctypes.c_double]*5
    lib.actual_window_delete.argtypes=[ctypes.c_void_p]
    lib.actual_window_motion(level,int(host))
    return lib,ptr


def audit(scene,route,commands,events,kernel,cache,level,first=0,native=False):
    """平移实际输入块及其后12帧真实输入，保留此前输入；不强迫落地后额外静止。"""
    scene,kernel,cache=map(Path,[scene,kernel,cache]);cache.parent.mkdir(parents=True,exist_ok=True)
    evidence=dict(schema=1,scene_sha256=sha(scene),kernel_sha256=sha(kernel),
                  auditor_sha256=sha(HERE/'actual_windows.cpp'),python_sha256=sha(__file__),
                  route_sha256=hashlib.sha256(route.tobytes()).hexdigest(),
                  commands_sha256=hashlib.sha256(commands.tobytes()).hexdigest(),
                  events_sha256=hashlib.sha256(json.dumps(events,sort_keys=True).encode()).hexdigest(),
                  level=level,first=first,native=native,margin=1.,limit=120,
                  method='shift_actual_input_block_and_12_frame_continuation_in_actual_geometry')
    if cache.exists():
        previous=json.loads(cache.read_text())
        if previous.get('evidence')==evidence:return previous
    lib,ptr=geometry_library(kernel,cache.parent,level,not native)
    frames=len(route);jobs=[];rows={};baseline=[]
    def simulate(keys,rates,p):
        keys=np.ascontiguousarray(keys,dtype='i4');rates=np.ascontiguousarray(rates,dtype='f8');out=np.empty((len(keys),2))
        lib.actual_window_simulate(keys.ctypes.data_as(ctypes.POINTER(ctypes.c_int)),rates.ctypes.data_as(ptr),len(keys),*p,out.ctypes.data_as(ptr))
        return out
    for index,event in enumerate(events):
        if not (int(event['executed']) and int(event['actual_closure'])>=0 and int(event['cause_id'])>=0):continue
        depart=int(event['depart']);arrive=min(frames-1,max(depart,int(event['arrive'])));duration=arrive-depart
        previous=int(commands[depart-1,7]) if depart else 0;origin=depart
        while origin>0 and int(commands[origin-1,7])==previous:origin-=1
        warning=int(event['warning']);visible=int(event['actual_closure'])-warning if warning>=0 else int(event['decision'])
        earliest=max(origin,visible+12,0)
        early_limit=max(0,min(120,depart-earliest));late_limit=max(0,min(120,frames-1-depart-duration))
        keys=commands[depart:min(frames-1,arrive+12),7].astype('i4')
        rows[str(index)]=dict(early=0,late=0,early_limit=early_limit,late_limit=late_limit,
                             actual_cause_visible=visible,previous_input=previous,
                             continuation_frames=len(keys)-duration,right_censored=late_limit<120)
        for shift in [0]+list(range(-1,-early_limit-1,-1))+list(range(1,late_limit+1)):
            start=depart+shift;prefix=max(0,shift)
            begin=depart if shift>0 else start
            actual_keys=np.r_[np.full(prefix,previous,dtype='i4'),keys][:frames-1-begin]
            path=simulate(actual_keys,commands[begin:begin+len(actual_keys),8],route[begin,1:3])
            if shift==0:
                error=float(np.max(np.abs(path-route[begin+1:begin+1+len(path),1:3]),initial=0))
                assert error<1e-4,f'实际输入重放不一致：事件{index}，误差{error}'
            jobs.append(dict(event=index,shift=shift,begin=begin,old=route[begin,1:3].copy(),path=path,safe=True))
    waiting=sorted(jobs,key=lambda j:j['begin']);active=[];cursor=0;identities={};seen=0
    opener=gzip.open if scene.suffix=='.gz' else open
    with opener(scene,'rb') as stream:
        while header:=stream.read(32):
            assert len(header)==32
            h=np.frombuffer(header,dtype='<f8');count=int(h[3]);data=stream.read(count*160);assert len(data)==count*160
            tick=int(h[0])-first
            if tick<0:continue
            if tick>=frames:break
            seen+=1
            while cursor<len(waiting) and waiting[cursor]['begin']<tick:
                active.append(waiting[cursor]);cursor+=1
            active=[j for j in active if j['safe'] and tick<=j['begin']+len(j['path'])]
            if not active:continue
            bodies=np.frombuffer(data,dtype='<f8').reshape(-1,20)
            if native:
                import sys
                sys.path.insert(0,str(HERE.parents[0]/'native_replay'))
                from align_refuge import canonical_rows
                bodies=canonical_rows(bodies,10,identities,tick)
            frame=lib.actual_window_frame(bodies.ctypes.data_as(ptr),len(bodies),level)
            try:
                for job in active:
                    at=tick-job['begin']-1;q=job['path'][at];old=job['old'] if at==0 else job['path'][at-1]
                    if lib.actual_window_hit(frame,*q,*old,1.):job['safe']=False
            finally:lib.actual_window_delete(frame)
    assert seen==frames,('实际弹场缺帧',seen,frames)
    for index,row in rows.items():
        selected=[j for j in jobs if j['event']==int(index)]
        original=next(j for j in selected if j['shift']==0)
        assert original['safe'],f'实际已执行路径在复核弹场中碰撞：事件{index}'
        status={j['shift']:j['safe'] for j in selected}
        for direction,field,limit in [(-1,'early',row['early_limit']),(1,'late',row['late_limit'])]:
            for delta in range(1,limit+1):
                if not status[direction*delta]:break
                row[field]=delta
        baseline.append(dict(event=int(index),input_replay_equal=True,actual_path_clear=True))
    result=dict(evidence=evidence,events=rows,baseline=baseline,frames=frames,passed=True)
    temporary=cache.with_name(cache.name+f'.{os.getpid()}.tmp');temporary.write_text(json.dumps(result,indent=2)+'\n');temporary.replace(cache)
    return result
