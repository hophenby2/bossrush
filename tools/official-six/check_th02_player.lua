local P=dofile('mod/GAME/original/pc98/th02_player.lua');local S=dofile('mod/GAME/original/pc98/th02_shots.lua');local M=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit')
local frames=tonumber(arg[1])or 1024;local p=P.new();local m=p.shots;local bytes={};for i=0,255 do bytes[i+1]=(i*17+23)%256 end;local random=M.random(bytes)
local keys={0,1,2,4,8,5,9,6,10,3,12,15,0x1000,0x2000,0x4000,0x8000,0x3009,0xf005};local levels={0,1,2,2,3,3,4,4,5,5,6,6,6,7,7,7,8,8,8,8,9}
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local function pool()
    local h=2166136261;for i=0,37 do local b=m.entities[i];h=update(update(h,b.flag),b.age);for page=0,1 do h=word(word(h,b.pos[page].x),b.pos[page].y)end;h=word(word(h,b.vx),b.vy);h=update(update(h,b.patnum),b.from_option and 1 or 0)end
    for i=0,37 do h=update(h,m.frames[i])end;return h
end
local cases=0;io.stdout:setvbuf('line')
for kind=0,2 do for level=0,9 do for effects=0,1 do
    P.setup(p,kind);p.start_bombs,p.power,p.shot_level,p.lives,p.bombs,p.playperf=3,level==9 and 80 or 1+level*8,level,2,3,8;P.stage_position(p)
    local c={reduce_effects=effects==1}
    for frame=0,frames-1 do
        c.page_back,c.scroll_line,c.stage_frame=frame%2,frame%400,frame;c.keys=bit.bor(keys[math.floor(frame/7)%18+1],frame%43<37 and 16 or 0,frame%107==0 and 32 or 0)
        if frame%240==100 then p.hit=1 end;local event_hash,count=2166136261,0
        local function event(...)local q={...};for i=1,6 do event_hash=word(event_hash,q[i]or 0)end;count=count+1 end
        local function sink(kind,q)
            if kind=='invalidate'then event(1,q.x,q.y,q.width,q.height)elseif kind=='draw16'then event(2,q.x,q.y,q.patnum)elseif kind=='draw32'then event(3,q.x,q.y,q.patnum)
            elseif kind=='sound'then event(4,q)elseif kind=='sparks'then event(5,q.x,q.y,q.speed,q.count,q.unused and 1 or 0)
            elseif kind=='hud_lives'then event(9,p.lives)elseif kind=='hud_bombs'then event(10,p.bombs)else error(kind)end
        end
        local host={bomb=function()event(8)end,score_commit=function()event(6)end,miss_items=function(_,x,y,over)event(7,x,y,over and 1 or 0)end,
            power_update=function()p.shot_level=levels[math.floor(p.power/4)+1];event(11,p.power,p.shot_level)end}
        P.invalidate(p,c,sink);P.controls(p,c,random,sink,host);P.update(p,c,sink,host)
        print(cases,frame,pool(),event_hash,count,random.cursor,random.samples,p.x,p.y,p.pos[0].x,p.pos[0].y,p.pos[1].x,p.pos[1].y,p.option[0].x,p.option[0].y,p.option[1].x,p.option[1].y,
            p.patnum,p.option_patnum,p.power,p.shot_level,p.hit,p.invincibility,p.bomb_invincible and 1 or 0,p.miss_active and 1 or 0,p.miss_frame,p.stage_misses,p.total_misses,p.lives,p.bombs,p.playperf,p.quit and 1 or 0,p.cycle1,p.cycle2,p.cooldown1,p.cooldown2,m.param1,m.param2,m.spread,m.option_active and 1 or 0,m.cycle_c)
    end;cases=cases+1
end end end
