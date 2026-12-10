#!/usr/bin/env python3
"""按TH12右对齐、Shift-JIS字节宽和双倍尺寸描边导出符卡名；字形使用项目既有日文字体。"""
import hashlib,json,subprocess
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
    files=sorted((ROOT/'mod/GAME/original/12/ecl').glob('*.lua'))
    code="""dofile('THlib/anm/original.lua');local a=OriginalANM.load(12,'text');local s=a.sprites[7];print(s[4]..'\\t'..s[5]);
local ops={[422]=true,[428]=true,[437]=true,[438]=true,[439]=true}
for _,file in ipairs(arg)do local d=dofile(file);for _,p in pairs(d.programs)do for _,r in ipairs(p)do if ops[r.op]then print(assert(r.args[4].value))end end end end"""
    lines=subprocess.check_output(['luajit','-e',code,'--',*[str(p.relative_to(ROOT))for p in files]],cwd=ROOT,text=True).splitlines()
    width,height=map(int,lines.pop(0).split());assert(width,height)==(320,17)
    names=sorted(set(lines));font_path=ROOT/'THlib/UI/font/NotoSansCJKjp-Bold.otf';font=ImageFont.truetype(str(font_path),32)
    out=ROOT/'Resources/Original/12/names';out.mkdir(exist_ok=True);rows={}
    for index,name in enumerate(names):
        assert name and '\t'not in name
        encoded=name.encode('cp932');x=(width-((height-1)*len(encoded)//2))*2
        image=Image.new('RGBA',(width*2,height*2+6));draw=ImageDraw.Draw(image)
        def text(dx,dy,color):
            at=x+dx
            for char in name:
                draw.text((at,dy),char,font=font,fill=color,anchor='lt');at+=len(char.encode('cp932'))*16
        for dx,dy in((2,4),(-2,4),(2,0),(-2,0)):text(dx,dy,(0,0,0,255))
        text(0,2,(255,255,255,255))
        image=image.crop((0,0,width*2,height*2)).resize((width,height),Image.Resampling.BILINEAR)
        path=out/f'spell-{index:03}.png';image.save(path)
        rows[name]={'id':index,'path':path.relative_to(ROOT).as_posix(),'width':width,'height':height,'sjis_bytes':len(encoded),'x':x//2,'sha256':digest(path)}
    data={'font':font_path.relative_to(ROOT).as_posix(),'font_sha256':digest(font_path),'names':rows,
        'scope':'SceneAnimationVmText/SpriteText/TextSurfaceRendering的右对齐、Shift-JIS固定间距、双倍绘制与四向黑描边；使用项目Noto Sans CJK JP Bold替代Win32系统Gothic字体，未声称GDI字形或滤波逐像素一致。'}
    (ROOT/'mod/GAME/original/12/names.lua').write_text('-- 符卡原名与可移植字体图；由export_th12_names.py生成。\nreturn '+lua(data)+'\n')
    (ROOT/'tools/official-six/th12-names-manifest.json').write_text(json.dumps({**data,'ecl_sha256':{str(p.relative_to(ROOT)):digest(p)for p in files}},ensure_ascii=False,indent=2)+'\n')
    policy=ROOT/'android/core_images.json';core=json.loads(policy.read_text());core=sorted(set(core)|{r['path']for r in rows.values()});policy.write_text(json.dumps(core,ensure_ascii=False,indent=2)+'\n')
    print('TH12原始符卡名',len(rows),'项，320×17，项目日文字体替代Win32系统字体')
if __name__=='__main__':main()
