-- port64/registration_render.cpp：可见80×25字符/属性双库及双字节字形左右半部。
local ffi,bit=require('ffi'),require('bit')
local Font=dofile('mod/GAME/original/pc98/th04_font.lua')
local T={}
function T.new()return{codes=ffi.new('uint16_t[2000]'),attributes=ffi.new('uint16_t[2000]')}end
local function store(t,at,code,attribute)
    assert(at>=0 and at<2000,'TH04可见文本写入越界');t.codes[at],t.attributes[at]=code%65536,attribute%65536
end
function T.character(t,column,row,character,attribute)
    local at=row*80+column;local high=math.floor(character/256)
    if high~=0 then
        if high>=128 then
            local trail=character%256;local converted=(high*2%256)*256+trail;local carry=0
            if trail<159 then converted=converted+65247+(trail<128 and 1 or 0);carry=converted>65535 and 1 or 0;converted=converted%65536 end
            character=bit.band((converted-57342-carry)%65536,32639)
        end
        character=character%256*256+(math.floor(character/256)-32)%256
        store(t,at,character,attribute);at=at+1;character=bit.bor(character,128)
    end
    store(t,at,character,attribute)
end
function T.gaiji(t,column,row,glyph,attribute)
    local code=glyph%128*256+86+math.floor(glyph/128);local at=row*80+column
    store(t,at,code,attribute);store(t,at+1,bit.bor(code,32768),attribute)
end
function T.string(t,column,row,text,attribute)
    for i=1,#text do local glyph=text:byte(i);if glyph==0 then break end;T.gaiji(t,column+(i-1)*2,row,glyph,attribute)end
end
function T.sjis(t,column,row,text,attribute)
    local at,i=row*80+column,1
    while i<=#text do
        local lead=text:byte(i);i=i+1;if lead==0 then break end
        if lead<=128 or lead>159 and lead<=223 then store(t,at,lead,attribute);at=at+1
        else
            local trail=text:byte(i)or 0;i=i+1;local converted=lead*2%256*256+trail;local carry=0
            if trail<159 then converted=converted+65247+(trail<128 and 1 or 0);carry=converted>65535 and 1 or 0;converted=converted%65536 end
            converted=bit.band(converted,65280)+(converted-254-carry)%256;converted=bit.band(converted,32639)
            local code=math.floor(converted/256)+converted%256*256;store(t,at,code,attribute);store(t,at+1,bit.bor(code,128),attribute);at=at+2
        end
    end
end
function T.copy(t)
    local out=T.new();ffi.copy(out.codes,t.codes,4000);ffi.copy(out.attributes,t.attributes,4000);return out
end
function T.overlay(t,rgba,gaiji,font,blink,cutout)
    assert(#gaiji>=32,'TH04外字库头缺失');local base=32+gaiji:byte(29)+gaiji:byte(30)*256;assert(#gaiji-base>=8192,'TH04外字库被截断')
    local right,previous=false,0
    for cell=0,1999 do
        if cell%80==0 then right=false end
        local code,attribute=tonumber(t.codes[cell]),tonumber(t.attributes[cell]);local column=code%128;local custom=column==86 or column==87;local jis=math.floor(code/256)%128
        local standard=not custom and column>=1 and column<=94 and jis>=33 and jis<=126;local kanji=custom or standard
        if not kanji then right=false end;if right and bit.band(code,32639)~=bit.band(previous,32639)then right=false end
        local glyph=custom and math.floor(code/256)%128+(column-86)*128 or 0
        local color=4278190080+(bit.band(attribute,64)~=0 and 255 or 0)+(bit.band(attribute,128)~=0 and 65280 or 0)+(bit.band(attribute,32)~=0 and 16711680 or 0)
        for y=0,15 do
            local mask=0
            if bit.band(attribute,1)~=0 then
                if custom and bit.band(code,65280)~=0 then mask=gaiji:byte(base+glyph*32+y*2+(right and 1 or 0)+1)
                elseif standard then
                    local row=column+32;local lead=math.floor((row-33)/2)+(row<95 and 129 or 193)
                    local trail=row%2==1 and jis+31+(jis>=96 and 1 or 0)or jis+126
                    local dots=Font.row(font,lead*256+trail,y);mask=right and dots%256 or math.floor(dots/256)
                else mask=Font.ank_row(font,code%256,y)end
            end
            if bit.band(attribute,2)~=0 and not blink then mask=0 end;if bit.band(attribute,4)~=0 then mask=bit.bxor(mask,255)end
            for x=0,7 do if bit.band(mask,bit.rshift(128,x))~=0 then rgba[(math.floor(cell/80)*16+y)*640+cell%80*8+x]=cutout and 0 or color end end
        end
        previous=code;right=kanji and bit.band(code,65280)~=0 and not right
    end
end
return T
