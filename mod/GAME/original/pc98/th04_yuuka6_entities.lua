-- TH04 port64/yuuka6_entities.cpp，N0zoM1z0 MIT：31十字及第32槽安全圈的原内存别名。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local C=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local E={}
function E.new()
    local s={slots={},hit_x=0,hit_y=0,hit_rx=0,hit_ry=0,player_hit=0,score_delta=0,draws={}}
    for i=0,31 do s.slots[i]={flag=0,angle=0,x=0,y=0,unused_position={[0]=0,0,0,0},vx=0,vy=0,age=0,filled_radius=0,ring_distance=0,hp=0,damage=0,speed=0,padding=0}end;return s
end
function E.add_cross(s,x,y,angle,speed)
    for i=0,31 do local q=s.slots[i];if q.flag==0 then q.flag,q.damage,q.age,q.angle,q.speed,q.hp,q.x,q.y=1,0,0,angle,speed,100,x,y;return true end end;return false
end
function E.add_safety_circle(s,x,y,sink)
    local q=s.slots[31];q.flag,q.age,q.speed,q.x,q.y,q.filled_radius,q.ring_distance=1,0,8,V.wrap(math.floor(x/16)+32),V.wrap(math.floor(y/16)+16),8,80;C.emit(sink,0,0,0,8)
end
function E.update(s,c,bullets,sparks,random,sink)
    local function sound(id)C.emit(sink,0,0,0,id)end;s.hit_rx,s.hit_ry=192,192
    for i=0,30 do local q=s.slots[i]
        if q.flag==1 then
            q.vx,q.vy=V.polar(q.angle,q.speed);q.x,q.y=V.wrap(q.x+q.vx),V.wrap(q.y+q.vy)
            if q.x<=-256 or q.x>=6400 or q.y>=6144 or q.y<=-256 then q.flag=0 end
            local left,top=V.wrap(q.x-192),V.wrap(q.y-192)
            if(c.bullets.player_x-left)%65536<384 and(c.bullets.player_y-top)%65536<384 then s.player_hit=1 end
            if q.age<56 then local aim=V.angle(q.x,q.y,c.bullets.player_x,c.bullets.player_y);local delta=(aim-q.angle)%256;q.angle=(q.angle+(delta<128 and 1 or -1))%256 end
            s.hit_x,s.hit_y=q.x,q.y;C.emit(sink,1,s.hit_x,s.hit_y,192,192);q.damage=V.wrap(c.hit and c.hit(s.hit_x,s.hit_y,192,192,q)or 0)
            if q.damage~=0 then sound(4)end;q.hp=V.wrap(q.hp-q.damage)
            if q.hp<=0 then
                sound(3);s.score_delta=(s.score_delta+3000)%4294967296;q.flag,q.age=16,0;F.spark.add_random(sparks,q.x,q.y,64,8,random);C.emit(sink,4,q.x,q.y,3)
            end;q.age=(q.age+1)%65536
        end
    end
    local q=s.slots[31]
    if q.flag==1 then if q.filled_radius<=128 then q.filled_radius=V.wrap(q.filled_radius+8)else q.flag=2 end;return end
    if q.flag~=2 then return end
    local clock=q.age
    if clock<8 then q.ring_distance=V.wrap(q.ring_distance-8)
    elseif clock==8 then q.speed=9
    elseif clock<16 then q.ring_distance=V.wrap(q.ring_distance-2)
    elseif clock<160 then
        q.ring_distance=V.wrap(q.ring_distance+(clock%32<16 and 1 or -1));q.speed=c.bullets.frame_mod2~=0 and 15 or 9
        if clock<=104 then q.filled_radius=V.wrap(q.filled_radius-1)end
        if clock%16==0 then
            local angle_delta,t=192,bullets.scratch
            local function fire()
                local previous=bullets.player_hit;bullets.player_hit=false;B.add(bullets,t,c.bullets,random)
                local contact=bullets.player_hit;if contact then s.player_hit=1 end;bullets.player_hit=previous or contact
            end
            if clock%32==0 then
                t.x,t.y,t.spawn_type,t.pattern,t.group,t.count,t.speed,t.angle=c.boss_x,V.wrap(c.boss_y+512),2,60,44,32,16,0
                B.tune(t,c.bullets.rank,c.bullets.performance);fire();angle_delta=64
            end
            t.spawn_type,t.delta=1,12;local angle=math.floor(c.frame/5)%256;local length=V.wrap(q.filled_radius+4)
            for i=0,7 do
                t.angle=(angle+angle_delta)%256;local dx,dy=V.polar(angle,length)
                t.x,t.y=V.wrap(V.wrap(q.x+dx-32)*16),V.wrap(V.wrap(q.y+dy-16)*16)
                t.group,t.count,t.speed=47,8,16;fire();t.group,t.count,t.speed=45,4,48;fire();angle=(angle+32)%256
            end;sound(3)
        end
    elseif clock<176 then q.ring_distance,q.filled_radius=V.wrap(q.ring_distance+16),V.wrap(q.filled_radius-2)
    else q.flag=0 end;q.age=(q.age+1)%65536
end
function E.prepare_render(s)
    s.draws={};local function draw(kind,x,y,value)s.draws[#s.draws+1]={kind=kind,x=x or 0,y=y or 0,value=value%65536}end
    for i=0,30 do local q=s.slots[i];if q.flag~=0 then
        local x,y=V.wrap(math.floor(q.x/16)+16),V.wrap(math.floor(q.y/16))
        if q.flag==1 then draw(q.damage==0 and 0 or 1,x,y,186+math.floor(q.age/2)%4)
        else draw(0,x,y,math.floor(q.flag/4));q.flag=(q.flag+1)%256;if q.flag>=48 then q.flag=0 end end
    end end
    local q=s.slots[31];if q.flag==0 then return end
    draw(2,0,0,0xc0);draw(3,0,0,2);draw(4,q.x,q.y,q.filled_radius)
    if q.flag~=1 then draw(3,0,0,q.speed);draw(5,q.x,q.y,q.ring_distance+q.filled_radius);draw(6,0,0,0)end
end
return E
