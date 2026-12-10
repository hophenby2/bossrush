-- TH02 tile.cpp：24×25字节图块环、脏标记与逐行滚动。保留原负top写入相邻已拥有全局的别名。
local W=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit');local T={}
-- 原MAIN DS:4DF6新行24、4E0E模式、4E0F图块环600、5067未用、5068脏标记600、52C0列24、52D8全量。
local MODE,RING,DIRTY,COLUMNS,ALL=24,25,626,1226,1250
function T.new()
    local m={bytes={},copy_top=0,copy_height=0};for i=0,1250 do m.bytes[i]=0 end;return m
end
local function owned(m,at,value)
    assert(at>=0 and at<=1250,'TH02原图块写入越过明确拥有的全局：'..at);m.bytes[at]=value%256
end
function T.mode(m,c)m.bytes[MODE]=c.tile_mode end
local function map_image(stage,row,col)
    local section=assert(stage.data.map[math.floor(row/8)],'TH02地图顺序游标越界');return assert(assert(stage.sections[section],'TH02地图段缺失')[row%8][col])
end
function T.initialize(m,stage,c,o)
    T.mode(m,c);m.bytes[ALL]=0;m.map_row=23
    for y=0,23 do for x=0,23 do local image=map_image(stage,y,x);owned(m,RING+(23-y)*24+x,image);o('tile_initial',{page=1,x=32+x*16,y=368-y*16,image=image})end end
    T.render_all(m,c,o,0)
end
function T.invalidate(m,c,left,top,width,height)
    T.mode(m,c);if m.bytes[MODE]==2 then return end
    local right=bit.arshift(W.word(W.word(width-1)+left),4)-2;left=bit.arshift(left,4)-2
    local screen_top=W.word(top+c.scroll_line);if screen_top>=400 then screen_top=W.word(screen_top-400)end
    -- 原cmp ax,0 / jae没有负数回卷；保留真实连续全局中的写入别名。
    local bottom=W.word(W.word(height-1)+screen_top);top=W.word(bit.band(screen_top,0xfff0))
    local x=left;local offset=W.word(x*25);local guard=0
    while x<=right do
        if x>=0 and x<24 then
            local y=top
            repeat
                local yt=y;if yt>=400 then yt=W.word(yt-400)end
                owned(m,DIRTY+W.word(offset+bit.arshift(yt,4)),1);y=W.word(y+16);guard=guard+1;assert(guard<131072,'TH02原失效循环未结束')
            until y>bottom
            owned(m,COLUMNS+x,1)
        end;x=W.word(x+1);offset=W.word(offset+25);guard=guard+1;assert(guard<131072,'TH02原失效横向循环未结束')
    end;c.tile_mode=m.bytes[MODE];c.tiles_all=m.bytes[ALL]~=0
end
function T.render(m,c,o)
    T.mode(m,c);m.bytes[ALL]=c.tiles_all and 1 or 0;local mode=m.bytes[MODE]
    if mode==0 then o('grcg',0)end
    if mode==0 or mode==1 then
        for x=0,23 do if m.bytes[ALL]==1 or m.bytes[COLUMNS+x]~=0 then for y=0,24 do if m.bytes[ALL]==1 or m.bytes[DIRTY+x*25+y]~=0 then
            o(mode==1 and 'tile_copy'or 'tile_clear',{x=32+x*16,y=y*16,image=m.bytes[RING+y*24+x]})
        end end end end
    end
    if mode==0 then o('grcg_off')end
    for i=DIRTY,ALL do m.bytes[i]=0 end;c.tiles_all=false
end
function T.render_all(m,c,o,page)
    T.mode(m,c);m.copy_top,m.copy_height=0,16;o('egc_start_noframe')
    if m.bytes[MODE]==1 then for y=0,24 do for x=0,23 do o('tile_lines',{page=page,x=32+x*16,y=y*16,image=m.bytes[RING+y*24+x],source_y=0,height=16})end end
    else o('grcg',0);o('box8',{left=32,top=16,right=416,bottom=384,page=page});o('grcg_off')end;o('egc_off')
end
function T.scroll(m,stage,clock,c,o)
    if clock.speed_this_frame==0 or clock.done then return end
    local line,row=clock.line,clock.map_row;local ring=math.floor(line/16)
    if m.map_row~=row then m.map_row=row; for x=0,23 do local image=map_image(stage,row,x);owned(m,RING+ring*24+x,image);owned(m,x,image)end end
    m.copy_top,m.copy_height=clock.tile_line,clock.speed_this_frame
    for _,page in ipairs({c.page_back,c.page_front})do for step=0,page==c.page_front and 24 or 23 do
        -- 原第二页反向循环额外绘制x=-1，图块来自copy_height高字节0，位于TRAM遮住的边栏。
        local x=page==c.page_front and 23-step or step;local image=x<0 and 0 or m.bytes[x]
        o('tile_lines',{page=page,x=32+x*16,y=line,image=image,source_y=m.copy_top,height=m.copy_height})
    end end
end
function T.set_both(m,c,x,y,image,o)
    local row,col=bit.arshift(y,4),bit.arshift(W.word(x-32),4);owned(m,RING+row*24+col,image);m.copy_top,m.copy_height=0,16;o('egc_start_noframe')
    for _,page in ipairs({c.page_front,c.page_back})do o('tile_lines',{page=page,x=x,y=row*16,image=image,source_y=0,height=16})end;o('egc_off')
end
T.offsets={mode=MODE,ring=RING,dirty=DIRTY,columns=COLUMNS,all=ALL};return T
