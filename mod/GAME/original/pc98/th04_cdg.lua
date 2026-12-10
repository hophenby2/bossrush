-- port64/cdg_image.hpp：CDG/CD2的底部向上平面布局；DOS段字仅为文件元数据。
local bit=require('bit')
local ffi=require('ffi')
local C={}
function C.new(bytes)
    local function word(at)local a,b=bytes:byte(at+1,at+2);assert(b,'CDG头被截断');return a+b*256 end
    assert(#bytes>=16,'CDG头缺失')
    local c={bytes=bytes,plane_size=word(0),width=word(2),height=word(4),row_bytes=word(8)*4,count=bytes:byte(11),layout=bytes:byte(12)}
    assert(c.width>0 and c.height>0 and c.count>0 and c.row_bytes>0 and c.row_bytes*c.height==c.plane_size and c.row_bytes==math.floor((c.width+7)/8),'CDG几何范围无效')
    assert(c.layout<=2,'未知CDG平面格式');c.planes=c.layout==0 and 4 or(c.layout==1 and 5 or 1);c.image_size=c.plane_size*c.planes
    assert(16+c.count*c.image_size==#bytes,'CDG长度与头不一致');return c
end
function C.bit(c,image,plane,x,y)
    assert(image>=0 and image<c.count and plane>=0 and plane<c.planes and x>=0 and x<c.width and y>=0 and y<c.height,'CDG像素越界')
    local at=16+image*c.image_size+plane*c.plane_size+(c.height-y-1)*c.row_bytes+math.floor(x/8)
    return bit.band(c.bytes:byte(at+1),bit.rshift(128,x%8))~=0
end
function C.pixel(c,image,x,y)
    assert(c.layout~=2,'单掩码CDG没有彩色平面')
    if c.layout==1 and not C.bit(c,image,0,x,y)then return nil end
    local color=0;for plane=0,3 do if C.bit(c,image,plane+(c.layout==1 and 1 or 0),x,y)then color=color+2^plane end end;return color
end
function C.decoded(c,image)
    assert(image>=0 and image<c.count,'CDG图片编号越界');c.decoded_images=c.decoded_images or{}
    if c.decoded_images[image]then return c.decoded_images[image]end
    local p=ffi.new('uint8_t[?]',c.width*c.height)
    for y=0,c.height-1 do for x=0,c.width-1 do local n=C.pixel(c,image,x,y);p[y*c.width+x]=n==nil and 255 or n end end
    c.decoded_images[image]=p;return p
end
return C
