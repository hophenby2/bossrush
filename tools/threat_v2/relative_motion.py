"""在已选路线处评估相对速度，保留绝对速度旧口径作为消融对照。"""
import argparse,ctypes,hashlib,json,subprocess
from concurrent.futures import ProcessPoolExecutor,as_completed
from dataclasses import asdict
from pathlib import Path
import numpy as np
from complete_model import HERE,CompleteParameters,load_complete,summary
from reachability import filter_unreachable

POLICIES=['fixed_centre','centre_micro','sparse_route']


def relative_cadence(nearest_velocity,player_velocity,margin,reach=16,normals=None):
    relative=np.asarray(nearest_velocity)-np.asarray(player_velocity)
    speed=np.linalg.norm(relative,axis=-1)
    if normals is not None:
        normal=np.asarray(normals);laser=np.linalg.norm(normal,axis=-1)>.5
        speed=np.where(laser,np.abs(np.sum(relative*normal,axis=-1)),speed)
    return np.where(np.asarray(margin)<reach,(speed/4)**2,0.)


def process(base,key,scores,library,out,stamp,selection=None,selection_hash=None):
    meta,states,frames,born=load_complete(base,key)
    old=json.loads((scores/f'{key}.json').read_text());arrays=np.load(scores/f'{key}.npz')
    p=CompleteParameters(**(selection or old['parameters']));x=arrays['x'].astype(float);begin=old['active_from']
    frames,audit,_=filter_unreachable(frames,library,p)
    assert audit==old['reachability'],'相对速度与场计算必须采用相同的可达性筛选'
    assert all(getattr(p,k)==v for k,v in old['parameters'].items() if k not in {'reading_span','kinetic_weight','sustained_window'}), '场或规划参数变化后必须重算路线'
    routes=np.stack([arrays[name+'_route'] for name in POLICIES],axis=1)
    dt=np.r_[1,np.diff(states[:,11])];motion=np.zeros((*routes.shape,2));motion[:,:,0]=np.vstack([np.zeros((1,3)),np.diff(routes,axis=0)])/dt[:,None]
    f=np.ctypeslib.ndpointer(dtype=np.float32,flags='C_CONTIGUOUS');d=np.ctypeslib.ndpointer(dtype=np.float64,flags='C_CONTIGUOUS')
    lib=ctypes.CDLL(str(library));lib.complete_nearest_velocity.argtypes=[f,f,f,ctypes.c_int,d,ctypes.c_int,ctypes.c_double,ctypes.c_double,d]
    measured=np.empty((len(frames),3,5),dtype=np.float64)
    for t,(rows,previous,elapsed) in enumerate(frames):
        lib.complete_nearest_velocity(rows,previous,elapsed,len(rows),np.ascontiguousarray(routes[t],dtype=np.float64),3,p.y,p.player_radius,measured[t])
    result={'key':key,'spec':meta['spec'],'parameters':asdict(p),'frames':len(frames),'active_from':begin,
        'absolute_baseline':old['policies'],'reachability':audit,'policies':{},'sensitivity':{},'motion_code_sha256':stamp,
        'frozen_parameters_sha256':selection_hash,
        'source_score_sha256':hashlib.sha256((scores/f'{key}.json').read_bytes()).hexdigest()}
    archive={'routes':routes,'nearest_margin':measured[:,:,0],'nearest_velocity':measured[:,:,1:3],'surface_normals':measured[:,:,3:5],'player_velocity':motion,'times':states[:,11]}
    for j,name in enumerate(POLICIES):
        index=np.rint((routes[:,j]-x[0])/p.x_step).astype(int);take=(np.arange(len(frames)),index)
        values=np.column_stack([arrays[k][take] for k in ['flow','margin','overlap','cadence','reading']]+[np.zeros(len(frames))]).astype(float)
        width=arrays['gap'][take].astype(float)
        relative=relative_cadence(measured[:,j,1:3],motion[:,j],measured[:,j,0],p.kinetic_range,measured[:,j,3:5])
        values[:,3]=relative;archive[name+'_relative_cadence']=relative
        metric=summary(values[begin:],width[begin:],p)
        metric['moving_neighbours_mean']=old['policies'][name]['moving_neighbours_mean']
        metric['movement_per_second']=old['policies'][name]['movement_per_second']
        changes=np.abs(np.diff(motion[:,j,0]))>1e-6
        metric['command_changes_per_second']=float(changes[begin:].sum()/(len(values)-begin)*60)
        result['policies'][name]=metric;result['sensitivity'][name]=[]
        for span in [14,28,40,56,84]:
            for weight in [.5,1,1.5,2,3]:
                trial=CompleteParameters(**{**asdict(p),'reading_span':span,'kinetic_weight':weight})
                result['sensitivity'][name].append({'reading_span':span,'kinetic_weight':weight,**summary(values[begin:],width[begin:],trial)})
    out.mkdir(parents=True,exist_ok=True)
    np.savez_compressed(out/f'{key}.npz',**{k:v.astype(np.float32) for k,v in archive.items()})
    (out/f'{key}.json').write_text(json.dumps(result,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
    return result


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--run-dir',type=Path,required=True);p.add_argument('--scores',type=Path,required=True)
    p.add_argument('--output-dir',type=Path,required=True);p.add_argument('--workers',type=int,default=3)
    p.add_argument('--parameters',type=Path,help='冻结配置；本入口仅允许更改合分参数');a=p.parse_args()
    selected=json.loads(a.parameters.read_text())['parameters'] if a.parameters else None
    selection_hash=hashlib.sha256(a.parameters.read_bytes()).hexdigest() if a.parameters else None
    a.output_dir.mkdir(parents=True,exist_ok=True);library=a.output_dir/'motion.dylib'
    subprocess.run(['clang++','-O3','-ffp-contract=off','-std=c++17','-dynamiclib',str(HERE/'complete_motion.cpp'),str(HERE/'reachability.cpp'),'-o',str(library)],check=True)
    stamp=hashlib.sha256(b''.join((HERE/name).read_bytes() for name in ['complete_motion.cpp','relative_motion.py','complete_kernel.cpp','reachability.py','reachability.cpp','complete_model.py'])).hexdigest()
    rows=[]
    with ProcessPoolExecutor(max_workers=a.workers) as pool:
        futures={}
        for path in a.scores.glob('*.json'):
            if not path.stem.isdecimal():continue
            target=a.output_dir/path.name
            if target.exists():
                old=json.loads(target.read_text())
                if old.get('motion_code_sha256')==stamp and old.get('source_score_sha256')==hashlib.sha256(path.read_bytes()).hexdigest() and old.get('frozen_parameters_sha256')==selection_hash:
                    rows.append(old);continue
            futures[pool.submit(process,a.run_dir,int(path.stem),a.scores,library,a.output_dir,stamp,selected,selection_hash)]=path.stem
        for future in as_completed(futures):
            r=future.result();rows.append(r);print('相对运动',r['key'],{k:round(v['sustained_p90'],2) for k,v in r['policies'].items()},flush=True)
    (a.output_dir/'summary.json').write_text(json.dumps({'rows':sorted(rows,key=lambda r:r['key'])},ensure_ascii=False,indent=2,allow_nan=False)+'\n')
if __name__=='__main__':main()
