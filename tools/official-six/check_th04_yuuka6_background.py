#!/usr/bin/env python3
"""六面幽香棋盘/粒子：固定上游完整状态与平面像素逐字节对照。"""
import argparse,hashlib,importlib,itertools,json,struct,subprocess,sys,tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def pixel_rows():
    yield ['K',32,7,struct.pack('<3H2B',0xaf30,1200,2480,4,2).hex()]
    for passes,dark in itertools.product((0,1,2,3),(4,8)):yield ['K',1 if passes==0 else 8,13,struct.pack('<3H2B',0xaf6c,320,2480,dark,passes).hex()]
    for x,y,color in itertools.product((-32768,-17,-16,-1,0,31,32,415,639,32767),(-32768,-1,0,15,383,399,32767),(0,9,15,255)):
        if(x+y+color)%7==0:yield ['M',x,y,color,7,bytes((i*73+19)&255 for i in range(32)).hex()]
def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,required=True);args=p.parse_args();src=args.repo/'port64'
    head=subprocess.check_output(['git','-C',str(args.repo),'rev-parse','HEAD'],text=True).strip();assert head=='8468c6ff9d80b2d4b9afe419c05900f412f10c93'
    sys.path.insert(0,str(src));module=importlib.import_module('verify_yuuka6_background');rows=list(module.fixtures());pixels=list(pixel_rows())
    files=[src/f for f in('yuuka6_background_contracts.cpp','yuuka6_background.cpp','motion.cpp','random_ring.cpp','random_lcg.cpp')]
    with tempfile.TemporaryDirectory(prefix='th04-yuuka6-background-')as raw:
        tmp=Path(raw);exe=tmp/'oracle';subprocess.run(['c++','-std=c++17','-O2',*map(str,files),'-o',str(exe)],check=True)
        vectors=tmp/'vectors.txt';vectors.write_text(''.join(' '.join(map(str,r))+'\n'for r in rows))
        want=subprocess.check_output([str(exe),'--vectors',str(vectors)],text=True).splitlines();got=subprocess.check_output(['luajit','tools/official-six/check_th04_yuuka6_background.lua',str(vectors)],cwd=ROOT,text=True).splitlines()
        assert len(want)==len(got)==sum(r[1]if r[0]!='C'else 1 for r in rows)
        for i,(a,b)in enumerate(zip(want,got)):
            if a.strip()!=b.strip():
                aa,bb=a.split(),b.split();at=next((j for j,(x,y)in enumerate(zip(aa,bb))if x!=y),min(len(aa),len(bb)))
                raise AssertionError(dict(frame=i,field=at,expected=[v[:100]for v in aa[max(0,at-1):at+2]],actual=[v[:100]for v in bb[max(0,at-1):at+2]]))
        print('六面幽香背景状态通过',len(want),'帧',flush=True)
        vector_pixels=tmp/'pixels.txt';vector_pixels.write_text(''.join(' '.join(map(str,r))+'\n'for r in pixels))
        oracle=subprocess.Popen([str(exe),'--pixels',str(vector_pixels)],stdout=subprocess.PIPE)
        lua=subprocess.Popen(['luajit','tools/official-six/check_th04_yuuka6_background.lua',str(vector_pixels),'pixels'],cwd=ROOT,stdout=subprocess.PIPE)
        count=0;digest=hashlib.sha256()
        try:
            while True:
                a=oracle.stdout.read(65536);b=lua.stdout.read(len(a)if a else 1);assert a==b,dict(pixel_offset=count,expected=hashlib.sha256(a).hexdigest(),actual=hashlib.sha256(b).hexdigest())
                if not a:break
                count+=len(a);digest.update(a)
            assert oracle.wait()==lua.wait()==0
        finally:
            for proc in(oracle,lua):
                if proc.poll()is None:proc.terminate();proc.wait()
    files +=[src/'verify_yuuka6_background.py',ROOT/'mod/GAME/original/pc98/th04_yuuka6_background.lua',ROOT/'tools/official-six/check_th04_yuuka6_background.lua',ROOT/'tools/official-six/check_th04_yuuka6_wire.lua',ROOT/'tools/official-six/check_th04_boss_wire.lua',Path(__file__)]
    report=dict(upstream_commit=head,cases=len(rows),frames=len(want),pixel_cases=len(pixels),pixel_bytes=count,pixel_sha256=digest.hexdigest(),scope='CPU全部粒子/棋盘状态与有序请求；棋盘含passes0的256次语义及单色平面写入逐字节比较640×400索引影子，未使用实际字体图案或原生图形。',sha256={str(f):hashlib.sha256(f.read_bytes()).hexdigest()for f in files})
    (ROOT/'tools/official-six/verification-th04-yuuka6-background.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('TH04六面幽香背景对照通过',len(rows),'组',len(want),'帧',count,'像素字节')
if __name__=='__main__':main()
