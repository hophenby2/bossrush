-- 上游完整敌机函数对照：明确提供滚动/自机/伤害输入，不代替TH02完整MAIN。
local E=dofile('mod/GAME/original/pc98/th02_enemies.lua')
local T=dofile('mod/GAME/original/pc98/th02_stage.lua')
local A=dofile('mod/GAME/original/pc98/assets.lua')
local M=dofile('mod/GAME/original/pc98/th02_math.lua')
local bit=require('bit');local rank,frames,damage_period=tonumber(arg[1]),tonumber(arg[2]),tonumber(arg[3])
local assets=A.new(2);local data=T.new();local m=E.new();local bytes={};for i=0,255 do bytes[i+1]=(i*17+23)%256 end;local random=M.random(bytes)
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
local function word(h,n)n=n%65536;return update(update(h,n%256),math.floor(n/256))end
local function pool()
    local h=2166136261
    for i=0,24 do local e=m.entities[i]
        for page=0,1 do h=word(word(h,e.pos[page].x),e.pos[page].y)end
        h=word(word(word(h,e.script_ip),e.kill_frame),e.formation)
        for _,n in ipairs({e.flag,e.age,e.dying and 1 or 0,e.unknown_11})do h=update(h,n%256)end
        for _,n in ipairs({e.cel,e.anim_mode,e.loop_i,e.spawned_left,e.loop_j})do h=word(h,n)end
        for _,n in ipairs({e.velocity_x,e.velocity_y,e.clip_y and 1 or 0,e.unknown_1f})do h=update(h,n%256)end
        h=word(h,e.damage)
        for _,n in ipairs({e.hittest_disabled and 1 or 0,e.player_collision_disabled and 1 or 0,e.bullet_group,e.bullet_speed})do h=update(h,n%256)end
    end;return h
end
io.stdout:setvbuf('line')
for stage=0,5 do
    T.load(data,A.read(assets,'a1/STAGE'..stage..'.DT1'),rank,function()return 0x0420 end,{repair_unowned_lines=stage==3});E.reset(m)
    for frame=0,frames-1 do
        local event_hash,count=2166136261,0
        local function event(kind,...)
            local values={kind,...};for i=1,8 do event_hash=word(event_hash,values[i]or 0)end;count=count+1
        end
        local function sink(kind,q)
            if kind=='sound'then event(1,q)
            elseif kind=='pellet'then event(2,q.x,q.y,q.angle,q.group,q.speed)
            elseif kind=='bullet16'then event(3,q.x,q.y,q.angle,q.group,q.patnum,q.speed)
            elseif kind=='tile'then event(4,q.x,q.y,q.patnum)
            elseif kind=='invalidate'then event(5,q.x,q.y,q.width,q.height)
            elseif kind=='item'then event(6,q.x,q.y,q.semirandom and-1 or q.type)
            elseif kind=='sparks'then event(7,q.x,q.y,q.speed,q.count,q.unused and 1 or 0)
            elseif kind=='draw'then event(8,q.x,q.y,q.patnum,q.white and 1 or 0)
            else error(kind)end
        end
        local px=200+(math.floor(frame/64)%5-2)*24
        local c={page_back=frame%2,tile_rows_scrolled=math.floor(frame/8),midboss_active=math.floor(frame/512)%4==3,
            player_x=px,player_y=320,player_left_front=px,rank=rank,scroll_line=frame%400,scroll_speed_this_frame=1}
        m.player_is_hit=false;E.invalidate(m,c,sink);E.spawn(m,data,c,random)
        E.update(m,data,c,random,{hittest=function(x,y)return damage_period>0 and frame%damage_period==0 and(x+y+frame)%32 or 0 end},sink)
        print(stage,frame,c.page_back,m.line_cursor,m.enemy_count,m.shot_target_left,m.shot_target_top,m.player_is_hit and 1 or 0,
            m.score_delta,random.cursor,random.samples,pool(),event_hash,count)
    end
end
