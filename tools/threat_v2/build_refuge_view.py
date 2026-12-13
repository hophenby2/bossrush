#!/usr/bin/env python3
"""把完整原生记录压缩成逐帧查看数据；只近似显示坐标，不改判定或路线。"""
import argparse
import base64
from collections import Counter
import gzip
import io
import json
from pathlib import Path
import pickle
import struct
import subprocess

import numpy as np
from PIL import Image

ROOT=Path(__file__).resolve().parents[2]
FIELDS=[4,5,8,6,7,14,15]
TOL=.015
NAMES={2900043:('honest-man-refuge','灭罪「正直者之死」'),3300015:('musou-fuujin-refuge','「无双风神」'),3300001:('shintoku-refuge','「风神之神德」')}


def fit(points):
    a=np.asarray(points,dtype=np.float64);a[:,3]=np.rad2deg(np.unwrap(np.deg2rad(a[:,3])))
    result=[];worst=0.
    def recurse(lo,hi):
        nonlocal worst
        t=a[lo:hi+1,0];v=a[lo:hi+1,1:];span=t[-1]-t[0]
        if not span:
            result.append([int(t[0]),int(t[-1]),*np.round(v[0],5).tolist(),*np.round(v[-1],5).tolist()]);return
        u=(t-t[0])/span
        pred=v[0]+u[:,None]*(v[-1]-v[0]);err=np.max(np.abs(pred-v),axis=1)
        mode=0;mid=(hi+lo)//2
        if np.max(err)>TOL and hi-lo>1:
            m=(a[mid,0]-t[0])/span
            curve=(a[mid,1:]-v[0]-(v[-1]-v[0])*m)/(m*(m-1))
            pred+=u[:,None]*(u-1)[:,None]*curve
            err=np.max(np.abs(pred-v),axis=1);mode=1
        if np.max(err)<=TOL or hi-lo<=2:
            worst=max(worst,float(np.max(err)))
            if mode:
                result.append([int(t[0]),int(a[mid,0]),int(t[-1]),*np.round(v[0],5).tolist(),*np.round(a[mid,1:],5).tolist(),*np.round(v[-1],5).tolist()])
            else:result.append([int(t[0]),int(t[-1]),*np.round(v[0],5).tolist(),*np.round(v[-1],5).tolist()])
        else:
            split=lo+int(np.argmax(err));split=max(lo+1,min(hi-1,split));recurse(lo,split);recurse(split,hi)
    recurse(0,len(a)-1)
    return result,worst


def scene(path):
    cache=path.with_suffix('.tracks.pickle')
    if cache.exists():return pickle.loads(cache.read_bytes())
    alive={};tracks=[];stats=Counter();worst=0.;count=0
    def flush(key):
        nonlocal worst
        meta,points=alive.pop(key);segments,error=fit(points);worst=max(worst,error)
        tracks.append([*meta,segments])
    with gzip.open(path,'rb') as f:
        while h:=f.read(32):
            tick,px,py,n=struct.unpack('<4d',h);tick=int(tick);n=int(n)
            rows=np.frombuffer(f.read(n*160),dtype='<f8').reshape(-1,20)
            # 同一物体一帧可能参与多次判定，只保留最后一次用于显示。
            last={(int(r[1]),int(r[2])):r for r in rows}
            for key in list(alive):
                if key not in last:flush(key)
            for key,r in last.items():
                meta=[int(r[1]),int(r[2]),int(r[3]),int(r[10]),int(r[11]),int(r[12]),round(float(r[17]),5)]
                stats[(meta[2],meta[3],meta[4],meta[5])]+=1
                if key in alive and alive[key][0]!=meta:flush(key)
                if key not in alive:alive[key]=(meta,[])
                alive[key][1].append([tick,*r[FIELDS].tolist()]);count+=1
    for key in list(alive):flush(key)
    answer=(tracks,worst,dict(stats),count);cache.write_bytes(pickle.dumps(answer));return answer


