local O=dofile('mod/GAME/original/pc98/th05_overlay.lua');local H=dofile('mod/GAME/original/pc98/th05_hud.lua');local Score=dofile('mod/GAME/original/pc98/th05_score.lua');local ffi=require('ffi')
local function w(...)local v={...};local a=ffi.new('uint16_t[?]',#v);for i,n in ipairs(v)do a[i-1]=n%65536 end;return ffi.string(a,#v*2)end
local function d(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
for series=0,13 do
    local g=O.new();local s=Score.new();local h=H.new(s);local c={null_near=0x192e,stage_id=series%7,resident={demo_num=({0,1,5})[series%3+1]},overlay1=O.enter,overlay2=0x192e,overlay_popup_id_new=0,overlay_popup_bonus=0,stage_title=string.rep('\130\160',series+3),stage_bgm_title=string.rep('A',series+5),boss_bgm_title=string.rep('\130\162',series+1),scroll_line=0,scroll_active=1}
    for frame=0,1023 do
        if frame==400 then c.overlay1=O.bgm elseif frame==800 then c.overlay1=O.leave end
        if frame%113==0 then c.overlay_popup_id_new=math.floor(frame/113)%5;c.overlay2=O.popup end
        c.overlay_popup_bonus=(frame*1234567+series)%4294967296;c.scroll_line=frame*7%400;c.scroll_active=frame%97<91 and 1 or 0
        local events={};local out;out=function(kind,v)
            if kind=='gaiji_char'then events[#events+1]='c'..w(v.x,v.y,v.glyph,v.attribute)
            elseif kind=='sjis_char'then events[#events+1]='k'..w(v.x,v.y,v.character,v.attribute)
            elseif kind=='gaiji_string'or kind=='sjis_string'then events[#events+1]=(kind=='gaiji_string'and'g'or'j')..w(v.x,v.y,v.attribute,#v.bytes)..v.bytes
            elseif kind=='hud_points'then H.points_number(h,v.x,v.y,v.points,out)
            elseif kind=='bb_text'then events[#events+1]='b'..w(v.left,v.top,v.sprite)
            elseif kind=='grcg_mode'then events[#events+1]='M'..w(v)
            elseif kind=='grcg_color'then events[#events+1]='C'..w(v)
            elseif kind=='grcg_off'then events[#events+1]='O'else error(kind)end
        end
        O.render(g,c,out);local invalid={};O.invalidate(g,c,function(v)invalid[#invalid+1]='i'..w(v.x,v.y,v.width,v.height)end)
        local body={string.char(g.fade,g.boss_frame,g.popup_frame,g.dissolve)..w(g.stage_length,g.stage_bgm_length,g.boss_length,g.popup_length)..string.char(g.popup_id,g.reached)}
        for i=0,13 do body[#body+1]=string.char(g.shift[i])end
        body[#body+1]=w(g.left,g.dest,c.overlay1,c.overlay2)..string.char(g.titles_frame);for i=0,8 do body[#body+1]=string.char(s.row[i])end
        body[#body+1]=table.concat(events)..table.concat(invalid);local data=table.concat(body);io.write(d(#data),data)
    end
end
