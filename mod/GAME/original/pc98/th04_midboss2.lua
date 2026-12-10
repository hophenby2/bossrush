-- TH04 port64/midboss2.cpp：二面道中Boss四攻击、移动聚集与资源奖励，N0zoM1z0 MIT。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local M=dofile('mod/GAME/original/pc98/th04_midboss_common.lua')
local S={activate=M.activate,reset=M.reset}
function S.new(previous)local m=M.new(previous);m.pattern,m.direction,m.patterns_done=0,1,0;return m end
function S.prepare(previous)
    local m=S.new(previous);local a=m.actor;a.active,a.start_frame,a.hp,a.sprite=false,2600,750,0;a.x,a.px,a.y,a.py,a.vx,a.vy=3072,3072,-512,-512,0,16;return m
end
function S.update(m,c,bullets,gathers,random,sink)
    local a,t=m.actor,bullets.scratch
    local function sound(id)M.emit(sink,1,0,0,id)end
    local function fire(special)M.emit(sink,10,t.x,t.y,t.angle,t.speed);B.add(bullets,t,c.bullets,random,special)end
    local function tune()B.tune(t,c.bullets.rank,c.bullets.performance)end
    local function defeat()a.phase,a.sprite,a.phase_frame,a.vx,a.vy=2,0,0,0,-16;M.emit(sink,2,a.x,a.y,128,48);sound(12)end
    M.emit(sink,3,a.x,a.y)
    if a.phase==0 then
        M.move(a);M.tick(a);M.hit(a,c,sink,384,384,10)
        if a.phase_frame>=96 then a.phase,a.phase_frame,a.vx,a.vy=(a.phase+1)%256,0,0,0;m.pattern,m.direction,m.patterns_done=0,1,0 end
    elseif a.phase==1 then
        M.move(a);M.tick(a);t.spawn_type,t.x,t.y=1,a.x,V.wrap(a.y-256);local f=a.phase_frame;local timeout=false
        if m.pattern==0 then
            if f%8==0 then
                sound(3);t.angle=(m.direction*32+32)%256
                if M.trunc(f/8)%2==1 then t.spawn_type,t.pattern,t.group,t.speed=4,57,0,42;tune();fire();t.delta=15 else t.delta=10 end
                t.group,t.count,t.speed=45,6,36;tune();fire()
            end;if f>=64 then a.phase_frame,m.pattern=0,255 end
        elseif m.pattern==1 then
            if f%8==0 then sound(3);t.angle,t.speed,t.group,t.count=(m.direction*32+32)%256,(M.trunc(f/2)+32)%256,38,32;tune();fire()end
            if f>=32 then a.phase_frame,m.pattern=0,255 end
        elseif m.pattern==2 then
            if f%4==0 then
                sound(3);t.speed,t.group,t.angle=64,0,(m.direction*32+8)%256;tune();fire()
                for _,delta in ipairs({16,56,48})do t.angle=(m.direction*32+delta)%256;fire()end
            end;if f>=32 then a.phase_frame,m.pattern=0,255 end
        elseif m.pattern==3 then
            local aimed=V.wrap(f-1);if aimed==0 then a.unused_angle=V.angle(a.x,a.y,c.bullets.player_x,c.bullets.player_y)end
            if aimed%8==0 then
                sound(3);t.speed,t.group,t.count,t.delta,t.angle=40,45,5,16,a.unused_angle;tune();fire()
                t.speed,t.angle,t.pattern,t.group,t.special_motion=10,V.angle(a.x,a.y,c.bullets.player_x,c.bullets.player_y),76,0,255
            end
            if math.fmod(aimed,32)>=24 then t.spawn_type,t.speed=4,(t.speed+10)%256;fire(true)end
            if aimed>=64 then a.phase_frame,m.pattern=0,255 end
        elseif m.pattern==255 then
            local g=gathers.scratch;g.x,g.y=a.x,a.y;local gf=V.wrap(f-48)
            if gf==0 or gf==2 or gf==4 then
                if gf==0 then g.color=15 elseif gf==2 then g.color=7 end;F.gather.add(gathers,g,t,true);M.emit(sink,12,g.x,g.y,g.color,g.ring_points)
            end
            if f==48 then a.vx=0
            elseif f==52 then
                a.phase_frame=0;if m.direction==1 then a.sprite=0 end;m.patterns_done=(m.patterns_done+1)%256;m.pattern=m.patterns_done%4
                if m.patterns_done>16 then defeat();timeout=true end
            elseif f==1 then
                g.ring_points,g.radius=8,1536
                if m.direction==1 then
                    if random:next16()%2==1 then a.sprite,m.direction,a.vx=1,0,-48 else a.sprite,m.direction,a.vx=2,2,48 end
                elseif m.direction==0 then m.direction,a.vx,a.sprite=1,48,2 elseif m.direction==2 then m.direction,a.vx,a.sprite=1,-48,1 end
            end
        end
        if not timeout then
            local damage=M.hit(a,c,sink,384,384,10)
            if damage~=0 then
                a.hp,a.damaged=V.wrap(a.hp-damage),1
                if a.hp>0 then sound(4)
                else B.zap(bullets);M.emit(sink,9,0,0,1);M.reward(m,18-m.patterns_done,random,sink);M.emit(sink,11,a.x,a.y,4);M.emit(sink,8,0,0,12);defeat()end
            end
        end
    elseif a.phase==2 then
        M.move(a);M.tick(a);if a.y<=0 then a.phase,a.hp=(a.phase+1)%256,0 end;if c.frame%16==0 then M.emit(sink,2,a.x,a.y,128,16)end
    else M.reset(m)end;M.hp(a,c,sink,750)
end
function S.prepare_render(m,c)
    m.draws={};local a=m.actor;if a.y<=0 or a.phase>2 then return m.draws end
    assert(a.sprite<=2,'二面道中Boss贴图越过原作有效范围')
    local pattern=a.sprite==0 and 146+math.floor(c.frame%16/4)or(a.sprite==1 and 150 or 152)+math.floor(c.frame%8/4)
    M.draw(m,c,a.x,V.wrap(a.y-256),0,pattern,a.damaged~=0);a.damaged=0;return m.draws
end
return S