def masks(path):
    headers=[];out=bytearray();prev=[np.zeros((137,145),dtype=np.uint8),np.zeros((137,145),dtype=np.uint8)];old=None
    def vi(n):
        n=int(n)
        while n>=128:out.append((n&127)|128);n>>=7
        out.append(n)
    with gzip.open(path,'rb') as f:
        while h:=f.read(112):
            header=list(struct.unpack('<14d',h));header=[round(v,5) for v in header]
            headers.append(header)
            for k in range(2):
                bits=f.read(2484);assert len(bits)==2484
                a=np.unpackbits(np.frombuffer(bits,dtype=np.uint8),bitorder='little')[:19865].reshape(137,145);shift=np.zeros_like(a)
                if old is not None:
                    dx=round((old[10]-header[10])*2);dy=round((old[11]-header[11])*2)
                    if abs(dx)<145 and abs(dy)<137:
                        shift[max(0,dy):min(137,137+dy),max(0,dx):min(145,145+dx)]=prev[k][max(0,-dy):min(137,137-dy),max(0,-dx):min(145,145-dx)]
                changes=np.flatnonzero(np.diff(np.r_[0,(a^shift).reshape(-1),0].astype(np.int8)));vi(len(changes)//2);end_before=0
                for start,end in zip(changes[::2],changes[1::2]):vi(start-end_before);vi(end-start);end_before=end
                prev[k]=a
            old=header
    return dict(codec='xor-rle',headers=headers,bytes=base64.b64encode(out).decode())


def laser_display(key):
    # th35.lua 的 BossCard3 发射宽 32 的移动激光。记录只含居中的 80% 判定段。
    # 保留判定坐标和宽度，绘制时围绕判定段中点还原整条贴图。
    return dict(width=32, lengthScale=1 / .8) if key==3300015 else None


def assets(key):
    game=8 if key==2900043 else 10
    # 无双风神的弹和激光共用 3 号弹型，原色号分别为 10 和 2，ANM 脚本基址为 96。
    specs={2900043:[(7,2,6,14,16),(3,112,2,16,16),('laser',10,6,16,14)],
           3300015:[(11,106,0,16,14),('laser',98,0,16,14)],
           3300001:[(c+1,144+c,0,14,16) for c in [2,4,6,9,10,8]]}[key]
    result={}
    for color,script,add,w,h in specs:
        archive='etama' if game==8 else 'bullet'
        code=f'''local a=dofile("mod/GAME/original/{game}/{archive}.lua");local armed={str(game==8).lower()};for _,op in ipairs(a.scripts[{script}])do if op[2]==64 then armed=op[3]==2 end;if op[2]==3 and armed then print(unpack(a.sprites[op[3]+{add}]));break end end'''
        row=subprocess.check_output(['luajit','-e',code],cwd=ROOT,text=True).split();tex,x,y,sw,sh=map(int,row)
        file=ROOT/f'Resources/Original/{game}/{archive}_{tex}.png'
        image=Image.open(file).crop((x,y,x+sw,y+sh));buf=io.BytesIO();image.save(buf,format='PNG')
        result[str(color)]=[w,h,'data:image/png;base64,'+base64.b64encode(buf.getvalue()).decode()]
    return result


def pack(value):
    body=base64.b64decode(value['bodies']['bytes']);grid=base64.b64decode(value['grids']['bytes'])
    header=dict(value,bodies=dict(prototypes=value['bodies']['prototypes'],length=len(body)),grids=dict(codec='xor-rle',headers=value['grids']['headers'],length=len(grid)))
    raw=json.dumps(header,separators=(',',':'),ensure_ascii=False,allow_nan=False).encode()
    return base64.b64encode(gzip.compress(struct.pack('<I',len(raw))+raw+body+grid,compresslevel=9,mtime=0)).decode()


def compact_tracks(tracks):
    """普通弹只需要实际二维轨迹；不把碰撞辅助速度重复存入每段。"""
    out=io.BytesIO();lasers=[];error=0.;prototypes=[];previous_id=previous_tick=previous_x=previous_y=0
    ordered=sorted((t for t in tracks if t[2]!=3 and not(t[5]==2 and not t[4])),key=lambda t:(t[0],t[1],t[-1][0][0]))
    bodies=[];prefixes={}
    for track in ordered:
        if bodies:
            old=bodies[-1]
            end=old[-1][-1][1] if len(old[-1][-1])==16 else old[-1][-1][2]
            if old[4]==0 and track[4]==1 and old[:4]==track[:4] and old[5:7]==track[5:7] and end+1==track[-1][0][0]:
                merged=[*track[:7],old[-1]+track[-1]];bodies[-1]=merged
                prefixes[(merged[0],merged[1],merged[-1][0][0])]=track[-1][0][0]-old[-1][0][0]
                continue
        bodies.append(track)
    def varint(n,signed=False):
        n=int(n);n=(2*n if n>=0 else -2*n-1) if signed else n
        while n>=128:out.write(bytes([(n&127)|128]));n>>=7
        out.write(bytes([n]))
    for track in tracks:
        if track[2]==3:lasers.append(track)
    varint(len(bodies))
    for track in bodies:
        points={};a=b=None
        for s in track[-1]:
            if len(s)==16:
                knots=[(s[0],s[2:9]),(s[1],s[9:16])]
            else:
                assert len(s)==24
                knots=[(s[0],s[3:10]),(s[1],s[10:17]),(s[2],s[17:24])]
            for t,v in knots:
                if a is None:a,b=v[3:5]
                assert abs(a-v[3])<1e-4 and abs(b-v[4])<1e-4
                points[t]=v[:2]
            if len(s)==16 and s[1]>s[0]:
                for u in [.25,.5,.75]:
                    points[s[0]+(s[1]-s[0])*u]=[s[2+j]+(s[9+j]-s[2+j])*u for j in range(2)]
        # 原压缩段的内部极值也参与核对，避免只在端点相合。
        for s in track[-1]:
            if len(s)==24:
                t0,tm,t1=s[:3];v0=np.array(s[3:5]);vm=np.array(s[10:12]);v1=np.array(s[17:19])
                if t1>t0:
                    m=(tm-t0)/(t1-t0);curve=(vm-v0-(v1-v0)*m)/(m*(m-1))
                    for t in range(t0,t1+1):
                        u=(t-t0)/(t1-t0);points[t]=(v0+(v1-v0)*u+curve*u*(u-1)).tolist()
        seq=np.array([[t,*v] for t,v in sorted(points.items())]);segments=[]
        def candidate(t0,t1):
            subset=seq[(seq[:,0]>=t0)&(seq[:,0]<=t1)];ts=subset[:,0];v0,v1=subset[0,1:],subset[-1,1:]
            if t0==t1:return [0,int(t0),int(t0),int(t1),*v0,*v1],0.
            u=(ts-t0)/(t1-t0);pred=v0+u[:,None]*(v1-v0);err=float(np.max(np.abs(pred-subset[:,1:])))
            if err<=.03:return [0,int(t0),int(t0),int(t1),*v0,*v1],err
            mid=int(np.argmin(np.abs(ts-(t0+t1)/2)));tm=ts[mid];m=(tm-t0)/(t1-t0)
            if m<=0 or m>=1:return None,err
            curve=(subset[mid,1:]-v0-(v1-v0)*m)/(m*(m-1));pred+=u[:,None]*(u-1)[:,None]*curve
            err=float(np.max(np.abs(pred-subset[:,1:])))
            return [1,int(t0),float(tm),int(t1),*v0,*subset[mid,1:],*v1],err
        start=track[-1][0][0];best=None;best_error=0.
        for source_segment in track[-1]:
            end=source_segment[1] if len(source_segment)==16 else source_segment[2]
            value,err=candidate(start,end)
            if value is not None and err<=.03:
                best=value;best_error=err
            else:
                if best is not None:segments.append(best);error=max(error,best_error)
                start=source_segment[0];best,best_error=candidate(start,end)
                assert best is not None and best_error<=.031
        if best is not None:segments.append(best);error=max(error,best_error)
        proto=[*track[1:6],a,b]
        if proto not in prototypes:prototypes.append(proto)
        tick=segments[0][1]
        varint(track[0]-previous_id,True);previous_id=track[0]
        varint(tick-previous_tick,True);previous_tick=tick
        varint(prototypes.index(proto));varint(prefixes.get((track[0],track[1],tick),0))
        # 从实际轨迹识别“直行—匀加速—直行”。共享一条轴，避免重复保存二维端点。
        program=None;curves=[s for s in track[-1] if len(s)==24 and s[2]-s[0]>=20]
        if curves and track[5]==0:
            q=max(curves,key=lambda s:s[2]-s[0]);begin,finish=q[0],q[2];span=finish-begin
            direction=seq[-1,1:]-seq[0,1:];distance=np.linalg.norm(direction)
            if distance>.1:
                angle=round(np.arctan2(direction[1],direction[0])/(2*np.pi)*65536)%65536
                unit=np.array([np.cos(angle/65536*2*np.pi),np.sin(angle/65536*2*np.pi)])
                base=np.rint(seq[0,1:]*32)/32;ts=seq[:,0];n=np.maximum(0,ts-begin);u=np.minimum(n,span)
                matrix=np.column_stack((ts-tick,u,.5*u*u,np.maximum(0,n-span)))
                scalar=(seq[:,1:]-base)@unit;params=np.linalg.lstsq(matrix,scalar,rcond=None)[0]
                quant=np.rint(params*np.array([1e4,1e4,1e6,1e4])).astype(np.int64);params=quant/np.array([1e4,1e4,1e6,1e4])
                err=float(np.max(np.abs(base+(matrix@params)[:,None]*unit-seq[:,1:])))
                if err<=.075:program=(begin,span,int(seq[-1,0]),angle,quant,base);error=max(error,err)
        varint(1 if program is not None else 0)
        if program is not None:
            begin,span,end,angle,quant,base=program;varint(begin-tick);varint(span);varint(end-tick)
            coords=np.rint(base*32).astype(int);varint(coords[0]-previous_x,True);varint(coords[1]-previous_y,True);previous_x,previous_y=coords
            varint(angle)
            for q in quant:varint(q,True)
            continue
        varint(len(segments))
        for s in segments:
            varint(s[0]);varint(s[1]-tick);varint(s[3]-s[1])
            coords=np.rint(np.array(s[4:])*32).astype(np.int64).tolist()
            varint(coords[0]-previous_x,True);varint(coords[1]-previous_y,True);previous_x,previous_y=coords[:2]
            # 中点和终点均相对本段起点编码。
            if s[0]:
                varint(round(4*(s[2]-s[1])));varint(coords[2]-coords[0],True);varint(coords[3]-coords[1],True)
            varint(coords[-2]-coords[0],True);varint(coords[-1]-coords[1],True)
    return dict(prototypes=prototypes,bytes=base64.b64encode(out.getvalue()).decode()),lasers,error


def main():
    p=argparse.ArgumentParser();p.add_argument('--run-dir',required=True,type=Path);p.add_argument('--output-dir',required=True,type=Path)
    args=p.parse_args();summary=json.loads((args.run_dir/'view-summary.json').read_text());args.output_dir.mkdir(parents=True,exist_ok=True)
    template=Path(__file__).with_name('refuge_view.template.html')
    for row in summary['rows']:
        key=row['key'];slug,title=NAMES[key];tracks,error,stats,count=scene(Path(row['scene_path']))
        folder=Path(row['view_batch'])/str(row['level'])/'bossrush/User'
        route=np.loadtxt(folder/f'{key}.route.tsv',skiprows=1,ndmin=2)
        commands=np.loadtxt(folder/f'{key}.commands.tsv',skiprows=1,ndmin=2)
        grids=masks(Path(row['grid_path']))
        bodies,lasers,extra=compact_tracks(tracks)
        data=dict(key=key,title=title,bodyCodec=2,bodies=bodies,lasers=lasers,grids=grids,route=np.round(route,5).tolist(),commands=np.round(commands,5).tolist(),
                  sprites=assets(key),laserDisplay=laser_display(key),error=error+extra+1/32,score=row['score'],events=row['confirmed_switches'],
                  defaultFrame={2900043:900,3300015:500,3300001:2500}[key],seed=json.loads((Path(summary['base_run'])/'plan.json').read_text())['seed_base'])
        payload=pack(data);print(key,'tracks',len(tracks),'samples',count,'error',error,'stats',stats,'payload',len(payload),flush=True)
        (args.run_dir/f'{key}.display.json.gz').write_bytes(gzip.compress(json.dumps(data,separators=(',',':'),ensure_ascii=False).encode(),compresslevel=9,mtime=0))
        if template.exists():
            html=template.read_text().replace('__ROOT__',slug).replace('__TITLE__',title).replace('__PAYLOAD__',payload)
            target=args.output_dir/f'{slug}.html';target.write_text(html);assert target.stat().st_size<1024*1024,(key,target.stat().st_size)


if __name__=='__main__':main()
