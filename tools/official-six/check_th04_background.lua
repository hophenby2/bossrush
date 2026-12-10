local A=dofile('mod/GAME/original/pc98/assets.lua')
local T=dofile('mod/GAME/original/pc98/th04_background.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local a=A.new(4)
local function ring(s)local w=W.writer();for row=0,24 do for col=0,23 do w:word(s.ring[row][col])end end;return W.hex(w)end
local function pixels(s)local w=W.writer();for i=0,47 do w:word(T.draw_image_at(s,i*73%384,i*139%400))end;return W.hex(w)end
for stage=0,6 do
    local name='a1/ST0'..stage;local s=T.new(A.read(a,name..'.MAP'),A.read(a,name..'.STD'));local stopped,done=0,false
    for f=0,32767 do
        local out={'F',stage,f,s.scroll_line,s.display_line,s.speed,s.section_cursor,s.row_in_section,s.fraction,s.last_delta,s.required_image_count,ring(s),pixels(s)}
        for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;print(table.concat(out,' '))
        if s.speed==0 then stopped=stopped+1;if stopped==64 then done=true;break end end
        T.begin_frame(s);if f%137==0 then T.set_tile(s,f*73%5888,f*13%5632,f*7%64)end;T.update(s,f%191<143)
    end
    assert(done,'滚动未完成');T.release_finished_streams(s);print(table.concat({'R',stage,s.streams_released and 1 or 0,ring(s),pixels(s)},' '))
end
for _,name in ipairs({'ST00','ST10','ST01','ST02','ST03','ST04','ST05','ST06'})do
    local t=T.tiles(A.read(a,'a1/'..name..'.MPN'));local palette,pixels=W.writer(),W.writer();for i=0,47 do palette:byte(t.palette[i])end
    for image=0,t.count-1 do for y=0,15 do for x=0,15 do pixels:byte(T.tile_pixel(t,image,x,y))end end end
    print(table.concat({'P',name,t.count,W.hex(palette),W.hex(pixels)},' '))
end
