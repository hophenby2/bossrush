"""V2 等价加速：缓存相同可见子弹集合的场，C++ 执行同一动态规划。"""
from pathlib import Path
import ctypes
import subprocess
import numpy as np
import model

HERE=Path(__file__).resolve().parent


def build(target):
    target=Path(target)
    target.parent.mkdir(parents=True,exist_ok=True)
    subprocess.run(['clang++','-O3','-ffp-contract=off','-std=c++17','-dynamiclib',str(HERE/'path_dp.cpp'),'-o',str(target)],check=True)
    return target


def install(library):
    lib=ctypes.CDLL(str(library))
    array=np.ctypeslib.ndpointer(dtype=np.float64,flags='C_CONTIGUOUS')
    output=np.ctypeslib.ndpointer(dtype=np.int32,flags='C_CONTIGUOUS')
    lib.threat_path_dp.argtypes=[array,ctypes.c_int,ctypes.c_int,ctypes.c_int,ctypes.c_int,ctypes.c_double,output]
    lib.threat_path_dp.restype=None

    def path_dp(cost,start,max_shift,movement=.005):
        cost=np.ascontiguousarray(cost,dtype=np.float64)
        out=np.empty(len(cost),dtype=np.int32)
        lib.threat_path_dp(cost,len(cost),cost.shape[1],int(start),max_shift,movement,out)
        return out

    def route(frames,born,dt,x,p,macro):
        span=abs(x)<=24 if not macro else np.ones(len(x),dtype=bool)
        indices=np.flatnonzero(span);xs=x[indices];pos=int(np.argmin(abs(xs)))
        horizon=max(2,p.horizon//dt);decision=max(1,p.decision//dt);reaction=max(0,p.reaction//dt)
        # 与 profile 的垂直筛选相同；预先删掉任何 cutoff 下都不参与的行。
        reduced=[];births=[];cache=[]
        for rows in frames:
            speed=np.minimum(np.linalg.norm(rows[:,10:12],axis=1),20)
            keep=(np.abs(p.y-rows[:,3])<rows[:,5]+p.player_radius+3*(p.comfort+speed*p.timing_error))|(rows[:,7]!=0)
            rows=rows[keep]
            reduced.append(rows);births.append(np.sort(born[rows[:,1].astype(int)]));cache.append({})
        queue=[pos]*reaction;out=[]
        for t in range(0,len(frames),decision):
            n=min(horizon,len(frames)-t);cutoff=(t+1)*dt
            predicted=[]
            for k in range(n):
                i=t+k;count=int(np.searchsorted(births[i],cutoff,side='right'))
                if count not in cache[i]:cache[i][count]=model.field(reduced[i],xs,p,cutoff,born)[0]
                predicted.append(cache[i][count])
            predicted=np.stack(predicted)
            prefix=queue[:min(reaction,n)];start=prefix[-1] if prefix else pos
            tail=path_dp(predicted[len(prefix):],start,max(1,int(p.speed*dt/p.x_step))) if len(prefix)<n else np.empty(0,dtype=int)
            plan=prefix+tail.tolist();count=min(decision,len(plan));out.extend(indices[plan[:count]])
            if count:pos=plan[count-1]
            queue=plan[count:count+reaction];queue+=([pos]*(reaction-len(queue)))
        return np.asarray(out[:len(frames)],dtype=int)

    model.route=route
    model.path_dp=path_dp
