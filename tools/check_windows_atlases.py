#!/usr/bin/env python3
"""运行正式Windows图集桥接，对照原散图的GPU截图及资源池回收。"""
from pathlib import Path
import argparse,json,shutil,subprocess
from PIL import Image,ImageChops

ROOT=Path(__file__).resolve().parents[1]


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--engine',type=Path,required=True);parser.add_argument('--work-dir',type=Path,required=True)
    args=parser.parse_args();work=args.work_dir.resolve();work.mkdir(parents=True,exist_ok=True)
    assert not ROOT.is_relative_to(work)
    shutil.copy2(args.engine,work/'LuaSTGSub.exe')
    for name in ['d3dcompiler_47.dll','xaudio2_9redist.dll']:shutil.copy2(ROOT/name,work/name)
    for name,size in [('a',(16,8)),('b',(8,16))]:
        image=Image.new('RGBA',size)
        image.putdata([((x*31+y*17)%256,(x*47+y*29)%256,(x*13+y*43)%256,255 if (x+y)%3 else 80)
                       for y in range(size[1]) for x in range(size[0])]);image.save(work/(name+'.png'))
    page=Image.new('RGBA',(40,40),(230,17,91,255));page.paste(Image.open(work/'a.png'),(3,4));page.paste(Image.open(work/'b.png'),(24,5));page.save(work/'page.png')
    (work/'windows').mkdir(exist_ok=True)
    (work/'windows/asset_atlases.lua').write_text('return {["a.png"]={"page.png",3,4,16,8},["b.png"]={"page.png",24,5,8,16}}',encoding='utf-8')
    shutil.copy2(ROOT/'windows/atlas_textures.lua',work/'atlas_textures.lua')
    shutil.copy2(ROOT/'windows/tests/atlas_textures.lua',work/'core.lua')
    for name in ['result.json','comparison.png']:
        if (work/name).exists():(work/name).unlink()
    startup=subprocess.STARTUPINFO();startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW;startup.wShowWindow=0
    process=subprocess.Popen([str(work/'LuaSTGSub.exe')],cwd=work,startupinfo=startup)
    try:process.wait(timeout=30)
    except subprocess.TimeoutExpired:process.kill();process.wait();raise
    data=json.loads((work/'result.json').read_text());assert data['ok'],data
    image=Image.open(work/'comparison.png').convert('RGB');assert image.size==(640,480),image.size
    for area in [(0,40,220,120),(0,160,220,240),(0,280,120,352),(0,352,160,420)]:
        assert any(lo!=hi for lo,hi in image.crop(area).getextrema()),f'绘制区域仍为空：{area}'
    delta=ImageChops.difference(image.crop((0,0,320,480)),image.crop((320,0,640,480)))
    assert not delta.getbbox(),'图集/原散图的GPU绘制结果不同'
    print('原生图集检查通过：尺寸、共享别名、重载、资源池回收；精灵/动画/RenderTexture与散图截图逐像素一致')


if __name__=='__main__':main()
