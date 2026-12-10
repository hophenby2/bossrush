-- TH04 port64/sprite_sheet.cpp：BFNT四位精灵和未转换tiny16内存格式，N0zoM1z0 MIT。
local ffi=require('ffi')
local bit=require('bit')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local G=dofile('mod/GAME/original/pc98/th04_grcg.lua')
local S={}
local function byte(s,at)return assert(s:byte(at+1),'BFNT精灵字节越界')end
local function word(s,at)return byte(s,at)+byte(s,at+1)*256 end
function S.new(raw)
    assert(#raw>=32 and raw:sub(1,5)=='BFNT\26'and byte(raw,5)%128==3,'BFNT精灵头无效')
    local s={width=word(raw,8),height=word(raw,10),first=word(raw,12),palette={},has_palette=byte(raw,5)>=128}
    local last=word(raw,14);assert(s.width>0 and s.width<=256 and s.width%8==0 and s.height>0 and s.height<=255 and last>=s.first,'BFNT精灵尺寸无效')
    s.count=last-s.first+1;local at=32+word(raw,28);assert(at<=#raw and(not s.has_palette or #raw-at>=48),'BFNT调色板/扩展被截断')
    if s.has_palette then for color=0,15 do s.palette[color*3],s.palette[color*3+1],s.palette[color*3+2]=byte(raw,at+color*3+1),byte(raw,at+color*3+2),byte(raw,at+color*3)end;at=at+48 end
    local count=s.width*s.height*s.count;assert(count/2<=#raw-at,'BFNT精灵像素被截断');s.pixels=ffi.new('uint8_t[?]',count)
    for i=0,count/2-1 do local b=byte(raw,at+i);s.pixels[i*2],s.pixels[i*2+1]=math.floor(b/16),b%16 end;return s
end
function S.pixel(s,image,x,y)
    assert(image>=0 and image<s.count and x>=0 and x<s.width and y>=0 and y<s.height,'BFNT精灵像素越界');return tonumber(s.pixels[(image*s.height+y)*s.width+x])
end
function S.raw_tiny16(s,image,write)
    local first=0;for x=0,7 do if S.pixel(s,image,x,0)~=0 then first=first+bit.rshift(128,x)end end;if first~=128 then return end
    local stride=s.width*s.height/8;local planes=ffi.new('uint8_t[?]',stride*5)
    for y=0,s.height-1 do for x=0,s.width-1 do
        local color=S.pixel(s,image,x,y);local at=y*(s.width/8)+math.floor(x/8);local mask=bit.rshift(128,x%8)
        if color~=0 then planes[at]=bit.bor(planes[at],mask)end
        for p=0,3 do if bit.band(color,2^p)~=0 then local i=(p+1)*stride+at;planes[i]=bit.bor(planes[i],mask)end end
    end end
    local at=0;while true do
        assert(at<stride*5,'原始tiny头越过平面图案');if planes[at]~=128 then return end;assert(stride*5-at>=34,'原始tiny掩码越过平面图案')
        local color=tonumber(planes[at+1])%16;for y=0,15 do for x=0,15 do if bit.band(planes[at+2+y*2+math.floor(x/8)],bit.rshift(128,x%8))~=0 then write(x,y,color)end end end;at=at+34
    end
end
function S.reimu(s,image,left,top,kind,read,write)
    for y=0,s.height-1 do for x=0,s.width-1 do local color=S.pixel(s,image,x,y)
        if color~=0 then local sx,sy=left+x,top+y;if kind==7 and sy>=400 then sy=sy%400 end
            if sx>=0 and sx<640 and sy>=0 and sy<400 then if kind==6 then color=bit.bor(read(sx,sy),9)end;write(sx,sy,color)end
        end
    end end
end
function S.marisa(s,image,left,top,kind,read,write)
    local white=kind==1 or kind==8;if kind==8 then kind=7 end
    S.reimu(s,image,left,top,kind,read,function(x,y,color)write(x,y,white and 15 or color)end)
end
function S.yuuka(s,image,left,top,kind,read,write)
    if kind==0 or kind==1 then
        local x_word=left%65536;local shift=x_word%8;local start=(top*80+math.floor(x_word/8))%65536
        for y=0,s.height-1 do local row=(start+y*80)%65536;for x=0,s.width-1 do local color=S.pixel(s,image,x,y)
            if color~=0 then local byte=(row+math.floor((shift+x)/8))%65536;if byte<32000 then local position=byte*8+(shift+x)%8;write(position%640,math.floor(position/640),kind==1 and 15 or color)end end
        end end;return
    end
    assert(kind==10,'不支持的幽香精灵像素调用')
    for y=0,s.height-1 do for x=0,s.width-1 do local color=S.pixel(s,image,x,y);if color~=0 then
        local px,py=V.wrap(left+x*3),V.wrap(top+y*3);G.rectangle(px,py,V.wrap(px+2),V.wrap(py+2),function(a,b)write(a,b,color)end)
    end end end
end
return S
