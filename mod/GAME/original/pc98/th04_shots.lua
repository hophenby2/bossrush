-- TH04 port64/player_shots.cpp：68槽、四机体路线、三连发及魔理沙A激光。
-- 保留同帧命中缓存不重查flag的原作行为；容量越界按上游可运行版停止分配。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local M={pool_size=68}
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
local function motion()return{x=0,y=0,px=0,py=0,vx=0,vy=0}end
local function move(e)e.px,e.py=e.x,e.y;e.x,e.y=V.wrap(e.x+e.vx),V.wrap(e.y+e.vy)end
local function offset(e,pixels)e.x=V.wrap(e.x+pixels*16)end
local function aim(e,angle,speed)e.vx,e.vy=V.polar(angle%256,speed or 192)end
function M.new()
    local m={entities={},collision_cache={},alive_count=0,time=0,reimu_cycle=0,spark_cycle=0,
        laser={time=0,style=0,ring_cycle=0,bottom=motion()},options={x=0,y=0},score_delta=0,allocation_cursor=0}
    for index=0,67 do local e=motion();e.flag,e.age,e.pattern,e.damage,e.unused_angle=0,0,0,0,0;m.entities[index]=e;m.collision_cache[index]={x=0,y=0,index=0}end
    return m
end
function M.level_for_power(power)
    local level=0;for _,threshold in ipairs({6,12,16,24,32,48,72,96,128})do if power<threshold then break end;level=level+1 end;return level
end
function M.laser_cel(laser)
    if laser.style==0 or laser.time<=40 then return 0 end
    if laser.style==1 or laser.time<=48 then return 1 end
    if laser.style==2 or laser.time<=56 then return 2 end
    return laser.style==3 and 3 or 4
end
function M.laser_dots(laser)return({0x18,0x3c,0x7e,0xbd,0xff})[M.laser_cel(laser)+1]end
function M.limit_laser_time(m,maximum)m.laser.time=math.min(m.laser.time,maximum)end
function M.advance_trigger(m,pressed)
    if pressed and m.time<=1 then m.time=18;return true end
    if m.time==0 then return false end;m.time=(m.time-1)%256;return m.time==12 or m.time==6
end
local function allocate(m,player)
    while m.allocation_cursor<68 do local e=m.entities[m.allocation_cursor];m.allocation_cursor=m.allocation_cursor+1
        if e.flag==0 then e.flag,e.age,e.x,e.y,e.vx,e.vy=1,0,player.x,player.y,0,-192;return e end
    end
end
local function laser_fire(m,level,player)
    local laser=m.laser
    if laser.time==0 then
        laser.time=({64,72,88,104,128,144,168,192})[level-1];laser.style=({0,0,1,1,2,3,3,4})[level-1]
        local b=laser.bottom;b.x,b.y,b.px,b.py=m.options.x,m.options.y,m.options.x,m.options.y;laser.ring_cycle=0
    end
    if laser.time<48 then return end
    laser.ring_cycle=(laser.ring_cycle+1)%256
    if laser.ring_cycle<=4 then
        m.allocation_cursor=0
        for _,side in ipairs({-24,24})do local e=allocate(m,player)
            if e then e.pattern,e.damage,e.vy,e.x=70,9,-288,V.wrap(m.options.x+side*16)end
        end
    elseif laser.ring_cycle>=8 then laser.ring_cycle=0 end
