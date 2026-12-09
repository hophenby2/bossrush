#!/usr/bin/env python3
"""将原版录像的两个选段压缩为逐帧安全区查看数据；图示拟合不参与数值判定。"""
import argparse
import base64
from collections import Counter
import gzip
import io
import json
from pathlib import Path
import subprocess
import sys

import numpy as np
from PIL import Image

from safety_horizons import SEGMENTS, load_scene, analyze, ttc

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/threat_v2'))
from build_refuge_view import fit

BASES = [0,64,80,96,112,128,144,160,176,192,208,224,275,283,291,299,307,347,373,315,323,331,339,240,48,374,243]


def assets(sprites):
    out = {}
    for code in sprites:
        kind, color = divmod(code,32)
        script = BASES[kind]+color
        lua = f'''local a=dofile('mod/GAME/original/10/bullet.lua');local p=dofile('THlib/bullet/original_profiles.lua')[10][{kind}];local on=false;for _,o in ipairs(a.scripts[{script}]) do if o[2]==64 then on=o[3]==2 end;if o[2]==3 and on then print(unpack(a.sprites[o[3]]));print(p.w,p.h,p.follow and 1 or 0);break end end'''
        result = subprocess.check_output(['luajit','-e',lua],cwd=ROOT,text=True).splitlines()
        texture,x,y,w,h = map(int,result[0].split())
        dw,dh,follow = map(int,result[1].split())
        image=Image.open(ROOT/f'Resources/Original/10/bullet_{texture}.png').crop((x,y,x+w,y+h))
        b=io.BytesIO();image.save(b,format='PNG')
        out[str(code)]=[dw,dh,follow,'data:image/png;base64,'+base64.b64encode(b.getvalue()).decode()]
    return out


def tracks(frames, stage, first, last):
    active={};output=[];worst=0.;presence={}
    def flush(key):
        nonlocal worst
        meta,points=active.pop(key);segments,error=fit(points);worst=max(worst,error)
        for segment in segments:
            header=3 if len(segment)==24 else 2
            segment[header:]=[round(v*50) for v in segment[header:]]
        output.append([*meta,segments])
    for t in range(first,last+1):
        rows=frames[stage,t][1]
        for r in rows:
            key=int(r[1])
            if key not in presence:presence[key]=[key,t-first,t-first]
            presence[key][2]=t-first
        a=np.deg2rad(rows[:,8]);c=np.abs(np.cos(a));s=np.abs(np.sin(a))
        hx=c*(rows[:,6]+1)+s*(rows[:,7]+1);hy=s*(rows[:,6]+1)+c*(rows[:,7]+1)
        visible=(np.abs(rows[:,4])<=192+hx+32)&(np.abs(rows[:,5])<=224+hy+32)
        current={int(r[1]):r for r in rows[visible]}
        for key in list(active):
            if key not in current:flush(key)
        for key,r in current.items():
            meta=[key,int(r[12]),int(r[10]),int(r[11])]
            if key in active and active[key][0]!=meta:flush(key)
            if key not in active:active[key]=(meta,[])
            active[key][1].append([t-first,float(r[4]),float(r[5]),float(r[8]),
                                   float(r[6]),float(r[7]),float(r[14])*10,float(r[15])*10])
    for key in list(active):flush(key)
    return output,worst,list(presence.values())


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--capture',type=Path,required=True)
    p.add_argument('--reference',type=Path,required=True)
    p.add_argument('--out',type=Path,required=True)
    a=p.parse_args();frames,audit=load_scene(a.capture,a.reference)
    data={'cards':{},'audit':audit,'quant':50};sprites=set()
    for key,(stage,lo,hi) in SEGMENTS.items():
        trace=[]
        for t in range(lo,hi+1):
            h,r=frames[stage,t];p=h[1:3];ids=set(r[:,1]);limit=min(120,hi-t)
            one=ttc(frames,stage,t,p,limit=limit);known=ttc(frames,stage,t,p,ids,limit=limit)
            trace.append([round(float(v),4) for v in p]+[one['frames'],known['frames']])
            sprites.update(int(v) for v in r[r[:,12]==0,10])
        tr,error,presence=tracks(frames,stage,lo,hi)
        analysis_path=a.capture/'safety-difficulty.json'
        analysis=json.loads(analysis_path.read_text())['cards'][key] if analysis_path.exists() else analyze(frames,key)
        data['cards'][key]=dict(name='荷取关底一非' if key=='nitori' else '无双风神',stage=stage,first=lo,last=hi,
                               trace=trace,tracks=tr,presence=presence,fit_error=error,analysis=analysis)
        print(key,'tracks',len(tr),'max_display_error',error)
    data['assets']=assets(sorted(sprites))
    packed=base64.b64encode(gzip.compress(json.dumps(data,separators=(',',':'),ensure_ascii=False).encode(),mtime=0)).decode()
    template=(Path(__file__).with_name('safety_view.template.html')).read_text()
    out=template.replace('__PACKED_DATA__',packed)
    assert len(out.encode())<1_000_000,len(out.encode())
    a.out.parent.mkdir(parents=True,exist_ok=True);a.out.write_text(out)
    print('bytes',len(out.encode()),'path',a.out)


if __name__=='__main__':main()
