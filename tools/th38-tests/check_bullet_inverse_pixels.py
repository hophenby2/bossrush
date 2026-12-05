"""校验反色图全像素，并在Windows Sub检查实际刀弹采样的Alpha混合。"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
CORE = r'''
for k,v in pairs(lstg)do _G[k]=v end
local done,phase=false,0
local function result(ok,err)
 local f=assert(io.open('result.json','w'));f:write(cjson.encode({ok=ok,error=err}));f:close();done=true
end
function GameInit()
 local ok,err=xpcall(function()
  assert(ChangeVideoMode(640,480,true,false));SetResourceStatus('global')
  LoadTexture('samples','samples.png');LoadImage('samples','samples',0,0,4,1)
  for _,id in ipairs({'knife','bottom'})do LoadTexture(id,id..'.png');LoadImage(id,id,0,0,64,64)end
 end,debug.traceback);if not ok then result(false,err)end
end
function FrameFunc()return done end
function RenderFunc()
 if done then return end
 local ok,err=xpcall(function()
  BeginScene();SetViewport(0,640,0,480);SetScissorRect(0,640,0,480)
  SetOrtho(0,640,0,480);SetFog();SetImageScale(1);RenderClear(Color(255,200,180,160))
  if phase==0 then
   SetImageState('samples','',Color(255,255,255,255));RenderRect('samples',0,640,0,480)
  else
   -- 原卡的普通红底刀1.3/1.1，反色刀芯0.6/0.9；只放大展示，不改比例。
   SetImageState('bottom','',Color(255,255,0,0));Render('bottom',320,240,0,6.5,5.5)
   SetImageState('knife','',Color(255,255,255,255));Render('knife',320,240,0,3,4.5)
  end
  EndScene();Snapshot(phase==0 and 'pixels.png' or 'pair.png')
 end,debug.traceback)
 if not ok then result(false,err);return end
 phase=phase+1;if phase==2 then result(true)end
end
function GameExit()end
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--work-dir', type=Path, required=True)
    work = parser.parse_args().work_dir.resolve()
    assert work != ROOT and not ROOT.is_relative_to(work) and not work.is_relative_to(ROOT/'User')
    work.mkdir(parents=True, exist_ok=True)
    record = json.loads((ROOT/'mod/GAME/th38/bullet_inverse_sources.json').read_text(encoding='utf-8'))
    source = ROOT/record['atlas']; original = Image.open(source).convert('RGBA')
    assert hashlib.sha256(source.read_bytes()).hexdigest() == record['atlas_sha256']
    inverse = Image.open(ROOT/record['inverse']).convert('RGBA')
    channels = original.split()
    expected = Image.merge('RGBA', (*[c.point([255-v for v in range(256)])
                                    for c in channels[:3]], channels[3]))
    assert inverse.size == original.size and inverse.tobytes() == expected.tobytes(), '反色或Alpha不匹配'
    # 302号是四面实际使用的18号刀弹、14号颜色；取刀芯、外缘及透明度样本。
    knife = original.crop((905,183,969,247)); pixels = list(knife.getdata())
    edge = next(p for p in pixels if 100<min(p[:3]) and max(p[:3])<180 and p[3]==255)
    core = next(p for p in pixels if min(p[:3])>240 and p[3]>240)
    half = next(p for p in pixels if 80<p[3]<180)
    empty = next(p for p in pixels if p[3]==0)
    samples = [edge,core,half,empty]
    sample_image = Image.new('RGBA',(4,1))
    sample_image.putdata([tuple(255-c for c in p[:3])+(p[3],) for p in samples])
    sample_image.save(work/'samples.png')
    inverse.crop((905,183,969,247)).save(work/'knife.png')
    # 底刀288号切片矩形由正式catalogue读取，避免混淆相邻同名精灵。
    rect=subprocess.check_output(['E:/fork/LuaSTG-Sub/tool/luajit/luajit.exe','-e',
        "print(unpack(dofile('mod/GAME/th38/catalogue.lua').sprites[288]))"],cwd=ROOT,text=True)
    x,y,w,h=map(int,rect.split());assert (w,h)==(64,64)
    original.crop((x,y,x+w,y+h)).save(work/'bottom.png')
    for file in ('LuaSTGSub.exe','d3dcompiler_47.dll','xaudio2_9redist.dll'):
        shutil.copy2(ROOT/file,work/file)
    (work/'core.lua').write_text(CORE,encoding='utf-8')
    for file in ('result.json','pixels.png','pair.png'):
        target=work/file
        if target.exists():target.unlink()
    startup=subprocess.STARTUPINFO();startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW;startup.wShowWindow=0
    process=subprocess.Popen([str(work/'LuaSTGSub.exe')],cwd=work,startupinfo=startup)
    try:process.wait(timeout=30)
    except subprocess.TimeoutExpired:process.kill();process.wait();raise
    assert process.returncode==0
    result=json.loads((work/'result.json').read_text());assert result['ok'],result
    output=Image.open(work/'pixels.png').convert('RGB');actual=[]
    for x,p in zip((80,240,400,560),samples):
        rgb=output.getpixel((x,240));actual.append(rgb)
        expected=tuple(round((255-c)*p[3]/255+b*(1-p[3]/255)) for c,b in zip(p[:3],(200,180,160)))
        assert all(abs(a-b)<=2 for a,b in zip(rgb,expected)),(p,rgb,expected)
    assert max(actual[1])<15,'刀芯没有变黑'
    pair=Image.open(work/'pair.png').convert('RGB')
    red=sum(r>150 and g<40 and b<40 for r,g,b in pair.getdata())
    black=sum(max(p)<15 for p in pair.crop((270,190,370,290)).getdata())
    assert red>1000 and black>500,('红色外缘/黑色刀芯叠放不正确',red,black)
    (work/'verification.json').write_text(json.dumps({'source_samples':samples,'actual':actual},indent=2)+'\n')
    print('PASS 全图RGB反色且Alpha逐像素保留，Windows Sub实际红边/黑芯及半透明混合')


if __name__=='__main__':main()
