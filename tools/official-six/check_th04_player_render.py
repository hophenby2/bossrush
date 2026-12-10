#!/usr/bin/env python3
"""对照TH04上游全部自机绘制请求与实际BFNT合成字节。"""
import argparse,hashlib,importlib,json,subprocess,sys,tempfile
from pathlib import Path
from import_sources import run
ROOT=Path(__file__).resolve().parents[2]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);p.add_argument('--inputs',type=Path,required=True);p.add_argument('--thtk',type=Path,required=True);a=p.parse_args();src=a.repo/'port64'
    head=subprocess.check_output(['git','-C',str(a.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));module=importlib.import_module('verify_player_render');states=list(module.state_fixtures());pixels=list(module.pixel_fixtures())
    files=[src/f for f in('player_render_contracts.cpp','player_render.cpp','sprite_sheet.cpp','motion.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-player-render-')as raw:
        tmp=Path(raw);run([a.thtk/'thdat','-C',tmp,'-x',4,a.inputs/'th04/東方幻想.郷'])
        cpp=tmp/'oracle.cpp';cpp.write_text('#include "player_render_contracts.cpp"\nint main(int argc,char** argv){return player_render_cli(argc,argv)?0:1;}\n');exe=tmp/'oracle'
        subprocess.run(['c++','-std=c++17','-O2','-DGAME=4','-I',str(src),'-I',str(a.repo),str(cpp),*map(str,files[1:]),'-o',str(exe)],check=True)
        traces={}
        for mode,rows in(('vectors',states),('pixels',pixels)):
            fixture=tmp/(mode+'.txt');fixture.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows));option='--player-render-'+mode
            want=subprocess.Popen([str(exe),option,str(fixture)],stdout=subprocess.PIPE);got=subprocess.Popen(['luajit','tools/official-six/check_th04_player_render.lua',str(fixture),mode],stdout=subprocess.PIPE,cwd=ROOT);trace=hashlib.sha256();total=0
            try:
                for i,row in enumerate(rows):
                    if mode=='pixels':x,y=want.stdout.read(640*400),got.stdout.read(640*400);assert len(x)==len(y)==640*400,(mode,i,'合成记录被截断')
                    else:x,y=want.stdout.readline().strip(),got.stdout.readline().strip()
                    if x!=y:
                        at=next((j for j,(l,r)in enumerate(zip(x,y))if l!=r),min(len(x),len(y)));raise AssertionError(dict(mode=mode,case=i,byte=at,expected=x[max(0,at-8):at+8].hex(),actual=y[max(0,at-8):at+8].hex()))
                    trace.update(x);total+=len(x)
                assert not want.stdout.read(1)and not got.stdout.read(1);assert want.wait()==got.wait()==0
            finally:
                for proc in(want,got):
                    if proc.poll()is None:proc.terminate();proc.wait()
            traces[mode]=dict(cases=len(rows),bytes=total,sha256=trace.hexdigest())
    files +=[src/'verify_player_render.py',*[ROOT/'mod/GAME/original/pc98'/f for f in('th04_player_render.lua','th04_sprites.lua','assets.lua')],ROOT/'tools/official-six/check_th04_player_render.lua',ROOT/'tools/official-six/pc98-raw-4-manifest.json',Path(__file__)]
    report=dict(upstream_commit=head,results=traces,scope='CPU完整自机有序请求及全部上游像素向量，原始双方自机/死亡/子机素材640×400索引字节；不含Metal场景上传、完整实战或显示调色。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-player-render.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04自机绘制对照通过',json.dumps(traces))
if __name__=='__main__':main()