end
function M.fire(m,character,shot_type,level,player,random,homing_target)
    assert(level>=0 and level<=9 and(character==0 or character==1)and(shot_type==0 or shot_type==1),'TH04机体/火力等级无效')
    local reimu,route_a=character==0,shot_type==0
    if not reimu and route_a and level>=2 then laser_fire(m,level,player)end
    m.allocation_cursor=0
    local function jitter(mask,base)return random:next16()%(mask+1)+base end
    local function homing(e,angle)aim(e,angle+V.angle(e.x,player.y,homing_target.x,homing_target.y))end
    if level<2 then
        local e=allocate(m,player)
        if e then e.pattern,e.damage=reimu and 28 or 34,10;if level==1 then aim(e,jitter(7,-68))end end
        return
    end
    local count;local main_angle=-70
    if reimu then
        if not(route_a and level==8)and m.time==18 then m.reimu_cycle=0 end
        local divisor=(level<=3 or route_a and level==4)and 3 or 2;local extra=m.reimu_cycle%divisor==0
        if route_a then
            count=({1,2,3,3,3,5,7,7})[level-1]+(level~=8 and extra and 2 or 0);main_angle=(level==5 or level==6)and -72 or -70
        else
            count=({1,2,3,3,3,3,5,7})[level-1]+(extra and(level<=4 and 2 or 4)or 0);if level>=8 then main_angle=-72 end
        end
        m.reimu_cycle=(m.reimu_cycle+1)%256
    elseif route_a then count=level==2 and 1 or level<=4 and 2 or level<=7 and 3 or 5;main_angle=level<=7 and -72 or -76
    else count=({3,4,4,5,7,7,8,10})[level-1];main_angle=level<=6 and -72 or -74 end
    for remaining=count,1,-1 do
        local e=allocate(m,player);if not e then break end
        if reimu and route_a then
            if level==2 and remaining==1 then aim(e,jitter(15,-72));e.pattern,e.damage=28,10
            elseif level==3 and remaining<=2 then offset(e,remaining==2 and -8 or 8);e.pattern,e.damage=28,9
            elseif level>=4 and remaining<=3 then
                aim(e,main_angle);main_angle=main_angle+((level==5 or level==6)and 8 or 6);e.pattern,e.damage=28,({8,8,7,7,7,6})[level-3]
            elseif level>=7 and remaining<=5 then
                offset(e,remaining==5 and -24 or 24);aim(e,remaining==5 and -72 or -56);e.pattern,e.damage=28,7
            else
                local left=remaining==(level==2 and 3 or level==3 and 4 or level<=6 and 5 or remaining<=7 and 7 or 9)
                offset(e,left and -24 or 24);e.pattern=30;e.damage=level<=3 and 10 or level<=5 and 9 or level==6 and 8 or 7
                if level==9 and remaining<=7 then
                    e.damage=5;if homing_target then homing(e,jitter(7,-4))else aim(e,remaining==7 and -76 or -52)end
                elseif homing_target then homing(e,level==9 and 0 or jitter(7,-4))end
            end
        elseif reimu then
            local core=level==2 and 1 or level==3 and 2 or level<=7 and 3 or 5
            if remaining<=core then
                if level==2 then aim(e,jitter(15,-72))elseif level==3 then offset(e,remaining==2 and -8 or 8)
                else aim(e,main_angle);main_angle=main_angle+(level==5 and 7 or level>=8 and 4 or 6)end
                e.pattern,e.damage=28,level<=2 and 10 or level<=4 and 9 or 8
            else
                local angle
                if level<=4 then local left=remaining==core+2;offset(e,left and -24 or 24);angle=left and -72 or -56
                elseif level<=8 then angle=({-57,-50,-71,-78})[remaining-core];offset(e,remaining-core>=3 and -24 or 24)
                else
                    angle=(remaining==11 or remaining==10)and -64 or remaining==9 and -84 or remaining==8 and -44 or remaining==7 and -74 or -54
                    offset(e,remaining%2==1 and -24 or 24)
                end
                aim(e,angle);e.pattern,e.damage=32,level==2 and 10 or 9
            end
        elseif route_a then
            e.pattern=34
            if level==2 then aim(e,jitter(7,-68));e.damage=9
            elseif level<=4 then offset(e,remaining==2 and -8 or 8);e.damage=9
            else aim(e,main_angle);main_angle=main_angle+(level<=7 and 8 or 6);e.damage=level<=7 and 8 or 7 end
        else
            local core=level==2 and 1 or level<=4 and 2 or level<=7 and 3 or 4
            if remaining<=core then
                e.pattern=34
                if level==2 then aim(e,jitter(7,-68));e.damage=10
                elseif level<=4 then offset(e,remaining==2 and -8 or 8);e.damage=9
                else
                    if level>=8 and remaining==3 then offset(e,-8)end;if level>=8 and remaining==2 then offset(e,8)end
                    aim(e,main_angle);if not(level>=8 and remaining==3)then main_angle=main_angle+(level<=6 and 8 or 10)end;e.damage=level<=6 and 9 or 8
                end
            else
                e.pattern,e.damage=36,level<=4 and 6 or level<=8 and 5 or 4
                if level<=5 then offset(e,remaining==core+2 and -24 or 24);if level>=4 then aim(e,jitter(7,-68),256)else e.vy=-256 end
                else offset(e,(level==9 and{-16,-32,-48,16,32,48}or{-16,-32,16,32})[remaining-core]);e.vy=-256 end
            end
        end
    end
