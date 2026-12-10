-- TH05 item/family.cpp、update.cpp与splash.cpp，保持40道具/8水花的原布局。
local M=dofile('mod/GAME/original/pc98/th05_math.lua')
local Perf=dofile('mod/GAME/original/pc98/th05_playperf.lua')
local Shots=dofile('mod/GAME/original/pc98/th05_shots.lua')
local I={}
local drops={0,1,0,0,1,1,0,1,0,1,1,1,0,0,0,1,0,1,1,0,0,1,0,1,0,1,1,1,1,0,1,1,0,0,1,1,0,1,0,1,1,1,0,0,1,1,0,1,1,0,0,1,0,1,1,0,0,1,1,1,0,1,0,3}
local overflow={1,1,2,3,4,5,6,7,8,9,10,20,30,40,50,60,70,80,90,100,150,200,250,300,350,400,450,500,550,600,650,700,750,800,850,900,950,1000,1050,1100,1200,1250,1280,0,100,200,400,600,800,1000,1280}
local velocities={{{-48,-56,-64,-72,-80},{0,12,24,36,48}},{{-48,-56,-64,-56,-48},{-24,-12,0,12,24}},{{-48,-56,-64,-72,-80},{0,-12,-24,-36,-48}}}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function clear(c)if c.bullet_clear_time<20 then c.bullet_clear_time=20 end end
local function popup(c,id)c.overlay_popup_id_new=id;c.overlay2=c.overlay_popup_func end
local function raise(c,n)c.playperf=Perf.raise(c.playperf,n,c.playperf_max)end
local function lower(c,n)c.playperf=Perf.lower(c.playperf,n,c.playperf_min)end
local function shot_level(p)p.shot_level=Shots.level(p.power)end
function I.new()
    local m={entities={},splashes={},splash_last_id=0,drop_cycle=0,spawned=0,collected=0,extend_points=0,total_points=0,max_points=0,playperf_raise=0,extends=0,dream_score=0,stage_points=0,draw_x=0,draw_y=0}
    for i=0,39 do m.entities[i]={flag=0,unused=0,x=0,y=0,px=0,py=0,vx=0,vy=0,type=0,unknown=0,patnum=0,pulled=0}end
    for i=0,7 do m.splashes[i]={flag=0,time=0,x=0,y=0,radius=0,previous_radius=0}end
    return m
end
function I.initialize(m,c,next_irand)
    m.drop_cycle=next_irand()%16
    for i=0,7 do local s=m.splashes[i];s.flag,s.time,s.x,s.y,s.radius,s.previous_radius=0,0,0,0,0,0 end
    m.splash_last_id,c.items_pull_to_player,m.dream_score=0,0,0
end
function I.splash_add(m,x,y)
    local s=assert(m.splashes[m.splash_last_id]);m.splash_last_id=(m.splash_last_id+1)%8
    if s.flag~=0 then return end
    s.flag,s.time,s.x,s.y,s.radius,s.previous_radius=1,16,M.word(x),M.word(y),32,32
end
function I.splash_update(m)
    for i=0,7 do local s=m.splashes[i]
        if s.flag==2 then s.flag=0
        elseif s.flag~=0 then s.previous_radius=s.radius;s.radius=M.word(s.radius+32);if s.radius>=512 then s.flag=2 end end
    end
end
function I.add(m,c,x,y,kind)
    kind=kind%256
    if c.items_pull_to_player~=0 and(kind<3 or kind==255)then kind=0 end
    if kind==255 then m.drop_cycle=(m.drop_cycle+1)%256;if m.drop_cycle%2~=0 then return end;kind=drops[math.floor(m.drop_cycle/2)%64+1]end
    for i=0,39 do local e=m.entities[i]
        if e.flag==0 then
            assert(kind<=6,'TH05道具图案超出已知表拥有范围')
            e.flag,e.unknown,e.x,e.y,e.vx,e.vy,e.type,e.patnum,e.pulled=1,0,M.word(x),M.word(y),0,-48,kind,36+kind,0
            I.splash_add(m,x,y);m.spawned=(m.spawned+1)%65536;return
        end
    end
end
function I.miss_add(m,p,random)
    local big=random:next16()%5;local discarded
    repeat discarded=random:next16()%5 until discarded~=big
    local field=p.x<2048 and 1 or p.x<=4096 and 2 or 3;local spawned=0
    for i=0,39 do local e=m.entities[i]
        if e.flag==0 then
            local kind;if big==spawned then kind=3 else kind=random:next16()%2 end
            if p.lives==1 then kind=6 end
            e.flag,e.unknown,e.x,e.y,e.vx,e.vy,e.type,e.patnum,e.pulled=1,0,p.x,p.y,velocities[field][2][spawned+1],velocities[field][1][spawned+1],kind,36+kind,0
            m.spawned=(m.spawned+1)%65536;spawned=spawned+1;if spawned>=5 then return end
        end
    end
end
function I.extend_check(m,p,c,out)
    if (m.extends*100+100)%65536>m.extend_points then return end
    raise(c,4);m.extends=(m.extends+1)%256
    if p.lives<99 then p.lives=p.lives+1;clear(c);out('hud_lives',p.lives);popup(c,1);out('sound',7)end
