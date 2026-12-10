-- TH04 port64/midboss3.cpp：三面道中Boss十二次冲刺、四攻击与边界击破，N0zoM1z0 MIT。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local M=dofile('mod/GAME/original/pc98/th04_midboss_common.lua')
local S={activate=M.activate,reset=M.reset};local fly={24,104,152,232,0,96,160,64,224,128,32,96}
function S.new(previous)local m=M.new(previous);m.pattern,m.mirror,m.patterns_done=0,0,0;return m end
function S.prepare(previous)
    local m=S.new(previous);local a=m.actor;a.active,a.start_frame,a.hp,a.sprite=false,1600,850,0;a.x,a.px,a.y,a.py,a.vx,a.vy=3072,3072,-512,-512,0,64;return m
end
function S.update(m,c,bullets,gathers,random,sink)
    local a,t=m.actor,bullets.scratch;local function sound(id)M.emit(sink,1,0,0,id)end
    local function tune()B.tune(t,c.bullets.rank,c.bullets.performance)end
    local function fire(fixed)M.emit(sink,10,t.x,t.y,t.angle,t.speed);B.add(bullets,t,c.bullets,random,false,fixed)end
    M.emit(sink,3,a.x,a.y)
    if a.phase==0 then
        M.move(a);M.tick(a);M.hit(a,c,sink,384,384,10)
        if a.phase_frame>=20 then a.phase,a.phase_frame,a.vx,a.vy=(a.phase+1)%256,0,0,0;m.pattern,m.mirror,m.patterns_done=random:next16()%4,random:next16()%2,0 end
    elseif a.phase==1 then
        M.move(a);M.tick(a);t.spawn_type,t.x,t.y=1,a.x,V.wrap(a.y-256);local f=a.phase_frame
        if m.pattern==0 then
            if f==2 then a.unused_angle=V.angle(a.x,a.y,c.bullets.player_x,c.bullets.player_y);t.spawn_type,t.pattern,t.group,t.count,t.speed,t.angle=2,57,38,32,40,0;tune();fire()end
            if f%4==0 then t.group,t.count,t.delta,t.speed,t.angle=45,2,12,52,a.unused_angle;tune();fire();sound(3)end
            if f>=32 then m.pattern,a.phase_frame=255,0 end
        elseif m.pattern==1 then
            if f>=32 then m.pattern,a.phase_frame,t.spawn_type,t.pattern,t.group,t.count,t.speed,t.angle=255,0,5,57,38,32,40,random:next16()%256;tune();fire(true);sound(9)end
        elseif m.pattern==2 then
            if f==1 then a.unused_angle=128 end
            if f%2==0 then t.group,t.count,t.delta,t.speed,t.angle=45,2,18,46,a.unused_angle;a.unused_angle=(a.unused_angle-8)%256;tune();fire();sound(3)end
            if f>=32 then m.pattern,a.phase_frame=255,0 end
        elseif m.pattern==3 then
            if f==1 then a.unused_angle=random:next16()%256 end
            if f%6==0 then t.spawn_type,t.pattern,t.group,t.speed,t.angle,t.count=2,76,38,32,a.unused_angle,24;tune();fire(true);sound(9);a.unused_angle=(a.unused_angle+6)%256 end
            if f>=32 then m.pattern,a.phase_frame=255,0 end
        elseif m.pattern==255 then
            if m.patterns_done<=11 then
                local g=gathers.scratch;g.x,g.y=a.x,a.y;local gf=V.wrap(f-64)
                if gf==0 or gf==2 or gf==4 then
                    if gf==0 then g.color=15 elseif gf==2 then g.color=9 end;F.gather.add(gathers,g,t,true);M.emit(sink,12,g.x,g.y,g.color,g.ring_points)
                end
                if f==64 then a.vx,a.vy=0,0 elseif f==68 then a.phase_frame,m.pattern,a.sprite=0,m.patterns_done%4,0 end
            end
            if a.phase_frame==1 then
                assert(m.patterns_done<12,'三面道中Boss越过十二次冲刺方向表')
                local angle=fly[m.patterns_done+1];if m.mirror~=0 then angle=(128-angle)%256 end;a.vx,a.vy=V.polar(angle,32)
                m.patterns_done,a.sprite,gathers.scratch.ring_points=(m.patterns_done+1)%256,1,8
            end
        end
        if a.y>=5888 or a.x<=0 or a.x>=6144 then a.phase=3 end
        local damage=M.hit(a,c,sink,384,384,4)
        if damage~=0 then
            a.hp,a.damaged=V.wrap(a.hp-damage),1
            if a.hp<=0 then
                bullets.zap_frame=1;M.emit(sink,9,0,0,1);M.reward(m,20-m.patterns_done,random,sink)
                a.phase,a.sprite,a.phase_frame,a.vx=254,4,0,0;M.emit(sink,2,a.x,a.y,96,48);sound(12);M.emit(sink,11,a.x,a.y,5)
            end
        end
    elseif a.phase==254 then
        if a.phase_frame==0 then M.emit(sink,8,0,0,12)end;M.tick(a)
        if a.phase_frame%16==0 then a.sprite=(a.sprite+1)%256;if a.sprite>=12 then a.phase=255 end end
    else M.reset(m)end;M.hp(a,c,sink,850)
end
function S.prepare_render(m,c)
    m.draws={};local a=m.actor;if a.y<=0 or a.y>=5888 or a.x<=0 or a.x>=6144 then return m.draws end
    if a.phase==254 then M.defeat_render(m,c)
    elseif a.phase<=2 then
        local pattern=144;if a.sprite==1 then local cel=M.trunc(math.fmod(a.phase_frame,16)/4);pattern=pattern+(math.fmod(a.phase_frame,32)<16 and cel or 3-cel)end
        M.draw(m,c,a.x,V.wrap(a.y-256),0,pattern%4294967296,a.damaged~=0);a.damaged=0
    end;return m.draws
end
return S
