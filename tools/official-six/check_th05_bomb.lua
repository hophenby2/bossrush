-- 四种Bomb控制和原表现值BYTE分支；绘制为明确请求服务。
local B=dofile('mod/GAME/original/pc98/th05_bomb.lua');local P=dofile('mod/GAME/original/pc98/th05_player.lua');local Perf=dofile('mod/GAME/original/pc98/th05_playperf.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
if arg[1]=='--perf'then for value=0,255 do for _,bound in ipairs({0,16,24,44,48,32,127,128,255})do for _,delta in ipairs({0,1,2,4,127,128,255})do io.write(string.char(Perf.lower(value,delta,bound),Perf.raise(value,delta,bound)))end end end;return end
for character=0,3 do for _,stage in ipairs({0,5,6})do for rank=0,4 do
    local p=P.new();local b=B.new();p.miss_time=({0,1,32,33,40})[rank+1];p.bombs=3;p.hit=1;p.respawn_time=72
    b.active,b.frame=rank%2,rank*53
    local c={character=character,stage_id=stage,boss_phase=0,playperf=255,playperf_min=Perf.minimum[rank],dream=128,palette_tone=100,palette_changed=0,bullet_clear_time=0,items_pull_to_player=0,scroll_active=1,scroll_line=123,bg_bombing=0x1234,bg_bombing_func=0x4321,null_near=0x192e,tiles_bb_seg=0x1111,bb_playchar_seg=0x2222,tiles_bb_color=7,resident={bombs_used=254}}
    for frame=0,255 do
        local events={};c.boss_phase=math.floor(frame/53)%3;c.palette_changed=0;c.scroll_line=frame%400;b.disabled=frame%97<3 and 1 or 0
        local function out(kind,p)
            if kind=='bomb_draw'then events[#events+1]='d'..w(p.character,p.frame)
            else events[#events+1]=(kind=='sound'and'e'or kind=='hud_bombs'and'b'or kind=='hud_dream'and'h'or kind=='graph_scroll'and'g'or't')..w(p)end
        end
        if frame%128==127 then B.reset(b,c)end
        if frame%61==0 then p.bombs=frame%6;p.miss_time=frame%41;p.hit=1;p.respawn_time=72 end
        if frame%37==0 then B.start(b,p,c,out)end
        if b.active~=0 then B.update(b,c,out)end
        local data=string.char(b.active,b.frame,b.disabled,p.bombs,p.invincibility,p.respawn_time,p.hit,p.miss_time,c.dream,c.bullet_clear_time,c.items_pull_to_player,c.scroll_active,c.playperf,c.palette_changed)..w(c.palette_tone,c.bg_bombing,c.tiles_bb_seg)..string.char(c.tiles_bb_color,c.resident.bombs_used)..table.concat(events)
        io.write(ffi.string(ffi.new('uint32_t[1]',#data),4),data)
    end
end end end
