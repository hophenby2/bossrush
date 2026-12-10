-- 原道具池、奖励和水花的逐帧物理记录；绘制端只记录明确服务请求。
local I=dofile('mod/GAME/original/pc98/th05_items.lua');local P=dofile('mod/GAME/original/pc98/th05_player.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local Perf=dofile('mod/GAME/original/pc98/th05_playperf.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local function item(e)return string.char(e.flag,e.unused)..w(e.x,e.y,e.px,e.py,e.vx,e.vy)..string.char(e.type,e.unknown)..w(e.patnum,e.pulled)end
for series=0,7 do
    local m=I.new();local p=P.new();p.shot_level=0;p.power=({0,127,128,119,6,128,128,128})[series+1];p.lives=({1,98,99,255})[series%4+1]
    m.spawned,m.collected,m.extend_points,m.total_points,m.max_points,m.stage_points,m.playperf_raise,m.extends=65530,65531,99,65530,65529,254,30,series%2
    local c={items_pull_to_player=1,dream=series*19,score_delta=4294901760,playperf=Perf.initial[series%5],playperf_min=Perf.minimum[series%5],playperf_max=Perf.maximum[series%5],pointnum_times_2=1,item_point_score_at_full_dream=12345,bullet_clear_time=0,overlay_popup_id_new=0,overlay2=0x1234,overlay_popup_func=0x7459,scroll_active=0,scroll_line=0}
    for i=0,39 do local e=m.entities[i];e.flag=series%2==0 and 0 or i%3;e.unused=i*3%256;e.x,e.y,e.px,e.py,e.vx,e.vy=i*139-128,i*151-128,i*23,i*29,i-20,-48;e.type,e.unknown,e.patnum,e.pulled=i%7,i*7%256,36+i%7,i%2 end
    I.initialize(m,c,function()return series*47 end)
    local bytes={};for i=0,255 do bytes[i+1]=(i*73+19)%256 end;local random=M.random(bytes,254)
    for frame=0,1023 do
        local events={}
        local function out(kind,v)
            local tag=({sound='e',hud_dream='h',hud_lives='l',hud_bombs='b',hud_point_items='i'})[kind]
            if tag then events[#events+1]=tag..w(v)
            elseif kind=='pointnum'then events[#events+1]='n'..string.char(v.yellow and 1 or 0,c.pointnum_times_2)..w(v.x,v.y,v.points)
            elseif kind=='grcg_color'then events[#events+1]='c'..string.char(v)
            elseif kind=='splash_dot'then events[#events+1]='d'..w(v.left,v.top)
            elseif kind=='item_sprite'then events[#events+1]='r'..w(v.left,v.top,v.pattern)end
        end
        p.x,p.y=frame*29%6144,frame*37%5888;p.miss_time=frame%53<8 and 32 or 0;c.items_pull_to_player=frame%113<31 and 1 or 0;c.scroll_active=math.floor(frame/37)%2;c.scroll_line=frame%400
        if frame%19==0 then local e=m.entities[frame%40];if e.flag==1 then p.x,p.y=e.x,e.y end end
        I.add(m,c,frame*67%6400-128,frame*71%6144-128,frame%9==7 and 255 or frame%7)
        if frame%127==0 then I.miss_add(m,p,random)end
        if frame%17==0 then
            local e=m.entities[39];e.type,e.x,e.y=math.floor(frame/17)%7,frame*23%6144,frame*31%5888
            p.power=({127,118,128,6})[math.floor(frame/17)%4+1];p.power_overflow=math.floor(frame/17)%43;c.dream=({0,127,128})[math.floor(frame/17)%3+1]
            I.collect(m,e,p,c,out)
        end
        I.update(m,p,c,out);if frame%4==0 then I.render(m,c,out)end
        local width,height=I.invalidate(m,function(v)events[#events+1]='t'..w(v.x,v.y,v.width,v.height)end)
        local body={};for i=0,39 do body[#body+1]=item(m.entities[i])end
        for i=0,7 do local s=m.splashes[i];body[#body+1]=string.char(s.flag,s.time)..w(s.x,s.y,s.radius,s.previous_radius)end
        body[#body+1]=string.char(m.splash_last_id,m.drop_cycle,m.playperf_raise,m.extends,m.stage_points,c.dream,p.power,p.shot_level,p.lives,p.bombs,c.playperf,c.items_pull_to_player,c.pointnum_times_2,c.bullet_clear_time,c.overlay_popup_id_new)
        body[#body+1]=w(p.power_overflow,m.spawned,m.collected,m.extend_points,m.total_points,m.max_points,m.dream_score,c.overlay2,random.cursor,m.draw_x,m.draw_y,width,height)..u32(c.score_delta)..table.concat(events)
        local data=table.concat(body);io.write(u32(#data),data)
    end
end
