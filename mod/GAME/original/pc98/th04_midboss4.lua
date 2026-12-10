-- TH04 port64/midboss4.cpp：四面两次道中遭遇、瞄准翻转与横向撤离，N0zoM1z0 MIT。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local M=dofile('mod/GAME/original/pc98/th04_midboss_common.lua')
local S={activate=M.activate,reset=M.reset}
function S.new(previous)local m=M.new(previous);m.pattern,m.patterns_done,m.unused_state,m.aim_toggle=0,0,0,1;return m end
function S.prepare(previous)
    local m=S.new(previous);local a=m.actor;a.active,a.start_frame,a.hp,a.sprite=false,2800,1200,0;a.x,a.px,a.y,a.py,a.vx,a.vy=2304,2304,-512,-512,64,32;return m
end
function S.update(m,c,bullets,gathers,random,sink)
    local a,t=m.actor,bullets.scratch;local function sound(id)M.emit(sink,1,0,0,id)end
    local function tune()B.tune(t,c.bullets.rank,c.bullets.performance)end
    local function fire(fixed)M.emit(sink,10,t.x,t.y,t.angle,t.speed);B.add(bullets,t,c.bullets,random,false,fixed)end
    M.emit(sink,3,a.x,a.y)
    if a.phase==0 then
        M.move(a);M.tick(a);M.hit(a,c,sink,384,384,10)
        if a.phase_frame>=48 then a.phase,a.phase_frame,a.vx,a.vy=(a.phase+1)%256,0,0,0;m.unused_state,m.pattern,m.patterns_done=0,0,0 end
    elseif a.phase==1 then
        M.move(a);M.tick(a);t.spawn_type,t.x,t.y=1,a.x,V.wrap(a.y-256);local f=a.phase_frame
        if m.pattern<4 and f<=24 then
            a.sprite=M.trunc(f/8)%256
            if f==24 then sound(6);if m.pattern==2 then t.angle=a.x<3072 and 54 or 86;m.aim_toggle=(m.aim_toggle+1)%256 elseif m.pattern==3 then t.angle=224 end end
        elseif m.pattern==0 then
            if f<128 then
                if f%4==0 then
                    t.group,t.count,t.delta,t.speed,t.angle=46,2,6,random:next16()%24+32,(random:next16()%96-48)%256;tune();fire()
                    t.spawn_type,t.pattern,t.speed,t.angle=2,58,random:next16()%24+32,(random:next16()%96-48)%256;fire();sound(3)
                end
            elseif f<152 then a.sprite=M.trunc(V.wrap(159-f)/8)%256 else a.phase_frame,m.pattern=0,255 end
        elseif m.pattern==1 then
            if f<=120 then
                if f%8==0 then t.group,t.count,t.delta,t.speed,t.angle=46,(random:next16()%4)*2+1,random:next16()%8+10,50,0;tune();fire(true)end
                local mod32=(f-25)%32;if mod32==0 then a.unused_angle=V.angle(a.x,a.y,c.bullets.player_x,c.bullets.player_y)end
                if mod32%4==0 then t.spawn_type,t.group,t.pattern,t.speed,t.angle=2,0,92,(mod32*3+40)%256,a.unused_angle;tune();fire(true);sound(3)end
            elseif f<144 then a.sprite=M.trunc(V.wrap(151-f)/8)%256 else a.phase_frame,m.pattern=0,255 end
        elseif m.pattern==2 then
            if f<=136 then
                if(f-25)%16==0 then
                    t.group=47;t.angle=m.aim_toggle%2==1 and V.angle(a.x,a.y,c.bullets.player_x,c.bullets.player_y)or(t.angle-8)%256
                    local previous=t.angle;sound(3);t.spawn_type,t.pattern=2,58;tune();t.speed,t.count,t.delta=16,12,7;fire(true)
                    t.angle=((a.x>3072 and -96 or 96)-t.angle)%256;fire(true);t.angle=previous
                end
            elseif f<160 then a.sprite=M.trunc(V.wrap(165-f)/8)%256 else a.phase_frame,m.pattern=0,255 end
        elseif m.pattern==3 then
            if f<128 then
                if math.floor(f/2)%2==0 then
                    t.group,t.count,t.delta,t.speed=45,3,6,60;if a.x<3072 then t.angle=(128-t.angle)%256 end;tune();fire()
                    if a.x<3072 then t.angle=(128-t.angle)%256 end;sound(3);t.angle=(t.angle+6)%256
                end
            elseif f<152 then a.sprite=M.trunc(V.wrap(159-f)/8)%256 else a.phase_frame,m.pattern=0,255 end
        elseif m.pattern==255 then
            if f==1 then a.vx=a.x>=2880 and -64 or 64
            elseif m.patterns_done<8 then
                if a.x<=768 or a.x>=5376 then a.vx,a.phase_frame=0,0;m.patterns_done=(m.patterns_done+1)%256;m.pattern=m.patterns_done%4 end
            elseif a.x<=-512 or a.x>=6656 then a.phase=3 end
        end
        if a.y>=5888 or a.x<=0 or a.x>=6144 then a.phase=255 end
        local damage=M.hit(a,c,sink,384,384,4)
        if damage~=0 then
            a.hp,a.damaged=V.wrap(a.hp-damage),1
            if a.hp<=0 then
                bullets.zap_frame=1;M.emit(sink,9,0,0,1);M.reward(m,30-m.patterns_done,random,sink);M.emit(sink,8,0,0,12)
                a.phase,a.sprite,a.phase_frame,a.vx=254,4,0,0;M.emit(sink,2,a.x,a.y,96,48);sound(12);M.emit(sink,11,a.x,a.y,a.start_frame==2800 and 4 or 5)
            end
        end
    elseif a.phase==254 then
        a.vx,a.vy=0,0;M.move(a);M.tick(a)
        if a.phase_frame%16==0 then a.sprite=(a.sprite+1)%256;if a.sprite>=12 then a.phase,a.hp=(a.phase+1)%256,0 end end
    else
        M.reset(m)
        if a.start_frame==2800 then a.start_frame,a.x,a.px,a.y,a.py,a.vx,a.vy,a.hp,a.sprite,a.phase_frame=5600,3840,3840,-512,-512,-64,32,1200,0,0;return end
    end;M.hp(a,c,sink,1200)
end
function S.prepare_render(m,c)
    m.draws={};local a=m.actor;if a.y<=0 or a.y>=5888 or a.x<=0 or a.x>=6144 then return m.draws end
    if a.phase<=2 then M.draw(m,c,a.x,V.wrap(a.y-256),0,156+a.sprite+(a.x>=3072 and 4 or 0),a.damaged~=0);a.damaged=0
    elseif a.phase==254 then M.defeat_render(m,c)end;return m.draws
end
return S
