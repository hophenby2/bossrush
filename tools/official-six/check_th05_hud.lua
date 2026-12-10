local H=dofile('mod/GAME/original/pc98/th05_hud.lua');local S=dofile('mod/GAME/original/pc98/th05_score.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
for series=0,7 do
    local s=S.new();local h=H.new(s);local resident={};for i=0,7 do s.digits[i]=(i+series)%10;s.hiscore[i]=(i+series+1)%10;resident[i]=(i+series+2)%10 end
    s.digits[7]=({0,9,96,255})[series%4+1];local c={overlay_popup_id_new=3,overlay2=0x1234,overlay_popup_func=0x7459,bullet_clear_time=0,dream=0,stage_graze=0,character=0,rank=0}
    for frame=0,511 do
        local events={};local function out(kind,v)
            if kind=='gaiji_char'then events[#events+1]='c'..w(v.x,v.y,v.glyph,v.attribute)
            else events[#events+1]=(kind=='gaiji_string'and'g'or'j')..w(v.x,v.y,v.attribute,#v.bytes)..v.bytes end
        end
        if frame%101==0 then s.delta=({0,1,31,32,195552,4294967295,65536})[(math.floor(frame/101)+series)%7+1];s.frame_delta=series%2*65536+frame%65536 end
        c.dream=frame%129;c.character=frame%4;c.rank=frame%5;c.stage_graze=frame*131%65536
        local p={lives=(frame+series)%256,bombs=(frame*3+series)%256,power=frame%129,shot_level=frame%10};local items={stage_points=frame%256,extend_points=frame*139%65536}
        if frame%32==0 then H.put(h,p,items,c,s,out)else H.lives(p.lives,out);H.bombs(p.bombs,out);H.points(h,items,out);H.dream(h,c,out);H.graze(h,c.stage_graze,out);H.power(h,p,out)end
        S.update(s,c,out);H.hp_update(h,frame%167-15,128,out)
        H.number(h,5,7,frame*257%65536,161,out);H.points_number(h,7,9,(frame*1234567+series)%4294967296,out)
        if frame==511 then S.reset(s,resident)end
        local body={};for _,d in ipairs({s.digits,s.hiscore,resident})do for i=0,7 do body[#body+1]=string.char(d[i])end end
        body[#body+1]=u32(s.delta)..u32(s.frame_delta)..string.char(s.hiscore_popup_shown,h.dream_prev,c.bullet_clear_time,c.overlay_popup_id_new)..w(c.overlay2,h.hp_prev)
        for i=0,8 do body[#body+1]=string.char(s.row[i])end
        body[#body+1]=table.concat(events);local data=table.concat(body);io.write(u32(#data),data)
    end
end
