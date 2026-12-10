local I=dofile('mod/GAME/original/pc98/th02_items.lua');local N=dofile('mod/GAME/original/pc98/th02_pointnums.lua');local Q=dofile('mod/GAME/original/pc98/th02_score.lua');local M=dofile('mod/GAME/original/pc98/th02_math.lua');local bit=require('bit')
local frames=tonumber(arg[1])or 2048;local m=I.new();local score=Q.new();local p={shot_level=0};local bytes={};for i=0,255 do bytes[i+1]=(i*17+23)%256 end;local random=M.random(bytes)
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local function pools()
    local h=2166136261
    for i=0,19 do local e=m.entities[i];h=update(update(h,e.flag),e.type);for page=0,1 do h=word(word(h,e.pos[page].x),e.pos[page].y)end;h=word(word(word(h,e.vy),e.vx),e.age)end
    local n=m.pointnums;h=update(update(h,n.color),n.unused)
    for i=0,19 do h=word(h,n.entities[i].left)end
    for i=0,19 do for page=0,1 do h=word(h,n.entities[i].top[page])end end
    for i=0,19 do h=word(h,n.entities[i].points)end;for i=0,19 do h=update(h,n.entities[i].flag)end;for i=0,19 do h=update(h,n.entities[i].age)end
    return update(update(h,n.op),n.operand)
end
local cases=0;io.stdout:setvbuf('line')
for rank=0,4 do for effects=0,1 do for seed=0,3 do
    p.power,p.power_overflow=({1,69,70,80})[seed+1],0;local c={rank=rank,reduce_effects=effects==1};I.reset(m,c,random);Q.reset(score);score.score=cases%5*100000+99990;Q.extend_init(score)
    for frame=0,frames-1 do
        c.page_back,c.scroll_line=frame%2,frame%400;p.x,p.y=40+math.floor(frame/32)*47%330,16+math.floor(frame/64)*67%300;p.hit=frame%193>=185 and 1 or 0
        if frame%128==0 then p.lives,p.bombs=math.floor(frame/128)%6,math.floor(frame/128)%6 end;if frame%1024==1 then m.big_override=3 end
        local event_hash,count=2166136261,0
        local function event(...)local q={...};for i=1,5 do event_hash=word(event_hash,q[i]or 0)end;count=count+1 end
        local function sink(kind,q)
            if kind=='invalidate'then event(1,q.x,q.y,q.width,q.height)elseif kind=='draw16'then event(2,q.x,q.y,q.patnum)
            elseif kind=='grcg'then event(3,q)elseif kind=='grcg_off'then event(4)elseif kind=='sound'then event(5,q)
            elseif kind=='pointnum'then event(6,q.x,q.y,q.numeral)elseif kind=='hud_score'then event(7,q.y,q.value%65536,math.floor(q.value%4294967296/65536))
            elseif kind=='hud_lives'then event(8,p.lives)elseif kind=='hud_bombs'then event(9,p.bombs)elseif kind=='hud_power'then event(10,p.power,p.shot_level,p.power_overflow)else error(kind)end
        end
        I.invalidate(m,c,sink)
        if frame%7==0 then I.semirandom(m,p,frame*29%440,frame*17%400,random)end
        if frame%17==0 then I.add(m,p,p.x+8,p.y+16,math.floor(frame/17)%5)end
        if frame%239==0 then m.miss_gameover=frame%478==0;I.miss(m,p,p.x,p.y,random);m.miss_gameover=false end
        if frame%19==0 then N.add(m.pointnums,frame%400,frame%380,frame*31%65536)end
        I.update(m,p,score,c,sink);if frame%31==0 then score.delta=Q.long(score.delta+65520)end;if frame%257==1 then Q.bonus(score,p,sink)end;if frame%401==2 then Q.commit(score)end;Q.update(score,p,c,sink)
        print(cases,frame,pools(),event_hash,count,random.cursor,random.samples,m.big_override,m.skill,m.point_collected,m.ring_p,m.miss_gameover and 1 or 0,m.semi_cycle,m.score_this_frame,m.collect_skill,m.frame,m.left,m.top,
            p.power,p.shot_level,p.power_overflow,p.lives,p.bombs,score.score,score.delta,score.hiscore,score.extends,score.transferred,score.reset_unknown)
    end;cases=cases+1
end end end
