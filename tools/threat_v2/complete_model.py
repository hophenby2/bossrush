"""读取schema4完整轨迹；限定已验证的0/2/3几何。拒绝把其余形状圆化送入调参。"""
from dataclasses import dataclass, asdict
from pathlib import Path
import ctypes
import gzip
import hashlib
import json
import subprocess
import numpy as np
from model import BARRIER
from reachability import filter_unreachable

HERE=Path(__file__).resolve().parent

@dataclass(frozen=True)
class CompleteParameters:
    player_radius: float=.75
    y: float=-176
    x_step: float=1
    speed: float=4
    horizon: int=120
    reaction: int=12
    decision: int=12
    comfort: float=3
    timing_error: float=3
    reading_span: float=28
    kinetic_range: float=16
    kinetic_weight: float=1.5
    precision_span: float=12
    sustained_window: int=120

class Kernel:
    def __init__(self, library):
        self.lib=ctypes.CDLL(str(library))
        f=np.ctypeslib.ndpointer(dtype=np.float32,flags='C_CONTIGUOUS')
        d=np.ctypeslib.ndpointer(dtype=np.float64,flags='C_CONTIGUOUS')
        self.lib.complete_field.argtypes=[f,f,f,ctypes.c_int,d,ctypes.c_int,*([ctypes.c_double]*5),d]
        self.lib.complete_field.restype=None
        self.lib.complete_distance.argtypes=[f,*([ctypes.c_double]*3)]
        self.lib.complete_distance.restype=ctypes.c_double
        integers=np.ctypeslib.ndpointer(dtype=np.int32,flags='C_CONTIGUOUS')
        self.lib.threat_path_dp.argtypes=[d,ctypes.c_int,ctypes.c_int,ctypes.c_int,ctypes.c_int,ctypes.c_double,integers]
        self.lib.threat_path_dp.restype=None
    def path(self,cost,start,shift):
        values=np.ascontiguousarray(cost,dtype=np.float64);out=np.empty(len(values),dtype=np.int32)
        self.lib.threat_path_dp(values,len(values),values.shape[1],start,shift,.005,out)
        return out
    def field(self, frame, x, p, cutoff=None, born=None):
        rows,previous,elapsed=frame
        if cutoff is not None:
            keep=born[rows[:,1].astype(int)]<=cutoff
            # 预测成本只读F/O及余量的正负与零点；远处正余量的具体数值不参与。
            # 对圆/框使用保守外接半径，只去掉不可能贡献F、U、K或碰撞边界的行。
            duration=np.maximum(elapsed,1e-9)
            speed=np.hypot(rows[:,4]-previous[:,4],rows[:,5]-previous[:,5])/duration
            speed=np.where(elapsed>0,speed,0)
            bound=np.where(rows[:,3]==0,np.abs(rows[:,6]),np.hypot(rows[:,6],rows[:,7]))+p.player_radius
            reach=np.maximum(3*(p.comfort+speed*p.timing_error),32)+bound
            keep&=(np.abs(rows[:,5]-p.y)<=reach)|(rows[:,3]==3)
            rows,previous,elapsed=rows[keep],previous[keep],elapsed[keep]
        out=np.empty((len(x),6),dtype=np.float64)
        self.lib.complete_field(np.ascontiguousarray(rows),np.ascontiguousarray(previous),np.ascontiguousarray(elapsed),len(rows),
            np.ascontiguousarray(x,dtype=np.float64),len(x),p.y,p.player_radius,p.comfort,p.timing_error,p.kinetic_range,out)
        return out


def build(library):
    library=Path(library);library.parent.mkdir(parents=True,exist_ok=True)
    subprocess.run(['clang++','-O3','-ffp-contract=off','-std=c++17','-dynamiclib',str(HERE/'complete_kernel.cpp'),str(HERE/'reachability.cpp'),str(HERE/'path_dp.cpp'),'-o',str(library)],check=True)
    return library


