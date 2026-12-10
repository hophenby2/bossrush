-- 逐帧对照固定上游的32敌机/440子弹池。零自机弹，聚集弹回调为明确的未接入边界。
local bit=require('bit')
local E=dofile('mod/GAME/original/pc98/th04_enemies.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local Effects=dofile('mod/GAME/original/pc98/th04_effects.lua')
local Shots=dofile('mod/GAME/original/pc98/th04_shots.lua')
local effects=arg[4]=='effects'
local data=dofile(assert(arg[1]));local schedule=V.schedule(data);local enemies,bullets=E.new(),B.new()
local bytes={};for index=0,255 do bytes[index+1]=((255-index)*73+19)%256 end
local random=V.random(bytes);local rank=assert(tonumber(arg[2]));local frames=assert(tonumber(arg[3]))
local sparks,gathers,shots=Effects.spark.new(),Effects.gather.new(),Shots.new()
if effects then local generator=Effects.generator(0x1234);Effects.spark.initialize(sparks,function()return generator:next_byte()end)end
local function hash_pool(pool,size,schema)
    local h=2166136261
    local function byte(n)
        if type(n)=='boolean'then n=n and 1 or 0 end
        local x=bit.bxor(h,n%256);h=(x*403+bit.lshift(x,24))%4294967296
    end
    local function word(n)byte(n);byte(math.floor((n%65536)/256))end
    for index=0,size-1 do local e=pool.entities[index]
        for _,field in ipairs(schema)do local name,is_word,template=unpack(field);local value=template and e.bullet[name]or e[name]
            if is_word then word(value)else byte(value)end
        end
    end
    return h
end
local bs={};for _,name in ipairs({'flag','age','x','y','px','py','vx','vy','group','unused','speed','angle','phase','movement','special','final_speed','timer_or_turns','delta_or_angle','pattern'})do
    bs[#bs+1]={name,name=='pattern'or name=='x'or name=='y'or name=='px'or name=='py'or name=='vx'or name=='vy'}
end
local es={};for _,name in ipairs({'flag','age','x','y','px','py','vx','vy','pattern','unused_1','hp','unused_2','score','script','ip','instruction_frame','loop','speed','angle','angle_delta','clip_x','clip_y','unused_3','item','damaged','animation_cels','frames_per_cel','cel','can_be_damaged','autofire','player_collision','left_half'})do
    local word={x=true,y=true,px=true,py=true,vx=true,vy=true,hp=true,unused_2=true,score=true,script=true,ip=true,speed=true};es[#es+1]={name,word[name]or false}
end
local tf={'spawn_type','pattern','x','y','vx','vy','group','angle','speed','count','delta','unused_1','special_motion','unused_2'}
for _,name in ipairs(tf)do es[#es+1]={name,name=='x'or name=='y'or name=='vx'or name=='vy',true}end
es[#es+1]={'autofire_frame',false};es[#es+1]={'autofire_interval',false}
local host={hittest=function()return{damage=0,sparks={}}end}
local ss={};for _,key in ipairs({'flag','age','x','y','px','py','vx','vy','angle'})do ss[#ss+1]={key,key~='flag'and key~='age'}end
local gs={};for _,key in ipairs({'flag','color','x','y','px','py','vx','vy','radius','ring_points','angle','angle_delta'})do
    gs[#gs+1]={key,key~='flag'and key~='color'and key~='angle'and key~='angle_delta'}
end
for _,key in ipairs(tf)do gs[#gs+1]={key,key=='x'or key=='y'or key=='vx'or key=='vy',true}end
gs[#gs+1]={'previous_radius',true};gs[#gs+1]={'radius_delta',true}
for frame=0,frames-1 do
    local c={player_x=3072,player_y=5120,rank=rank,performance=rank==3 and 22 or 16,scroll_delta=frame%3==0 and 16 or 0,frame_mod2=frame%2,frame_mod4=frame%4,bombing=false}
    local bc={player_x=c.player_x,player_y=c.player_y,rank=rank,performance=c.performance,frame_mod2=c.frame_mod2,invincibility=effects and 0 or 1,turbo=true,graze_score=250}
    for _,spawn in ipairs(schedule:run(frame,false))do E.add(enemies,spawn,c,random)end
    local function bullet_event(kind,x,y,value,count,template)
        if not effects then return end
        if kind=='sparks'then Effects.spark.add_random(sparks,x,y,value,count,random)
        elseif kind=='gather'then Effects.gather.request(gathers,kind,template)end
    end
    if effects then
        Effects.spark.update(sparks)
        local old=shots;shots=Shots.new();shots.spark_cycle=old.spark_cycle
        for index=0,31 do local e=enemies.entities[index]
            if e.flag==1 then
                local s=shots.entities[0];s.flag,s.x,s.y,s.damage=1,e.x,e.y,2
                shots.collision_cache[0]={x=e.x,y=e.y,index=0};shots.alive_count=1;break
            end
        end
        host.hittest=function(...)return Shots.hittest(shots,...)end
        -- 与上游私有联动向量完全相同的聚集生产器；不写入任何游戏运行时。
        if frame%96==0 then
            local t=B.template();t.spawn_type,t.pattern,t.x,t.y,t.group,t.angle,t.speed,t.count,t.delta=3,52,2048,1024,27,129,42,6,6
            B.fire(bullets,{value=1,bullet=t},bc,random,bullet_event)
        end
    end
    B.begin_frame(bullets);B.update(bullets,bc,bullet_event)
    E.update(enemies,data,c,random,host,function(kind,x,y,value,count,template)
        if kind=='fire'then B.fire(bullets,{value=value,bullet=template},bc,random,bullet_event)
        elseif effects and kind=='sparks'then Effects.spark.add_random(sparks,x,y,value,count,random)end
    end)
    if effects then Effects.gather.update(gathers,function(saved)B.release(bullets,saved,bc,random,bullet_event)end)end
    E.prepare_render(enemies)
    local out={frame,hash_pool(enemies,32,es),hash_pool(bullets,440,bs),random.cursor,enemies.gone,enemies.killed_count,
        (enemies.score_delta+bullets.score_delta)%4294967296,(enemies.player_hit or bullets.player_hit)and 1 or 0}
    for _,name in ipairs(tf)do out[#out+1]=bullets.scratch[name]end
    if effects then for _,value in ipairs({hash_pool(sparks,96,ss),hash_pool(gathers,16,gs),sparks.ring_offset,bullets.graze,shots.spark_cycle})do out[#out+1]=value end end
    for index,n in ipairs(out)do out[index]=string.format('%.0f',n)end;print(table.concat(out,' '))
end