end
function I.collect(m,e,p,c,out)
    local points,yellow=0,false;local kind=e.type
    if kind==0 then
        if p.power<128 then if p.power==127 then popup(c,3);clear(c)end;p.power=(p.power+1)%256;shot_level(p);points=1
        else
            p.power_overflow=M.word(p.power_overflow+1)
            if p.power_overflow%65536>=42 then p.power_overflow=42;yellow=true;if c.items_pull_to_player==0 and c.dream<128 then c.dream=c.dream+1 end end
            points=assert(overflow[p.power_overflow+1]);out('hud_dream',c.dream)
        end
    elseif kind==1 then
        local relative
        if c.dream<128 then relative=M.word(e.y-c.dream*24-896);points=5120 else relative=0;points=c.item_point_score_at_full_dream end
        if relative<=0 then
            m.playperf_raise=(m.playperf_raise+1)%256
            if c.items_pull_to_player==0 then c.dream=(c.dream+6-trunc(e.y/1024))%256;if c.dream>128 then c.dream=128 end;out('hud_dream',c.dream)end
            m.max_points=(m.max_points+1)%65536;yellow=true
        else points=(2800-trunc(relative/2))%65536 end
        m.playperf_raise=(m.playperf_raise+1)%256;m.extend_points=(m.extend_points+1)%65536;m.total_points=(m.total_points+1)%65536;m.stage_points=(m.stage_points+1)%256
        I.extend_check(m,p,c,out);out('hud_point_items',m.extend_points)
    elseif kind==2 then
        if c.dream>=128 then points,yellow=12800,true else points,c.dream=1,128 end
        out('hud_dream',c.dream);m.playperf_raise=(m.playperf_raise+2+(c.items_pull_to_player~=0 and 2 or 0))%256
    elseif kind==3 then
        if p.power<128 then
            p.power=(p.power+10)%256;if p.power>=128 then p.power=128;popup(c,3);clear(c)end;shot_level(p);points=1
        else
            p.power_overflow=M.word(p.power_overflow+5);points=assert(overflow[p.power_overflow+1],'TH05溢出奖励超过相邻已知道具表')
            if p.power_overflow%65536>42 then p.power_overflow=42 end
            if p.power_overflow==42 then points,yellow=2560,true end
        end
    elseif kind==4 then p.bombs=(p.bombs+1)%256;points=100;out('hud_bombs',p.bombs)
    elseif kind==5 then raise(c,3);p.lives=(p.lives+1)%256;out('hud_lives',p.lives);out('sound',7);popup(c,1);points=100
    elseif kind==6 then clear(c);popup(c,3);p.power=128;shot_level(p);points=100
    else error('TH05收集了没有已知奖励分支的道具')end
    c.score_delta=(c.score_delta+points)%4294967296;out('pointnum',{x=e.x,y=e.y,points=points,yellow=yellow})
    if m.playperf_raise>=32 then m.playperf_raise=(m.playperf_raise-32)%256;raise(c,1)end
    m.collected=(m.collected+1)%65536
end
function I.miss_penalty(m,e,c,out)
    if e.type==1 then if c.dream>1 and c.dream<128 then c.dream=c.dream-1 end
    elseif e.type==4 then lower(c,2)elseif e.type==5 then lower(c,4)end
    out('hud_dream',c.dream)
end
function I.update(m,p,c,out)
    for i=0,39 do local e=m.entities[i]
        if e.flag==2 then e.flag=0
        elseif e.flag~=0 then
            if c.items_pull_to_player~=0 then c.pointnum_times_2=1;e.pulled=1;e.vx,e.vy=M.polar(M.angle(e.x,e.y,p.x,p.y),160)
            elseif e.pulled~=0 then e.vx,e.vy,e.pulled=0,0,0 end
            e.px,e.py=e.x,e.y;e.x,e.y=M.word(e.x+e.vx),M.word(e.y+e.vy);local raw_y=e.y
            if e.x<=-128 or e.x>=6272 or e.y>=6016 then e.flag=2;I.miss_penalty(m,e,c,out)
            else
                if e.y< -128 then e.y=-128 end;if e.vy>=0 then e.vx=0 end
                if p.miss_time==0 and(p.x+384-e.x)%65536<=768 and(p.y+384-raw_y)%65536<=608 then I.collect(m,e,p,c,out);out('sound',11);e.flag=2
                else e.vy=M.word(e.vy+1)end
            end
        end
    end
    I.splash_update(m);c.pointnum_times_2=0
end
local function scroll(y,c)
    y=math.floor(M.word(y)/16);if c.scroll_active~=0 then y=M.word(y+c.scroll_line)end
    if y>=400 then y=y-400 elseif y<0 then y=y+400 end;return y
end
function I.render(m,c,out)
    out('grcg_color',15)
    for i=0,7 do local s=m.splashes[i]
        if s.flag==1 then for a=0,255,8 do local dx,dy=M.polar(a,s.radius);m.draw_x,m.draw_y=M.word(s.x+dx),M.word(s.y+dy)
            if m.draw_x>=0 and m.draw_x<6144 and m.draw_y>=0 and m.draw_y<5888 then out('splash_dot',{left=math.floor(m.draw_x/16)+32,top=scroll(m.draw_y+256,c)})end
        end end
    end
    for i=0,39 do local e=m.entities[i]
        if e.flag==1 and e.y> -128 then out('item_sprite',{left=math.floor(e.x/16)+24,top=scroll(e.y+128,c),pattern=e.patnum})end
    end
end
function I.invalidate(m,out)
    local width,height=16,16
    -- 原作仍只重画前32个槽；最后8个道具的残影属于原程序行为。
    for i=0,31 do local e=m.entities[i];if e.flag~=0 then out({x=e.px,y=e.py,width=width,height=height})end end
    for i=0,7 do local s=m.splashes[i];if s.flag~=0 then width=math.floor(s.previous_radius%65536/8)+1;height=width;out({x=s.x,y=s.y,width=width,height=height})end end
    return width,height
end
I.drops,I.overflow,I.velocities=drops,overflow,velocities
return I
