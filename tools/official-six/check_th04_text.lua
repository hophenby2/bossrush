local ffi=require('ffi')
local T=dofile('mod/GAME/original/pc98/th04_text.lua')
local H=dofile('mod/GAME/original/pc98/th04_hud.lua')
local F=dofile('mod/GAME/original/pc98/th04_font.lua')
local font=F.new()
local function hex(s)return(s:gsub('.',function(c)return string.format('%02x',c:byte())end))end
if arg[1]=='--export'then
    local A=dofile('mod/GAME/original/pc98/assets.lua');local a=A.new(4);local f=assert(io.open(arg[2]..'/GAMEFT.BFT','wb'));f:write(A.read(a,'a1/GAMEFT.BFT'));f:close();return
end
if arg[1]=='--pixels'then
    local f=assert(io.open(arg[2]..'/GAMEFT.BFT','rb'));local gaiji=f:read('*a');f:close()
    for seed=0,15 do
        local t=T.new();for i=0,255 do T.gaiji(t,i%32*2,math.floor(i/32),i,(i+seed*17)%256)end
        for i,c in ipairs({0x82a0,0x8140,0xe8cb,0x9682,0x97c0,0x8db9,0x8146})do T.character(t,4+i*3,12,c,225-seed%4*32)end
        T.sjis(t,3,14,'ABC \130\160\129\64\151\192 123',225)
        for i=0,15 do T.character(t,i*2+1,2,32,(i*13+seed)%256)end
        local rgba=ffi.new('uint32_t[?]',640*400);for i=0,640*400-1 do rgba[i]=4278190080+17+29*256+41*65536 end
        T.overlay(t,rgba,gaiji,font,seed%2==1)
        local rgb=ffi.new('uint8_t[?]',640*400*3);local bytes=ffi.cast('uint8_t*',rgba)
        for i=0,640*400-1 do rgb[i*3],rgb[i*3+1],rgb[i*3+2]=bytes[i*4],bytes[i*4+1],bytes[i*4+2]end
        local out=assert(io.open(arg[2]..'/lua-'..seed..'.rgb','wb'));out:write(ffi.string(rgb,640*400*3));out:close()
        -- 同一原C++文字覆盖区域必须从前景RGBA中完全挖空，保留未被TRAM遮住的像素。
        local reference=assert(io.open(arg[2]..'/oracle-'..seed..'.rgb','rb'));local expected=reference:read('*a');reference:close()
        local cutout=ffi.new('uint32_t[?]',640*400);for i=0,640*400-1 do cutout[i]=0xff123456 end
        T.overlay(t,cutout,gaiji,font,seed%2==1,true)
        for i=0,640*400-1 do local a,b,c=expected:byte(i*3+1,i*3+3);local untouched=a==17 and b==29 and c==41
            assert(cutout[i]==(untouched and 0xff123456 or 0),'TRAM前景遮罩像素错误：'..seed..'/'..i)
        end
    end;return
end
if arg[1]=='--font'then
    for sjis=0,65535 do local out={};for y=0,15 do out[#out+1]=F.row(font,sjis,y)end;print(table.concat(out,' '))end
    for c=0,255 do local out={};for y=0,15 do out[#out+1]=F.ank_row(font,c,y)end;print(table.concat(out,' '))end;return
end
for line in io.lines(assert(arg[1]))do
    local tokens={};for token in line:gmatch('%S+')do tokens[#tokens+1]=token end
    local function n(at)return assert(tonumber(tokens[at]))end
    local t=T.new()
    if tokens[1]=='H'then
        local board={digits={},hiscore={}};for i=0,7 do board.digits[i],board.hiscore[i]=i%10,(7-i)%10 end
        H.initialize(t,{rank=n(2),character=n(3),scoreboard=board,score={remaining_bombs=n(4),remaining_lives=n(5),stage_point_items_collected=n(6),dream_score=n(7),power=n(9)},bullets={graze=n(8)},shot_level=n(10)})
        H.hp(t,n(11))
    elseif tokens[1]=='G'then T.gaiji(t,n(2),n(3),n(4),n(5))
    elseif tokens[1]=='C'then T.character(t,n(2),n(3),n(4),n(5))
    elseif tokens[1]=='S'then local bytes=tokens[4]:gsub('..',function(pair)local value=assert(tonumber(pair,16));return string.char(value)end);T.sjis(t,n(2),n(3),bytes,n(5))
    else error('文本向量操作无效')end
    print(hex(ffi.string(t.codes,4000)..ffi.string(t.attributes,4000)))
end
