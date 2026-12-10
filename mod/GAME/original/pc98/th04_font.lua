-- port64/dialog.cpp::Font：FREECG98字模替代硬件字符ROM，运行时仅从包内导出读取。
local ffi,bit=require('ffi'),require('bit')
local F={}
function F.new()
    local source=dofile('mod/GAME/original/4/font_bitmap.lua');assert(source.format==1 and #source.bitmap==1048576,'PC-98字模数据无效')
    local bytes=source.bitmap:gsub('..',function(pair)local value=assert(tonumber(pair,16));return string.char(value)end)
    local f={bitmap=ffi.new('uint8_t[?]',524288)};ffi.copy(f.bitmap,bytes,524288);return f
end
function F.row(f,sjis,y)
    if y<0 or y>=16 then return 0 end
    local lead,trail=math.floor(sjis/256),sjis%256
    if not(lead>=129 and lead<=159 or lead>=224 and lead<=239)or trail<64 or trail==127 or trail>252 then return 0 end
    local row=(lead-(lead<160 and 129 or 193))*2+33
    local cell;if trail>=159 then row=row+1;cell=trail-126 else cell=trail-(trail>126 and 32 or 31)end
    local at=(2047-(cell*16+y))*256+(row-32)*2
    return 65535-(tonumber(f.bitmap[at])*256+tonumber(f.bitmap[at+1]))
end
function F.pixel(f,sjis,x,y)if x<0 or x>=16 then return false end;return bit.band(F.row(f,sjis,y),bit.rshift(32768,x))~=0 end
function F.ank_row(f,character,y)if y<0 or y>=16 then return 0 end;return 255-tonumber(f.bitmap[(2047-y)*256+character%256])end
function F.ank_pixel(f,character,x,y)if x<0 or x>=8 then return false end;return bit.band(F.ank_row(f,character,y),bit.rshift(128,x))~=0 end
return F
