"""整张卡的活跃轨迹证明：从不接触控制器横线的分部不参与任何评分分量。"""
import ctypes,hashlib
import numpy as np


def filter_unreachable(frames,library,p,xmin=-184.,xmax=184.):
    lib=ctypes.CDLL(str(library))
    f=np.ctypeslib.ndpointer(dtype=np.float32,flags='C_CONTIGUOUS')
    d=np.ctypeslib.ndpointer(dtype=np.float64,flags='C_CONTIGUOUS')
    lib.complete_reachability.argtypes=[f,f,f,ctypes.c_int,*([ctypes.c_double]*4),d]
    lib.complete_reachability.restype=None
    maximum=max((int(frame[0][:,1].max()) for frame in frames if len(frame[0])),default=0)
    count=(maximum+1)*16
    minimum=np.full((count,2),np.inf);records=np.zeros(count,dtype=np.int64)
    shapes=np.zeros(count,dtype=np.int32);roles=np.zeros(count,dtype=np.int32)
    for rows,old,elapsed in frames:
        slots=rows[:,1].astype(int)*16+rows[:,2].astype(int)
        out=np.empty((len(rows),2),dtype=np.float64)
        lib.complete_reachability(rows,old,elapsed,len(rows),xmin,xmax,p.y,p.player_radius,out)
        np.minimum.at(minimum,slots,out);np.add.at(records,slots,1)
        np.bitwise_or.at(shapes,slots,1<<rows[:,3].astype(int));np.bitwise_or.at(roles,slots,1<<rows[:,12].astype(int))
    present=records>0;keep=minimum[:,1]<=1e-6;removed=present&~keep
    filtered=[]
    for rows,old,elapsed in frames:
        selected=keep[rows[:,1].astype(int)*16+rows[:,2].astype(int)]
        filtered.append(tuple(np.ascontiguousarray(a[selected]) for a in (rows,old,elapsed)))
    parents=np.flatnonzero(present)//16;remaining=np.flatnonzero(present&keep)//16
    dropped=set(parents)-set(remaining)
    audit={'method':'complete-active-lifecycle-intersection-with-controller-line',
        'domain':{'xmin':xmin,'xmax':xmax,'y':p.y,'player_radius':p.player_radius},
        'sweep':'圆平移胶囊；同角框/光束取相邻多边形凸包；转动或换形状取外接圆保守覆盖',
        'active_parts':int(present.sum()),'removed_parts':int(removed.sum()),'active_objects':len(set(parents)),
        'removed_objects':len(dropped),'active_records':int(records.sum()),'removed_records':int(records[removed].sum()),
        'removed_slots_sha256':hashlib.sha256(np.flatnonzero(removed).astype('<i8').tobytes()).hexdigest(),
        'minimum_removed_sampled_clearance':float(minimum[removed,0].min()) if removed.any() else None,
        'minimum_removed_swept_clearance':float(minimum[removed,1].min()) if removed.any() else None,
        'by_shape':{str(s):{'parts':int(np.count_nonzero(present&(shapes&(1<<s)!=0))),
                          'removed_parts':int(np.count_nonzero(removed&(shapes&(1<<s)!=0)))} for s in [0,2,3]}}
    details=[{'object':int(s//16),'part':int(s%16),'records':int(records[s]),'shape_bits':int(shapes[s]),
              'role_bits':int(roles[s]),'minimum_sampled_clearance':float(minimum[s,0]),'minimum_swept_clearance':float(minimum[s,1])}
             for s in np.flatnonzero(removed)]
    return filtered,audit,details
