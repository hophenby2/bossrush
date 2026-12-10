-- TH05 MAP、tile/fill_initial.asm、scroll/driver.cpp及ring_update.cpp。
-- 原25×32 WORD缓存只更新前24可见列，STD地图下标已经预乘2。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local T={}
local function byte(data,at)return assert(data:byte(at%65536+1),'TH05背景访问越过装载范围：'..at)end
local function word(data,at)return byte(data,at)+byte(data,at+1)*256 end
function T.map(raw)
    local size=word(raw,0);assert(size>0 and size%320==0 and size<=10240 and #raw>=size+8,'TH05 MAP区段范围无效')
    return{size=size,header=raw:sub(1,8),data=raw:sub(9,size+8),section_count=size/320}
end
local function copy_row(s,row,section_index,source_row)
    local section=byte(s.standard.data,section_index);assert(section%2==0 and section<64,'TH05预乘地图索引越过原32槽')
    local at=section/2*320+source_row*64
    for col=0,23 do s.ring[row][col]=word(s.map.data,at+col*2)end
end
function T.new(raw,standard,previous_ring)
    local s={map=T.map(raw),standard=standard,ring=previous_ring or{},map_cursor=standard.map_cursor,speed_cursor=standard.speed_cursor,row_in_section=0,tile_row=0,
        current_advance=0,previous_advance=0,fraction=0,speed=standard.initial_speed,scroll_line=0,last_delta=0,scroll_active=1,line_on_page={[0]=0,[1]=0}}
    for row=0,24 do if not s.ring[row]then s.ring[row]={};for col=0,31 do s.ring[row][col]=0 end end end
    T.fill(s);return s
end
function T.fill(s)
    for section=0,4 do for row=0,4 do copy_row(s,(4-section)*5+row,s.map_cursor-4+section,row)end end
end
function T.advance(s,c,out)
    assert(type(out)=='function'and(c.page_back==0 or c.page_back==1),'TH05滚动缺少原页/绘制服务')
    if c.stage_id==5 then s.scroll_active=0 end
    s.line_on_page[c.page_back]=s.scroll_line
    if s.previous_advance~=0 and s.scroll_active~=0 and c.stage_id~=5 then out('graph_scroll',s.scroll_line)end
    s.last_delta=0;s.fraction=(s.fraction+s.speed)%256
    if s.fraction>=16 then
        local advance=math.floor(s.fraction/16);s.scroll_line=M.word(s.scroll_line-advance);if s.scroll_line<0 then s.scroll_line=M.word(s.scroll_line+400)end
        s.current_advance,s.fraction,s.last_delta=advance,s.fraction%16,advance*16
    end
    if s.current_advance==0 and s.previous_advance==0 or s.speed==0 then return end
    local row=math.floor((s.scroll_line%65536)/16)
    if row~=s.tile_row then
        s.tile_row=row;s.row_in_section=(s.row_in_section-1+128)%256-128
        if s.row_in_section<0 then
            s.row_in_section,s.map_cursor,s.speed_cursor=4,(s.map_cursor+1)%65536,(s.speed_cursor+1)%65536;s.speed=byte(s.standard.data,s.speed_cursor)
            if s.speed==0 then s.scroll_line,s.previous_advance,s.current_advance=0,0,0;return end
        end
        assert(s.ring[row],'TH05滚动行越过25行原缓存');copy_row(s,row,s.map_cursor,s.row_in_section)
    end
    local previous=s.previous_advance;s.previous_advance=s.current_advance;s.current_advance=(s.current_advance+previous)%256
    if c.stage_id==5 or s.scroll_active==0 then s.current_advance=0;return end
    out('egc_start');out('tile_strip',{line=s.scroll_line,height=s.current_advance});s.current_advance=0;out('egc_off')
end
function T.set_tile(s,x,y,offset)
    local px=math.floor(M.word(x)/16);local top=math.floor(M.word(y+256)/16);top=M.word(top+s.scroll_line)
    if top<0 then top=top+400 elseif top>=400 then top=top-400 end
    local row=top<0 and math.ceil(top/16)or math.floor(top/16);local col=px<0 and math.ceil(px/16)or math.floor(px/16)
    assert(s.ring[row]and col>=0 and col<32,'TH05地图写入越过原缓存拥有范围');s.ring[row][col]=offset%65536
end
return T
