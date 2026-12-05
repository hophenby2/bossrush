"""在隔离目录运行实际Windows背景，并以发行版天空公式核对GPU像素。"""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import subprocess

from PIL import Image

ROOT=Path(__file__).resolve().parents[2]


def sample(image,u,v):
    w,h=image.size;x=(u%1)*w-.5;y=(v%1)*h-.5
    ix,iy=math.floor(x),math.floor(y);a,b=x-ix,y-iy
    values=[image.getpixel((xx%w,yy%h)) for xx,yy in [(ix,iy),(ix+1,iy),(ix,iy+1),(ix+1,iy+1)]]
    return [((values[0][k]*(1-a)+values[1][k]*a)*(1-b)+(values[2][k]*(1-a)+values[3][k]*a)*b)/255 for k in range(4)]


def main():
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('--work-dir',type=Path,required=True)
    work=parser.parse_args().work_dir.resolve();assert work!=ROOT and not ROOT.is_relative_to(work)
    work.mkdir(parents=True,exist_ok=False)
    for name in ['THlib','mod','Resources','shader']:
        shutil.copytree(ROOT/name,work/name,copy_function=os.link if name=='Resources' else shutil.copy2)
    for name in ['LuaSTGSub.exe','d3dcompiler_47.dll','xaudio2_9redist.dll']:shutil.copy2(ROOT/name,work/name)
    shutil.copy2(ROOT/'tools/th38-tests/native_environment.lua',work/'core.lua')
    Image.new('RGBA',(1,1),(255,255,255,255)).save(work/'white.png')
    startup=subprocess.STARTUPINFO();startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW;startup.wShowWindow=0
    p=subprocess.Popen([str(work/'LuaSTGSub.exe')],cwd=work,startupinfo=startup)
    try:p.wait(timeout=90)
    except subprocess.TimeoutExpired:p.kill();p.wait();raise
    result=json.loads((work/'result.json').read_text());assert result['ok'],result
    assert p.returncode==0
    depth=Image.open(work/'fog-1.jpg').convert('RGB');radial=Image.open(work/'fog-2.jpg').convert('RGB')
    for x,y in [(384,448),(80,80),(680,800),(140,500)]:
        # 官方Sub的Snapshot/SaveTexture均固定输出JPEG，抽样允许编码造成的3级误差。
        assert max(abs(a-b)for a,b in zip(depth.getpixel((x,y)),(128,0,128)))<=3
        distance=10*math.sqrt(1+(((x+.5)/768*2-1)*384/448)**2+(1-(y+.5)/896*2)**2)
        k=min(1,distance/20)
        expected=(round((1-k)*255),0,round(k*255))
        assert max(abs(a-b)for a,b in zip(radial.getpixel((x,y)),expected))<=3
    atlas=Image.open(ROOT/'Resources/th38/background/unity/sky/cloud_octaves.png').convert('RGBA')
    noise=[atlas.crop((i%3*1026+1,i//3*1026+1,i%3*1026+1025,i//3*1026+1025)) for i in range(5)]
    sky=Image.open(ROOT/'Resources/th38/background/unity/sky/sky.png').convert('RGBA')
    output=Image.open(work/'sky-pixels.jpg').convert('RGB');errors=[]
    for x,y in [(80,80),(320,120),(700,240),(140,500),(640,700),(360,840)]:
        u,v=(x+.5)/768,(y+.5)/896
        base=sample(sky,u,v);z=1-v;t=1
        stars1=sample(noise[4],u,v)[3]**60*sample(noise[4],u+t*.1,1-(z+t*.1))[3]
        stars2=sample(noise[4],u+.4,1-(z+.6))[3]**60*sample(noise[4],u+t*.15,1-(z+t*.15))[3]
        n=[0]*4
        for i,(sx,sy)in enumerate(zip([3,-1.5,1,0],[-6,0,0,1.5])):
            value=sample(noise[i],u+sx*t/20*.5*(1+i*.5),1-(z+sy*t/20*.5*(1+i*.5)))
            for k in range(4):n[k]+=value[k]*(.5/2**i)
        c=sum(max((min(max(val,.3000000119),.8500000238)-.3000000119)/(.8500000238-.3000000119)-k*.2,0)*.25 for k,val in enumerate(n))
        alpha=min(1,max(0,c*1.5))
        expected=[round(min(1,max(0,(base[k]+stars1*[3,3,4][k]+stars2*[4,4,3][k])*(1-alpha)+(.8*(1-c)+c*base[k])*alpha))*255)for k in range(3)]
        actual=output.getpixel((x,y));error=max(abs(a-b)for a,b in zip(actual,expected));errors.append(error)
        assert error<=3,(x,y,actual,expected,error)
    print('PASS Windows原生：15个场景/远景转场截图，前向雾与旧径向雾像素，动态天空与发行版公式最大误差',max(errors))
    files=['mod/GAME/th38/background.lua','mod/GAME/th38/sky.lua','mod/GAME/th38/scenes/environment.lua',
           'mod/GAME/ports/source_mesh.lua','shader/th38_sky.hlsl','windows/native/source_model_mesh.hpp']
    report=dict(platform='Windows Sub 0.21.129',scene_times=15,old_radial_fog_compatible=True,
                sky_sample_max_error=max(errors),capture_encoding='JPEG',android_device_tested=False,
                sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest()for name in files+['LuaSTGSub.exe']})
    (work/'verification.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')


if __name__=='__main__':main()
