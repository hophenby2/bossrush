#!/usr/bin/env python3
"""从原ECL导出TH16符卡名；原始640×40布局，日文字形使用项目字体。"""
import hashlib,json,subprocess
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
from lua_data import lua
ROOT=Path(__file__).resolve().parents[2]
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def main():
    files=sorted((ROOT/'mod/GAME/original/16/ecl').glob('*.lua'))
    code="""local a=dofile('mod/GAME/original/16/text.lua');local s=assert(a.sprites[9]);print(s[4]..'\\t'..s[5]);
local ops={[522]=true,[528]=true,[537]=true,[538]=true,[539]=true}
for _,file in ipairs(arg)do local d=dofile(file);for _,p in pairs(d.programs)do for _,r in ipairs(p)do if ops[r.op]then print(assert(r.args[4].value))end end end end"""
    lines=subprocess.check_output(['luajit','-e',code,'--',*[str(p.relative_to(ROOT))for p in files]],cwd=ROOT,text=True).splitlines();width,height=map(int,lines.pop(0).split());assert(width,height)==(640,40)
    names=sorted(set(lines));font_path=ROOT/'THlib/UI/font/NotoSansCJKjp-Bold.otf';font=ImageFont.truetype(str(font_path),32);out=ROOT/'Resources/Original/16/names';out.mkdir(exist_ok=True);rows={}
    for index,name in enumerate(names):
        encoded=name.encode('cp932');assert len(encoded)<128
        x=width-33*len(encoded)//2+2;image=Image.new('RGBA',(width,height));draw=ImageDraw.Draw(image)
        def text(dx,dy,color):
            at=x+dx
            for char in name:draw.text((at,dy),char,font=font,fill=color,anchor='lt');at+=len(char.encode('cp932'))*16
        for dx,dy in((1,1),(-1,1),(1,3),(-1,3),(2,2),(-2,2),(0,0),(0,4)):text(dx,dy,(0,0,0,255))
        text(0,2,(255,255,255,255));path=out/f'spell-{index:03}.png';image.save(path)
        rows[name]=dict(id=index,path=path.relative_to(ROOT).as_posix(),width=width,height=height,sjis_bytes=len(encoded),x=x,sha256=digest(path))
    data=dict(font=font_path.relative_to(ROOT).as_posix(),font_sha256=digest(font_path),names=rows,
        scope='TH16 46DAB0/458EF0右对齐公式、Shift-JIS字节数、八方向黑描边和640×40原精灵范围；使用项目Noto Sans CJK JP Bold替代Win32系统字体，未声称GDI字形/Meiryo裁剪/alpha模糊逐像素一致。')
    (ROOT/'mod/GAME/original/16/names.lua').write_text('-- 符卡原名及可移植字形；export_th16_names.py生成。\nreturn '+lua(data)+'\n')
    (ROOT/'tools/official-six/th16-names-manifest.json').write_text(json.dumps({**data,'ecl_sha256':{str(p.relative_to(ROOT)):digest(p)for p in files}},ensure_ascii=False,indent=2)+'\n')
    path=ROOT/'android/core_images.json';policy=json.loads(path.read_text());path.write_text(json.dumps(sorted(set(policy)|{r['path']for r in rows.values()}),ensure_ascii=False,indent=2)+'\n');print('TH16原始符卡名',len(rows),'项，640×40；字形使用项目Noto日文字体')
if __name__=='__main__':main()
