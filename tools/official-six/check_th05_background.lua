-- 七关MAP完整负载、25×32 WORD缓存、滚动状态和有序硬件请求。
local T=dofile('mod/GAME/original/pc98/th05_background.lua');local ST=dofile('mod/GAME/original/pc98/th05_stage.lua');local A=dofile('mod/GAME/original/pc98/assets.lua');local ffi=require('ffi')
local function w(...)local a={...};local q=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do q[i-1]=n%65536 end;return ffi.string(q,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local loader=ST.new()
if arg[1]=='--export'then for id=0,6 do for _,kind in ipairs({'MAP','STD'})do local raw=A.read(loader.assets,string.format('a2/ST%02d.%s',id,kind));local f=assert(io.open(string.format('%s/ST%02d.%s',arg[2],id,kind),'wb'));f:write(raw);f:close()end end;return end
local function state(s)
    local ring={};for row=0,24 do for col=0,31 do ring[#ring+1]=s.ring[row][col]end end
    return w(unpack(ring))..string.char(s.current_advance)..w(s.line_on_page[0],s.line_on_page[1])..string.char(s.previous_advance)..w(s.tile_row)..string.char(s.fraction,s.speed)..w(s.scroll_line,s.last_delta)..string.char(s.scroll_active)..w(s.map_cursor)..string.char(s.row_in_section%256)..w(s.speed_cursor)
end
for id=0,6 do
    local raw=A.read(loader.assets,string.format('a2/ST%02d.MAP',id));local stage=ST.load(loader,id);local previous={}
    for row=0,24 do previous[row]={};for col=0,31 do previous[row][col]=(row*221+col*73+id*19)%65536 end end
    local s=T.new(raw,stage,previous);local data=s.map.header..s.map.data..state(s);io.write(u32(#data),data)
    local finished
    for frame=0,49999 do
        local events={};s.scroll_active=frame%997<17 and 0 or 1
        if frame%41==0 then T.set_tile(s,frame*17%8192,frame*29%5888,frame*177%65536)end
        T.advance(s,{stage_id=id,page_back=frame%2},function(kind,p)
            if kind=='graph_scroll'then events[#events+1]='g'..w(p)elseif kind=='egc_start'then events[#events+1]='s'elseif kind=='egc_off'then events[#events+1]='e'else events[#events+1]='t'..w(p.line,p.height)end
        end)
        local data=state(s)..table.concat(events);io.write(u32(#data),data)
        if s.speed==0 then finished=finished or frame;if frame-finished>=64 then break end end
        assert(frame<49999,'TH05滚动未抵达原速度零终止')
    end
end
