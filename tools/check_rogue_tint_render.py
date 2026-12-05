#!/usr/bin/env python3
"""隔离目录运行Sub后处理，核对黑白化的透明空白、覆盖及半透明边缘。"""
from pathlib import Path
import argparse,json,shutil,subprocess
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--engine',type=Path,default=ROOT/'LuaSTGSub.exe')
    parser.add_argument('--work-dir',type=Path,required=True)
    args=parser.parse_args();work=args.work_dir.resolve()
    assert work!=ROOT and not ROOT.is_relative_to(work) and not work.is_relative_to(ROOT/'User')
    work.mkdir(parents=True,exist_ok=True)
    shutil.copy2(args.engine,work/'LuaSTGSub.exe')
    for name in ['d3dcompiler_47.dll','xaudio2_9redist.dll']:shutil.copy2(ROOT/name,work/name)
    shutil.copy2(ROOT/'shader/rogue_affixes.hlsl',work/'rogue_affixes.hlsl')
    shutil.copy2(ROOT/'tools/rogue_tint_render.lua',work/'core.lua')
    Image.new('RGBA',(1,1),(255,255,255,255)).save(work/'pixel.png')
    for name in ['result.json','black-result.png','white-result.png']:
        path=work/name
        if path.exists():path.unlink()
    startup=subprocess.STARTUPINFO();startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW;startup.wShowWindow=0
    process=subprocess.Popen([str(work/'LuaSTGSub.exe')],cwd=work,startupinfo=startup)
    try:process.wait(timeout=30)
    except subprocess.TimeoutExpired:
        process.kill();process.wait();raise
    assert process.returncode==0,process.returncode
    result=json.loads((work/'result.json').read_text());assert result['ok'],result
    samples={}
    for tint in ['black','white']:
        image=Image.open(work/(tint+'-result.png')).convert('RGB')
        assert image.size==(640,480)
        expected=[(0,0,0),(20,40,60),(20,40,60),(40,80,120),(40,80,120)] if tint=='black' else [
            (255,255,255),(148,168,188),(148,168,188),(40,80,120),(40,80,120)]
        samples[tint]=[]
        for x,color in zip([32,96,160,256,512],expected):
            actual=image.getpixel((x,240));samples[tint].append(actual)
            assert all(abs(a-b)<=1 for a,b in zip(actual,color)),(tint,x,actual,color)
    (work/'verification.json').write_text(json.dumps(samples,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print('Sub原生黑白化像素检查通过：空白不覆盖背景，实心与半透明轮廓正确')

if __name__=='__main__':main()