def load_complete(base,key):
    folder=Path(base)/str(key//100000)/'bossrush/User'
    meta=json.loads((folder/f'{key}.capture.json').read_text())
    assert meta['schema']==4 and meta['complete'] and meta['geometry_complete'] and meta['lifecycle_complete']
    assert meta['ended']=='card_end' and not meta['issues']
    with gzip.open(folder/f'{key}.frames.f32.gz','rb') as stream:states=np.frombuffer(stream.read(),dtype='<f4').reshape(-1,12).copy()
    with gzip.open(folder/f'{key}.geometry.f32.gz','rb') as stream:data=np.frombuffer(stream.read(),dtype='<f4').reshape(-1,20)
    assert len(data)==meta['records'] and int(states[:,1].sum(dtype=np.float64))==len(data)
    assert set(np.unique(data[data[:,11]==1,3]))<={0.,2.,3.},'本校准入口尚未覆盖该卡的真实形状，拒绝近似'
    assert np.all(np.diff(data[:,0])>=0)
    assert data[:,2].max()<16,'本入口仅验证0/2/3与最多14号历史分部'
    shape=(meta['objects']+1)*16
    previous=np.zeros((shape,20),dtype=np.float32);last=np.full(shape,-1.,dtype=np.float32)
    born=np.full(meta['objects']+1,np.inf);frames=[]
    for state in states:
        logical,tick=state[0],state[11]
        lo,hi=np.searchsorted(data[:,0],logical,side='left'),np.searchsorted(data[:,0],logical,side='right')
        rows=np.array(data[lo:hi],copy=True)
        if len(rows):
            rows=rows[np.lexsort((rows[:,2],rows[:,1]))]
            ids=rows[:,1].astype(int);indices=ids*16+rows[:,2].astype(int)
            visible=(np.abs(rows[:,4])<=224)&(np.abs(rows[:,5])<=256)
            # 已出现的激光锚点可以在屏外；其长光进入屏幕时也已可见。
            visible|=rows[:,3]==3
            np.minimum.at(born,ids[visible],tick)
            old=previous[indices].copy();dt=np.asarray(tick-last[indices],dtype=np.float32)
            new=last[indices]<0;old[new]=rows[new];dt[new]=0
            previous[indices]=rows;last[indices]=tick
            active=(rows[:,11]==1)&(rows[:,12]<3)
            rows,old,dt=rows[active],old[active],dt[active]
        else:old=np.empty((0,20),dtype=np.float32);dt=np.empty(0,dtype=np.float32)
        frames.append((np.ascontiguousarray(rows),np.ascontiguousarray(old),np.ascontiguousarray(dt)))
    return meta,states,frames,born


def connected_width(margin,x):
    """沿真实表面余量的零点插值；不把一个网格点固定算成两像素的弹隙。"""
    out=np.zeros_like(margin,dtype=float);safe=margin>0
    changes=np.flatnonzero(np.diff(np.r_[False,safe,False].astype(int)))
    for a,b in zip(changes[::2],changes[1::2]):
        left=x[0] if a==0 else x[a-1]+(x[a]-x[a-1])*(-margin[a-1])/(margin[a]-margin[a-1])
        right=x[-1] if b==len(x) else x[b-1]+(x[b]-x[b-1])*margin[b-1]/(margin[b-1]-margin[b])
        out[a:b]=right-left
    return out


def cost(field,x,p):
    width=connected_width(field[:,1],x)
    value=.7*field[:,0]+.35*field[:,2]+(p.precision_span/(width+p.precision_span))**2
    value[field[:,1]<=0]+=BARRIER
    return value


def plan(frames,born,x,p,kernel,actual,macro):
    indices=np.flatnonzero(np.abs(x)<=24) if not macro else np.arange(len(x))
    xs=x[indices];pos=int(np.argmin(np.abs(xs)));queue=[pos]*p.reaction;out=[];cache={}
    for t in range(0,len(frames),p.decision):
        n=min(p.horizon,len(frames)-t);predicted=[]
        for k in range(n):
            i=t+k
            ids=frames[i][0][:,1].astype(int)
            # 可见对象集合相同则复用；未来才出生的弹不能被规划器预知。
            mask=born[ids]<=t
            token=(i,int(np.count_nonzero(mask)))
            if token not in cache:
                f=actual[i] if np.all(mask) else kernel.field(frames[i],x,p,t,born)
                cache[token]=cost(f,x,p)[indices]
            predicted.append(cache[token])
        predicted=np.asarray(predicted)
        prefix=queue[:min(p.reaction,n)];start=prefix[-1] if prefix else pos
        tail=kernel.path(predicted[len(prefix):],start,max(1,int(p.speed/p.x_step))) if len(prefix)<n else np.empty(0,dtype=int)
        values=prefix+tail.tolist();count=min(p.decision,len(values));out.extend(indices[values[:count]])
        if count:pos=values[count-1]
        queue=values[count:count+p.reaction];queue += [pos]*(p.reaction-len(queue))
        cache={key:value for key,value in cache.items() if key[0]>=t+p.decision}
    return np.asarray(out[:len(frames)],dtype=int)


def summary(values,width,p):
    f,m,o,k,u,count=values.T
    valid=np.isfinite(u);r=1+np.minimum(np.where(valid,u,0)/p.reading_span,3)
    precision=(p.precision_span/(width+p.precision_span))**2
    a=.7*f+.35*o+precision+2*(m<=0)
    instantaneous=100*(r*a+p.kinetic_weight*k)
    old_r=1+min(float(np.mean(u[valid]))/p.reading_span,3) if valid.any() else 1
    old_aggregation=100*(old_r*float(a.mean())+p.kinetic_weight*float(k.mean()))
    window=min(len(instantaneous),p.sustained_window)
    rolling=(np.cumsum(np.r_[0.,instantaneous])[window:]-np.cumsum(np.r_[0.,instantaneous])[:-window])/window
    return {'mean_score':float(instantaneous.mean()),'sustained_p90':float(np.percentile(rolling,90)),
        'old_global_reading_aggregation':old_aggregation,'flow':float(f.mean()),'overlap':float(o.mean()),
        'precision':float(precision.mean()),'cadence':float(k.mean()),'reading_degrees':float(u[valid].mean()) if valid.any() else None,
        'reading_measured_fraction':float(valid.mean()),'reading_factor_mean':float(r.mean()),
        'collision_fraction':float(np.mean(m<=0)),'clearance_p10':float(np.percentile(m,10)),
        'gap_p10':float(np.percentile(width,10)),'moving_neighbours_mean':float(count.mean())}


def measure(base,key,library,p=CompleteParameters(),out=None,active_from=None):
    kernel=Kernel(library);meta,states,frames,born=load_complete(base,key)
    assert np.all(np.diff(states[:,11])==1),'本次标定仅含60Hz普通速度条目；不能把缓速时钟混入'
    born-=states[0,11]
    frames,audit,removed=filter_unreachable(frames,library,p)
    x=np.arange(-184,184+p.x_step/2,p.x_step,dtype=np.float64)
    actual=np.asarray([kernel.field(frame,x,p) for frame in frames])
    widths=np.asarray([connected_width(row[:,1],x) for row in actual])
    centre=int(np.argmin(abs(x)));first=np.flatnonzero(actual[:,centre,0]>.1)
    begin=(int(first[0]) if len(first) else 0) if active_from is None else int(active_from)
    result={'key':key,'spec':meta['spec'],'frames':len(states),'active_from':begin,'parameters':asdict(p),'reachability':audit,'policies':{},'sensitivity':{}}
    arrays={'x':x,'times':states[:,11],'flow':actual[:,:,0],'margin':actual[:,:,1],'overlap':actual[:,:,2],'cadence':actual[:,:,3],'reading':actual[:,:,4],'gap':widths}
    for name,macro in [('fixed_centre',None),('centre_micro',False),('sparse_route',True)]:
        route=np.full(len(states),centre,dtype=int) if macro is None else plan(frames,born,x,p,kernel,actual,macro)
        take=(np.arange(len(states)),route);values=actual[take][begin:];width=widths[take][begin:]
        result['policies'][name]=summary(values,width,p)
        result['policies'][name]['movement_per_second']=float(np.abs(np.diff(x[route])).sum()/len(route)*60)
        arrays[name+'_route']=x[route]
        result['sensitivity'][name]=[]
        for span in [14,28,40,56,84]:
            for weight in [.5,1.,1.5,2.,3.]:
                trial=CompleteParameters(**{**asdict(p),'reading_span':span,'kinetic_weight':weight})
                result['sensitivity'][name].append({'reading_span':span,'kinetic_weight':weight,**summary(values,width,trial)})
    if out is not None:
        out=Path(out);out.mkdir(parents=True,exist_ok=True)
        np.savez_compressed(out/f'{key}.npz',**{k:v.astype(np.float32) for k,v in arrays.items()})
        (out/f'{key}.reachability.json').write_text(json.dumps({'audit':audit,'removed_parts':removed},ensure_ascii=False,indent=2,allow_nan=False)+'\n')
        (out/f'{key}.json').write_text(json.dumps(result,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
    return result
