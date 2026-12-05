"""Windows Sub实际减色像素与双子星线性加深图检查；使用独立目录。"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

from PIL import Image

ROOT=Path(__file__).resolve().parents[2]
CORE=r'''
for k,v in pairs(lstg) do _G[k]=v end
local done,phase=false,0
local function result(ok,err)
 local f=assert(io.open('result.json','w'));f:write(cjson.encode({ok=ok,error=err}));f:close();done=true
end
function GameInit()
 local ok,err=xpcall(function()
  assert(ChangeVideoMode(640,480,true,false));SetResourceStatus('global')
  for _,n in ipairs({'burn','subtract'}) do LoadTexture(n,n..'.png');LoadImage(n,n,0,0,4,1) end
 end,debug.traceback)
 if not ok then result(false,err)end
end
function FrameFunc()return done end
function RenderFunc()
 if done then return end
 local ok,err=xpcall(function()
  BeginScene();SetViewport(0,640,0,480);SetScissorRect(0,640,0,480)
  SetOrtho(0,640,0,480);SetFog();SetImageScale(1)
  RenderClear(Color(255,200,180,160))
  local n=phase==0 and 'burn' or 'subtract'
  SetImageState(n,'mul+rev',Color(199,255,255,255));RenderRect(n,0,640,0,480)
  EndScene();Snapshot(n..'-result.png')
 end,debug.traceback)
 if not ok then result(false,err);return end
 phase=phase+1;if phase==2 then result(true)end
end
function GameExit()end
'''


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--work-dir',type=Path,required=True)
    args=parser.parse_args();work=args.work_dir.resolve()
    assert work!=ROOT and not ROOT.is_relative_to(work) and not work.is_relative_to(ROOT/'User')
    work.mkdir(parents=True,exist_ok=True)
    manifest=json.loads((ROOT/'mod/GAME/th38/spell_material_sources.json').read_text(encoding='utf-8'))
    source=Image.open(ROOT/'Resources/th38/actors/c03501b97f7849928c32943c2db17ee0_21300000.png').convert('RGBA')
    info=manifest['nodes']['sss'];color=info['rgb']
    assert hashlib.sha256(source.tobytes()).hexdigest()==info['rgba_sha256'],'原背景像素与发行包不一致'
    channels=source.split()
    expected=Image.merge('RGBA',(*[channels[i].point([round(255-x*color[i]) for x in range(256)])
                                  for i in range(3)],channels[3]))
    actual=Image.open(ROOT/'Resources/th38/spell_materials/b0-linear-burn.png').convert('RGBA')
    assert actual.size==source.size and actual.tobytes()==expected.tobytes(),'线性加深图改变了原Alpha或染色计算错误'
    for file in ('LuaSTGSub.exe','d3dcompiler_47.dll','xaudio2_9redist.dll'):
        shutil.copy2(ROOT/file,work/file)
    (work/'core.lua').write_text(CORE,encoding='utf-8')
    samples=[(0,0,0,255),(255,255,255,255),(128,64,192,128),(64,128,32,0)]
    image=Image.new('RGBA',(4,1));image.putdata(samples);image.save(work/'subtract.png')
    image.putdata([tuple(round(255-c*color[i]) for i,c in enumerate(p[:3]))+(p[3],) for p in samples])
    image.save(work/'burn.png')
    for file in ('result.json','burn-result.png','subtract-result.png'):
        target=work/file
        if target.exists():target.unlink()
    startup=subprocess.STARTUPINFO();startup.dwFlags|=subprocess.STARTF_USESHOWWINDOW;startup.wShowWindow=0
    process=subprocess.Popen([str(work/'LuaSTGSub.exe')],cwd=work,startupinfo=startup)
    try:process.wait(timeout=30)
    except subprocess.TimeoutExpired:process.kill();process.wait();raise
    assert process.returncode==0,process.returncode
    report=json.loads((work/'result.json').read_text());assert report['ok'],report
    pixels={}
    for kind in ('burn','subtract'):
        output=Image.open(work/(kind+'-result.png')).convert('RGB')
        pixels[kind]=[]
        for x,p in zip((80,240,400,560),samples):
            alpha=p[3]/255*199/255
            subtract=[255-p[i]*color[i] for i in range(3)] if kind=='burn' else p[:3]
            expected=tuple(max(0,round(b-c*alpha)) for b,c in zip((200,180,160),subtract))
            actual=output.getpixel((x,240));pixels[kind].append(actual)
            assert all(abs(a-b)<=2 for a,b in zip(actual,expected)),(kind,p,actual,expected)
    (work/'verification.json').write_text(json.dumps(pixels,indent=2)+'\n',encoding='utf-8')
    print('PASS Sub实际减色/线性加深像素、半透明/透明输入、双子星原图与发行包像素一致')


if __name__=='__main__':main()
