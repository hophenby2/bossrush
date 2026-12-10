local S=dofile('mod/GAME/original/pc98/th02_shots.lua');local M=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit')
local frames=tonumber(arg[1])or 2048;local m=S.new();local bytes={};for i=0,255 do bytes[i+1]=(i*17+23)%256 end;local random=M.random(bytes)
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local function pool()
    local h=2166136261
    for i=0,37 do local b=m.entities[i];h=update(update(h,b.flag),b.age)
        for page=0,1 do h=word(word(h,b.pos[page].x),b.pos[page].y)end
        h=word(word(h,b.vx),b.vy);h=update(update(h,b.patnum),b.from_option and 1 or 0)
    end
    for i=0,37 do h=update(h,m.frames[i])end;return h
end
local cases=0;io.stdout:setvbuf('line')
for kind=0,2 do for level=0,9 do for effects=0,1 do
    S.clear(m);m.option_active,m.spread=false,0;if kind==2 then m.option_frames_per_age=3 end
    local c={reduce_effects=effects==1}
    for frame=0,frames-1 do
        c.page_back,c.scroll_line,c.stage_frame=frame%2,frame%400,frame;c.player_x,c.player_y=40+math.floor(frame/32)*47%330,32+math.floor(frame/64)*67%280
        c.option_x,c.option_y=c.player_x-16,c.player_y+16;m.target_left,m.target_top=80+frame%280,frame%97==0 and-1 or 16+frame%200
        local event_hash,count=2166136261,0
        local function event(... )local q={...};for i=1,5 do event_hash=word(event_hash,q[i]or 0)end;count=count+1 end
        local function sink(kind,q)
            if kind=='invalidate'then event(1,q.x,q.y,q.width,q.height)
            elseif kind=='draw16'then event(2,q.x,q.y,q.patnum)elseif kind=='draw32'then event(3,q.x,q.y,q.patnum)else error(kind)end
        end
        S.invalidate(m,c,sink);if frame%271==0 then S.clear(m)end
        if frame%9==0 then
            m.param1=level==9 and(kind==0 and 48 or kind==1 and 52 or 125)or 52;m.param2=level==9 and(kind==0 and 76 or kind==1 and 55 or 59)or 63
            m.spread=math.floor(frame/9)%27;S.fire(m,kind,level,c,random)
        end
        if frame%7==0 then local b=m.entities[math.floor(frame/7)%38];if b.flag==1 then b.age=1+frame%7;b.vx,b.vy=math.floor(b.vx/8),math.floor(b.vy/8)end end
        S.update(m,c,sink)
        print(cases,frame,pool(),event_hash,count,random.cursor,random.samples,m.param1,m.param2,m.option_active and 1 or 0,m.cycle_c,m.shot_slot,m.shot_top_new,m.target_left_unused)
    end;cases=cases+1
end end end
