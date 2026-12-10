-- TH04 port64/midbossx.cpp：Extra道中轨道、波形移动、定时掉落与出场，N0zoM1z0 MIT。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local M=dofile('mod/GAME/original/pc98/th04_midboss_common.lua')
local S={new=M.new,activate=M.activate,reset=M.reset}
function S.prepare(previous)
    local m=M.new(previous);local a=m.actor;a.active,a.start_frame,a.x,a.px,a.y,a.py,a.vx,a.vy,a.hp,a.sprite,a.unused_angle=false,5400,-256,-256,4096,4096,64,-64,4096,0,96;return m
end
function S.update(m,c,bullets,random,sink)
    local a,t=m.actor,bullets.scratch;local function sound(id)M.emit(sink,1,0,0,id)end
    local function fire(special)B.tune(t,c.bullets.rank,c.bullets.performance);M.emit(sink,10,t.x,t.y,t.angle,t.speed);B.add(bullets,t,c.bullets,random,special)end
    local function orbit()
        a.px,a.py=a.x,a.y;local dx,dy=V.polar(a.unused_angle,a.hp);a.x,a.y=V.wrap(3072+dx),V.wrap(1536+dy);a.unused_angle=(a.unused_angle-2)%256
    end
    local function wave()
        a.px,a.py=a.x,a.y;if a.phase_frame==1 then a.vx,a.unused_angle=16,0 end;a.x=V.wrap(a.x+a.vx)
        if a.phase<=5 and(a.x<=256 or a.x>=5888)then a.vx=V.wrap(-a.vx)end
        local _,dy=V.polar(a.unused_angle,a.hp);a.y=V.wrap(1536+dy);a.unused_angle=(a.unused_angle+2)%256
    end
    local function ring(count,speed)t.group,t.count,t.angle,t.speed=38,count%256,random:next16()%256,speed%256;fire()end
    local function advance(clock)a.phase_frame,a.phase=clock,(a.phase+1)%256 end
    t.x,t.y,t.spawn_type=a.x,a.y,1
    if a.phase<=2 then
        orbit();M.tick(a)
        if a.phase==1 then if a.hp<896 then a.hp=V.wrap(a.hp+8)end elseif a.hp>128 then a.hp=V.wrap(a.hp-32)end
        if a.phase_frame>=128 then
            if c.frame%16==0 then if a.phase==2 then t.spawn_type,t.pattern=5,57;ring(32,M.trunc(a.phase_frame/4)+10);sound(3)else ring(32,48)end end
            if a.phase_frame>=320 then advance(0)end
        end
    elseif a.phase==3 then
        if a.phase_frame<128 then orbit()
        else
            wave();if c.frame%16==0 then
                t.spawn_type,t.special_motion,t.group,t.count,t.delta,t.pattern,t.speed,t.angle=2,135,45,5,12,59,32,random:next16()%16+184;bullets.special_parameter=2;fire(true);sound(9)
            end;if a.hp<768 then a.hp=V.wrap(a.hp+8)end
        end;M.tick(a);if a.phase_frame>=640 then advance(0)end
    elseif a.phase==4 then
        wave();if a.phase_frame>=160 and c.frame%16==0 then ring(32,32);ring(16,48)end;M.tick(a);if a.phase_frame>=440 then advance(2)end
    elseif a.phase==5 then
        wave();local f=a.phase_frame
        if f==250 or f==258 or f==266 or f==274 or f==350 or f==358 or f==366 or f==374 or f==450 then sound(9);M.emit(sink,11,a.x,a.y,f==450 and 5 or(f<350 and 2 or 3))
        elseif f==290 or f==298 or f==306 or f==314 or f==390 or f==398 or f==406 or f==414 or f==490 or f==498 or f==506 or f==514 then
            sound(3);t.group,t.count,t.delta,t.angle,t.speed=46,5,6,0,64;fire()
        end;M.tick(a);if a.phase_frame>=520 then advance(2)end
    elseif a.phase==6 then wave();M.tick(a);if a.x<=-256 or a.x>=6400 then M.reset(m)end end
end
function S.prepare_render(m,c)
    m.draws={};local a=m.actor;if a.y<=-256 or a.x<=-256 or a.x>=6272 then return m.draws end
    M.draw(m,c,a.x,a.y,16,148+math.floor(c.frame%16/4));return m.draws
end
return S
