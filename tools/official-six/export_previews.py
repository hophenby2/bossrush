#!/usr/bin/env python3
"""从原PC-98 Pi字节导出原尺寸/原调色板菜单预览，不缩放或重绘。"""
import hashlib,json,struct,subprocess
from pathlib import Path
from PIL import Image
ROOT=Path(__file__).resolve().parents[2]
LUA="""local A=dofile('mod/GAME/original/pc98/assets.lua');local P=dofile('mod/GAME/original/pc98/pi.lua');local ffi=require('ffi');local im=P.decode(A.read(A.new(tonumber(arg[1])),arg[2]));io.write(string.char(im.width%256,math.floor(im.width/256),im.height%256,math.floor(im.height/256)));for i=0,47 do io.write(string.char(im.palette[i]))end;io.write(ffi.string(im.pixels,im.width*im.height/2))"""
def main():
 records=[]
 for game,key in((2,'a1/EYE.PI'),(4,'a2/MS.PI'),(5,'a1/MS.PI')):
  data=subprocess.check_output(['luajit','-e',LUA,'-',str(game),key],cwd=ROOT);w,h=struct.unpack_from('<HH',data);palette=list(data[4:52]);packed=data[52:];assert len(packed)==w*h//2;pixels=bytes(n for byte in packed for n in(byte>>4,byte&15));im=Image.frombytes('P',(w,h),pixels);im.putpalette(palette+[0]*(768-48));out=ROOT/f'Resources/Original/{game}/preview.png';out.parent.mkdir(exist_ok=True,parents=True);im.save(out,optimize=False);manifest=json.loads((ROOT/f'tools/official-six/pc98-raw-{game}-manifest.json').read_text());records.append(dict(game=game,input=key,source=manifest['members'][key],path=str(out.relative_to(ROOT)),size=[w,h],rgba_sha256=hashlib.sha256(im.convert('RGBA').tobytes()).hexdigest(),sha256=hashlib.sha256(out.read_bytes()).hexdigest()))
 report=dict(exporter_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),decoder_sha256=hashlib.sha256((ROOT/'mod/GAME/original/pc98/pi.lua').read_bytes()).hexdigest(),scope='PC-98原Pi预览，完整原始尺寸、索引和嵌入RGB调色板；没有重绘、缩放或把原图替换为其它作品。',records=records);(ROOT/'tools/official-six/previews-manifest.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n');print('原Pi菜单预览已导出',[(r['game'],r['size'])for r in records])
if __name__=='__main__':main()
