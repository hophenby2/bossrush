-- TH02 main_01a.cpp::stage_loop与tile.cpp：原双页滚动、地图终止及帧末时钟。
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local C={}
local intervals={4,4,4,1,1,2};local mid_rows={116,80,103,944,-1,200}
function C.new(stage,map_length)
    local m={resident_frame=0};C.load(m,stage,map_length);return m
end
function C.load(m,stage,map_length)
    assert(stage>=0 and stage<=5 and map_length>0 and map_length<=320,'TH02关卡时钟参数越界')
    m.stage,m.map_length,m.midboss_row=stage,map_length,mid_rows[stage+1]
    -- stage_init末尾明确显示1页、访问0页；stage_loop局部两页滚动量均为0。
    m.page_back,m.page_front,m.lines,m.line,m.previous_line=0,1,{[0]=0,[1]=0},0,0
    m.speed,m.interval,m.cycle,m.speed_this_frame=stage==3 and 2 or 1,intervals[stage+1],0,0
    m.done,m.rows,m.row_pending,m.map_row,m.tile_line,m.stage_frame,m.line_vo=false,0,0,23,0,0,0
end
function C.begin(m)m.previous_line=m.line;m.line=m.lines[m.page_back]end
function C.take_spawn(m)local pending=m.row_pending~=0;m.row_pending=0;return pending end
function C.scroll(m)
    assert(m.interval>=1 and m.interval<256,'TH02滚动间隔必须为非零BYTE')
    m.speed_this_frame=0;m.line=m.previous_line
    if not m.done and m.cycle%m.interval==0 then m.line=M.word(m.line-m.speed);if m.line<0 then m.line=M.word(m.line+400)end;m.speed_this_frame=m.speed end
    m.lines[m.page_back]=m.line
end
function C.finish(m,p,playperf_max,on_row,after_flip)
    local skip_cycle=false
    if m.speed_this_frame~=0 then
        m.line_vo=(m.line*40)%65536
        if m.line%8==0 then m.rows=M.word(m.rows+1);m.row_pending=1 end
        m.tile_line=M.byte(m.tile_line-m.speed)
        if m.tile_line<0 then
            m.tile_line=M.byte(m.tile_line+16);m.map_row=(m.map_row+1)%65536
            if math.floor(m.map_row/8)>=m.map_length then m.done=true
            elseif on_row then on_row(m)end
        end
        if m.done then m.line=M.word(m.line+1);skip_cycle=true end
    end
    if not skip_cycle then m.cycle=(m.cycle+1)%256 end
    m.page_front,m.page_back=m.page_back,1-m.page_back
    if after_flip then after_flip(m)end
    m.resident_frame,m.stage_frame=(m.resident_frame+1)%4294967296,(m.stage_frame+1)%4294967296
    if p then C.raise_performance(m,p,playperf_max)end
end
function C.raise_performance(m,p,playperf_max)
    if m.stage_frame%1800==1500 then assert(playperf_max,'TH02缺少原表现值上限');if playperf_max>p.playperf then p.playperf=M.word(p.playperf+1)end end
end
return C
