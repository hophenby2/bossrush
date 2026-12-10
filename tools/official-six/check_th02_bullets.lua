local B=dofile('mod/GAME/original/pc98/th02_bullets.lua')
local M=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit')
local frames=tonumber(arg[1])or 4096;local m=B.new();local irand=M.irand();local bytes={};for i=0,255 do bytes[i+1]=(i*17+23)%256 end;local random=M.random(bytes)
local groups={0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31,32,33,34,35,36,37,38,39,127,128,129,130,131,132,133,134,135,136,255}
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local function pool()
    local h=2166136261
    for i=0,149 do local b=m.entities[i];h=update(update(h,b.flag%256),b.size_type%256)
        for page=0,1 do h=word(word(h,b.pos[page].x),b.pos[page].y)end
        h=word(word(h,b.vx),b.vy)
        for _,n in ipairs({b.patnum,b.group,b.angle,b.speed,b.u1,b.padding})do h=update(h,n%256)end
    end;return h
end
local cases=0;io.stdout:setvbuf('line')
for rank=0,4 do for _,perf in ipairs({-6,0,8,24})do for effects=0,1 do
    local c={rank=rank,playperf=perf,reduce_effects=effects==1};B.init(m,c,function()return irand:next()end)
    local sparks_hash=2166136261;for i=0,63 do local s=m.spark_defaults[i];for _,n in ipairs({s.angle,s.speed,s.render_as})do sparks_hash=update(sparks_hash,n)end end
    for frame=0,frames-1 do
        c.page_back,c.scroll_line,c.stage_frame=frame%2,frame%400,frame;c.player_x,c.player_y=40+math.floor(frame/32)*47%330,32+math.floor(frame/64)*67%280
        c.bombing=frame%193>=185;m.player_is_hit=false;local event_hash,count=2166136261,0
        local function event(...)
            local q={...};for i=1,5 do event_hash=word(event_hash,q[i]or 0)end;count=count+1
        end
        local function sink(kind,q)
            if kind=='invalidate'then event(1,q.x,q.y,q.width,q.height)
            elseif kind=='grcg'then event(2,q)elseif kind=='grcg_off'then event(3)
            elseif kind=='pellet_draw'then event(4,q.x,q.y)elseif kind=='bullet_draw'then event(5,q.x,q.y,q.patnum)else error(kind)end
        end
        B.invalidate(m,c,sink)
        if frame%11==0 then B.set_stack_multiplier(m,math.floor(frame/11)%4)end
        if frame%13==0 then local n=math.floor(frame/13);m.special.u1,m.special.u2,m.special.u3=n%33-16,n%129-64,n%5==0 and 256 or n%9-1 end
        if frame%17==0 then B.clear(m,c,sink)end
        if frame%3==0 then
            local group=groups[math.floor(frame/3)%51+1];local x,y,angle,speed=frame*29%440,frame*17%400,frame*31%256,math.floor(frame/3)%128
            B.add(m,1,x,y,angle,group,0,speed,c,random);B.add(m,2,440-x,400-y,angle,group,80+frame%7,speed,c,random)
        end
        B.update(m,c,sink)
        print(cases,frame,pool(),event_hash,count,m.player_is_hit and 1 or 0,random.cursor,random.samples,m.base_speed,m.base_stack,m.stack,m.slow_skip,sparks_hash,irand.seed,m.screen_left,m.screen_top)
    end;cases=cases+1
end end end
