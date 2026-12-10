#!/usr/bin/env python3
"""五面滚动星状态、800帧轨迹和原始CDG平面像素核对。"""
import argparse,hashlib,itertools,json,subprocess,tempfile
from pathlib import Path
from import_sources import run
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--inputs',type=Path,required=True);p.add_argument('--thtk',type=Path,required=True);a=p.parse_args();src=a.repo/'port64'
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93';files=[src/f for f in('stage5_contracts.cpp','stage5.cpp','stage6.cpp','stagex.cpp','motion.cpp')]
    boundary=(-32768,-32767,-1,0,1,15,16,383,384,6335,6336,6399,6400,6401,32703,32704,32767)
    rows=[(phase,line,scrolling,y,(y+2133+32768)%65536-32768,(y-3071+32768)%65536-32768)for phase,line,scrolling,y in itertools.product((0,1,2,253,254,255),(0,1,39,320,399),(0,1),boundary)];centers=[5120,640,3040]
    for frame in range(800):rows.append((0,(400-frame)%400,1,*centers));centers=[(v+64)%6400 for v in centers]
    pixel_rows=list(itertools.product((0,8,48,176,304,544),(0,1,79,319,320,321,399),(0,1,399),(0,1,7,15)))
    with tempfile.TemporaryDirectory(prefix='th04-stage5-stars-')as raw:
        tmp=Path(raw);assets=tmp/'assets';assets.mkdir();run([a.thtk/'thdat','-C',assets,'-x',4,a.inputs/'th04/東方幻想.郷']);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(src),'-I',str(a.repo),*map(str,files),'-o',str(exe)],check=True)
        fixture=tmp/'stars.txt';fixture.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows));want=subprocess.check_output([str(exe),'--star-vectors',str(fixture)],text=True);got=subprocess.check_output(['luajit','tools/official-six/check_th04_stage5_stars.lua',str(fixture),'stars'],text=True,cwd=ROOT);assert want.split()==got.split(),'五面星状态/请求不一致';trace=hashlib.sha256(want.encode())
        fixture=tmp/'pixels.txt';fixture.write_text(''.join(str(assets/'ST04.CDG')+' '+' '.join(map(str,r))+'\n'for r in pixel_rows));want=subprocess.Popen([str(exe),'--pixel-vectors',str(fixture)],stdout=subprocess.PIPE);got=subprocess.Popen(['luajit','tools/official-six/check_th04_stage5_stars.lua',str(fixture),'pixels'],stdout=subprocess.PIPE,cwd=ROOT)
        try:
            for i,row in enumerate(pixel_rows):
                x,y=want.stdout.read(32000),got.stdout.read(32000);assert len(x)==len(y)==32000 and x==y,('五面星平面像素',i,row);trace.update(x)
            assert not want.stdout.read(1)and not got.stdout.read(1);assert want.wait()==got.wait()==0
        finally:
            for proc in(want,got):
                if proc.poll()is None:proc.terminate();proc.wait()
    files +=[src/'verify_stage5.py',ROOT/'mod/GAME/original/pc98/th04_stage5_stars.lua',ROOT/'tools/official-six/check_th04_stage5_stars.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),pixel_cases=len(pixel_rows),pixel_plane_bytes=len(pixel_rows)*32000,trace_sha256=trace.hexdigest(),scope='CPU上游五面星全部边界状态、800帧连续轨迹及504组CDG原始I平面合成和其他颜色位保留；非原生完整场景。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-stage5-stars.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04五面星对照通过',len(rows),'组',len(pixel_rows),'组合成')
if __name__=='__main__':main()