end
function M.update_entities(m,options)
    m.options={x=options.x,y=options.y};m.alive_count=0
    for index=0,67 do local e=m.entities[index]
        if e.flag>=18 then e.flag=0 end
        if e.flag~=0 then
            move(e)
            if e.x<=-128 or e.x>=6272 or e.y<=-128 or e.y>=6016 then e.flag=18
            elseif e.flag>1 then e.flag=(e.flag+1)%256;if e.flag%4==2 then e.pattern=(e.pattern+1)%65536 end
            else m.collision_cache[m.alive_count]={x=e.x,y=e.y,index=index};m.alive_count=m.alive_count+1;e.age=(e.age+1)%256 end
        end
    end
    local laser=m.laser
    if laser.time~=0 then local b=laser.bottom;b.px,b.py,b.x,b.y=b.x,b.y,options.x,options.y;laser.time=(laser.time-1)%65536 end
end
function M.update(m,pressed,character,shot_type,power,player,random,homing_target)
    local fired=M.advance_trigger(m,pressed)
    if fired then M.fire(m,character,shot_type,M.level_for_power(power),player,random,homing_target)end
    M.update_entities(m,{x=V.wrap(player.x-player.vx),y=V.wrap(player.y-player.vy)});return fired
end
function M.hittest(m,x,y,rx,ry,bombing,against_boss,frame_mod2,frame_mod4)
    local left,top=V.wrap(x-rx),V.wrap(y-ry);local width,height=(rx*2)%65536,(ry*2)%65536
    local function within(value,minimum,extent)return(value-minimum)%65536<=extent end
    local result={damage=0,sparks={}};local hits=0
    for index=0,m.alive_count-1 do local cached=m.collision_cache[index]
        if within(cached.x,left,width)and within(cached.y,top,height)then
            local e=m.entities[cached.index];e.flag,e.pattern=2,40;e.vx,e.vy=trunc(e.vx/6),trunc(e.vy/6)
            hits=hits+1;result.damage=(result.damage+math.floor(e.damage/hits))%65536;m.spark_cycle=(m.spark_cycle+1)%256
            if m.spark_cycle%2==1 then result.sparks[#result.sparks+1]={x=e.x,y=e.y}end
        end
    end
    if bombing then if frame_mod4==0 then result.damage=(result.damage+5)%65536 end;if against_boss then result.damage=math.floor(result.damage/4)end end
    if frame_mod2~=0 and m.laser.time>32 and top%65536<=m.laser.bottom.y%65536 then
        for _,side in ipairs({-24,24})do local lx=V.wrap(m.laser.bottom.x+side*16)
            if within(lx,left,width)then result.damage=(result.damage+3)%65536;m.spark_cycle=(m.spark_cycle+1)%256
                if m.spark_cycle%4==0 then result.sparks[#result.sparks+1]={x=lx,y=y}end
            end
        end
    end
    m.score_delta=(m.score_delta+result.damage)%4294967296;return result
end
return M
