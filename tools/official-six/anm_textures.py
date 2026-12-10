"""TH11/12 v7与TH16 v8 ANM的独立THTX纹理；不经过thanm按同名图片拼合的画布。

46CB60将THTX从(0,0)写进条目width/height纹理，嵌入纹理不使用offset_x/y。
唯一异格式enemy/2的A8R8G8B8→A8R3G3B2按D3DX无滤波的高位截取转换；
位扩展参照Wine d3dx_helpers.c的init_argb_conversion_info/make_argb_color。
"""
import hashlib,struct

def expand(value,bits):
    out=0;shift=8-bits
    while shift>0:out|=value<<shift;shift-=bits
    return out|(value>>-shift)

def decode(payload,fmt,width,height,target_format):
    expected=width*height*{1:4,3:2,5:2,7:1}[fmt];assert len(payload)==expected
    if fmt==1:
        out=bytearray(payload);out[0::4],out[2::4]=payload[2::4],payload[0::4]
    elif fmt==7:out=bytearray(n for a in payload for n in(255,255,255,a))
    else:
        out=bytearray()
        for value, in struct.iter_unpack('<H',payload):
            if fmt==5:out.extend(((value>>8&15)*17,(value>>4&15)*17,(value&15)*17,(value>>12)*17))
            else:out.extend((expand(value>>11,5),expand(value>>5&63,6),expand(value&31,5),255))
    if target_format!=fmt:
        assert (fmt,target_format)==(1,6),'未核对的THTX格式转换'
        for n in range(0,len(out),4):out[n],out[n+1],out[n+2]=expand(out[n]>>5,3),expand(out[n+1]>>5,3),expand(out[n+2]>>6,2)
    return out

def textures(raw,version=8):
    at,index=0,0
    while True:
        assert version in(7,8)and struct.unpack_from('<I',raw,at)[0]==version
        width,height,fmt=struct.unpack_from('<3H',raw,at+10);name_at=at+struct.unpack_from('<I',raw,at+16)[0];name=raw[name_at:].split(b'\0')[0].decode('ascii')
        ox,oy=struct.unpack_from('<2H',raw,at+20);texture=at+struct.unpack_from('<I',raw,at+28)[0];has=raw[at+32];low_res=raw[at+34]
        rgba=bytearray(width*height*4);meta=dict(index=index,entry_offset=at,size=[width,height],format=fmt,name=name,source_offset=[ox,oy],low_res_scale=low_res,embedded=bool(has))
        if has:
            magic,_,source_format,w,h,length=struct.unpack_from('<4sHhhhI',raw,texture);assert magic==b'THTX'and 0<w<=width and 0<h<=height
            payload=raw[texture+16:texture+16+length];pixels=decode(payload,source_format,w,h,fmt)
            for y in range(h):rgba[y*width*4:y*width*4+w*4]=pixels[y*w*4:(y+1)*w*4]
            meta.update(thtx_offset=texture,source_format=source_format,defined_size=[w,h],payload_sha256=hashlib.sha256(payload).hexdigest())
        else:
            assert name.startswith('@'),'外置ANM纹理尚未提供：'+name
            meta['defined_size']=[width,height]
        meta['rgba_sha256']=hashlib.sha256(rgba).hexdigest();yield meta,rgba
        offset=struct.unpack_from('<I',raw,at+36)[0]
        if not offset:break
        at+=offset;index+=1
