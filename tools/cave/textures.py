"""从原版贴图定义器获取分图矩形，合并为 LuaSTG 使用的纹理页。"""
import ctypes
import hashlib
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from .graph import ROOT

def inflate(block,lib):
    size,count,pos=struct.unpack_from('>III',block)
    dst=ctypes.create_string_buffer(size)
    n=lib.expand(dst,size,block,len(block),count,pos)
    if n!=size:raise ValueError((size,count,pos,n))
    return dst.raw

def sprites_pc(img):
    # 只执行分图登记器。没有系统接口，分图登记统一改为读取参数。
    import unicorn as uc
    from unicorn.x86_const import UC_X86_REG_ESP
    u=uc.Uc(uc.UC_ARCH_X86,uc.UC_MODE_32)
    u.mem_map(0x10000000,0x800000)
    u.mem_map(0x20000000,0x100000)
    u.mem_write(0x10000000,img)
    u.mem_write(0x10101ff0,b'\xc3')
    # 程序的显示模式查询接口，选取标准资源分支。
    u.mem_write(0x106c2aac,struct.pack('<I',0x20001000))
    u.mem_write(0x20001000,struct.pack('<I',0x20002000)*1024)
    u.mem_write(0x20002000,b'\x31\xc0\xc3')
    index={}
    def crop(u,ip,size,data):
        page,x,y,w,h,i=struct.unpack('<6I',u.mem_read(u.reg_read(UC_X86_REG_ESP)+4,24))
        index[i&65535]=(page&65535,x&255,y&255,w&65535,h&65535)
    u.hook_add(uc.UC_HOOK_CODE,crop,begin=0x10101ff0,end=0x10101ff0)
    for p in sorted({a for a, in struct.iter_unpack('<I',img[0x134000:0x137600]) if 0x10017430<=a<0x1004e690}):
        u.reg_write(UC_X86_REG_ESP,0x20080000)
        u.mem_write(0x20080000,struct.pack('<I',0x20000100))
        u.emu_start(p,0x20000100,count=400000)
    return index

def steam(pc,img,lib):
    import pefile
    exe=pefile.PE(str(pc/'default.exe'),fast_load=True).get_memory_mapped_image()
    pages={}
    for i in range(0x127200,0x12c000,4):
        page,ptr,x,y=struct.unpack_from('<4I',exe,i)
        if not 0x52fae0<=ptr<0x530480 or page>=0x400 or x%512 or y%512 or x>=4096 or y>=4096:continue
        off=struct.unpack_from('<I',exe,ptr-0x400000+24)[0]-0x400000
        name=exe[off:off+90].split(b'\0')[0].split(b'\\')[-1].decode('ascii')
        pages[page]=(name,x,y)
    index=sprites_pc(img)
    sheets={}
    for f in sorted((pc/'res/DISKDATA/C').glob('h*.bin')):
        d=f.read_bytes()
        for i in range(struct.unpack_from('>I',d,12)[0]):
            p=36+i*276
            name=d[p+16:p+256].split(b'\0')[0][2:].decode('ascii')
            # 第四面道中 348b 至 348d 使用背景图集第 327 页。
            if name.startswith('bg') and name!=pages[327][0]:continue
            size,pos=struct.unpack_from('>II',d,p+8)
            raw=inflate(d[pos:pos+size],lib)
            w,h=struct.unpack_from('<HH',raw,12)
            pix=np.frombuffer(raw,dtype='<u2',offset=18).reshape(h,w)
            sheets[name]=rgba(pix if raw[17]&32 else pix[::-1])
    def tile(page):
        name,x,y=pages[page]
        return sheets[name].crop((x,y,x+512,y+512)).transpose(Image.Transpose.ROTATE_90)
    usable={i:r for i,r in index.items() if r[0] in pages and pages[r[0]][0] in sheets
            and (not pages[r[0]][0].startswith('bg') or 0x348b<=i<=0x348d)}
    return usable,tile,2

def rgba(pixels):
    rgb=[((pixels>>shift)&31)*255//31 for shift in (10,5,0)]
    return Image.fromarray(np.stack(rgb+[(pixels>>15)*255],axis=2).astype('uint8'))

def xbox(g,data,lib):
    start=g.cfg['gfx']
    n=49589 if g.ver=='v15' else 49796
    rows=struct.iter_unpack('>HBBHHH',g.img[start:start+n*10])
    idx={i:r[:5] for i,r in enumerate(rows) if r[-1]==i and r[3] and r[4]}
    def tile(page):
        size,pos=struct.unpack_from('>II',data,20+12*page)
        raw=inflate(data[pos:pos+size],lib)
        pix=np.frombuffer(raw,dtype='>u2',offset=16,count=65536).reshape(256,256)
        return rgba(np.rot90(pix))
    return idx,tile,1

def pack(g,source,dll):
    lib=ctypes.CDLL(str(dll))
    index,read,scale=steam(source,g.img,lib) if g.pc else xbox(g,source,lib)
    out=ROOT/'Resources/cave'
    out.mkdir(parents=True,exist_ok=True)
    size=256*scale
    count=2048//size
    per=count*count
    pages=sorted({v[0] for v in index.values()},key=lambda i:(g.pc and i==327,i))
    # 单张原纹理以 256 像素为周期寻址。越页分图需先在本页环绕取样，
    # 否则合图后将错误读到相邻页，甚至超出整张纹理。
    extra={}
    for i,(page,u,v,w,h) in list(index.items()):
        if u+w<=256 and v+h<=256:continue
        assert w<=256 and h<=256
        src=read(page)
        wrapped=Image.new('RGBA',(size,size))
        for dx in (0,size):
            for dy in (0,size):
                wrapped.paste(src,(dx-u*scale,dy-v*scale))
        extra[-i-1]=wrapped
        index[i]=(-i-1,0,0,w,h)
    pages.extend(sorted(extra))
    atlas={}
    for j,page in enumerate(pages):
        f=j//per
        if j%per==0:im=Image.new('RGBA',(2048,2048))
        x,y=j%count*size,(j//count)%count*size
        im.paste(extra[page] if page in extra else read(page),(x,y))
        atlas[page]=(f,x,y)
        if j%per==per-1 or j==len(pages)-1:
            buf=im.tobytes()
            name=hashlib.sha256(buf).hexdigest()[:20]
            path=out/(name+'.png')
            if not path.exists():im.save(path,compress_level=2)
            atlas['n'+str(f)]=name
    rows=['-- 由 tools/cave/textures.py 从原作分图定义和纹理包生成。','return {scale=%d,files={'%scale]
    rows+=["'%s',"%atlas['n'+str(k)] for k in range((len(pages)+per-1)//per)]
    rows.append('},')
    for i,(page,u,v,w,h) in sorted(index.items()):
        f,x,y=atlas[page]
        rows.append('[%d]={%d,%d,%d,%d,%d},'%(i,f+1,x+u*scale,y+v*scale,w*scale,h*scale))
    rows.append('}\n')
    d=ROOT/'mod/GAME/cave'/g.ver
    d.mkdir(parents=True,exist_ok=True)
    (d/'art.lua').write_text('\n'.join(rows),'utf8',newline='\n')
    print(g.ver,len(index),len(pages))
