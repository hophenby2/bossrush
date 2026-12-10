-- TH04 port64/midboss.cpp：一面道中Boss完整出场、双射线、击破与滚动绘制，N0zoM1z0 MIT。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local M=dofile('mod/GAME/original/pc98/th04_midboss_common.lua')
local S={activate=M.activate,reset=M.reset}
function S.new(previous)
    local m=M.new(previous);if not previous then local a=m.actor;a.x,a.px,a.y,a.py,a.vy=3072,3072,5888,5888,16 end;return m
end
function S.update(m,c,bullets,random,sink)
    local a=m.actor;local function sound(id)M.emit(sink,1,0,0,id)end
    local function circle(radius,count)M.emit(sink,2,a.x,a.y,radius,count)end
    local function homing()M.emit(sink,3,a.x,a.y)end
    local function defeat()a.phase,a.sprite,a.phase_frame,a.vy=254,4,0,0;circle(128,48);sound(12);M.emit(sink,7,0,0,4)end
    if a.phase==0 then
        a.vy=-16;M.move(a)
        local function tiles(first)
            for i=0,3 do M.emit(sink,0,V.wrap(a.x-(i%2==0 and 256 or 0)),V.wrap(a.y-(i<2 and 256 or 0)),first+i%2+(i>=2 and 16 or 0))end
        end
        tiles(40);M.tick(a)
        if a.phase_frame>=288 then
            a.phase,a.phase_frame,a.vy=1,0,2;tiles(42);a.sprite=136;a.y=V.wrap(a.y-64+c.scroll_fraction);a.vram_y=M.vram(a.y,c);circle(48,32);sound(9)
        end
    elseif a.phase==1 or a.phase==2 then
        local phase=a.phase;M.move(a);homing();M.tick(a)
        if phase==1 then
            if a.sprite<139 then if a.phase_frame%8==0 then a.sprite=(a.sprite+1)%256 end
            elseif a.phase_frame>=96 then a.phase,a.phase_frame,a.sprite=2,0,140;a.y=V.wrap(a.y-256);a.vram_y=M.vram(V.wrap(a.y-256),c);circle(48,32);sound(9)end
        elseif a.sprite<146 then if a.phase_frame%8==0 then a.sprite=(a.sprite+2)%256 end
        else a.phase,a.phase_frame=3,0 end
        M.hit(a,c,sink,phase==1 and 256 or 384,phase==1 and 192 or 256,10)
    elseif a.phase==3 then
        M.move(a)
        if c.scroll_speed>2 then defeat()
        else
            homing();M.tick(a);local damage=M.hit(a,c,sink,384,256)
            local t=bullets.scratch;t.spawn_type,t.x,t.y=1,a.x,V.wrap(a.y-16)
            if a.y<4096 then
                if a.phase_frame==1 then a.pattern_angle=1 end
                if a.phase_frame%8==0 then
                    t.spawn_type,t.pattern,t.angle,t.speed,t.group,t.special_motion=2,76,a.pattern_angle,32,0,255;B.tune(t,c.bullets.rank,c.bullets.performance)
                    local function fire()M.emit(sink,10,t.x,t.y,t.angle,t.speed);B.add(bullets,t,c.bullets,random,true)end
                    fire();t.angle=(128-a.pattern_angle)%256;fire();a.pattern_angle=(a.pattern_angle+12)%256
                end
            end
            if damage~=0 then a.hp=V.wrap(a.hp-damage)
                if a.hp>0 then a.damaged=1;sound(4)
                else B.zap(bullets);M.emit(sink,9,0,0,1);M.reward(m,5,random,sink);defeat()end
            end
        end
    elseif a.phase==254 then
        if a.phase_frame==0 then M.emit(sink,8,0,0,12)end;M.tick(a)
        if a.phase_frame%16==0 then a.sprite=(a.sprite+1)%256;if a.sprite>=12 then a.phase=255 end end
    else M.reset(m)end;M.hp(a,c,sink,620)
end
function S.prepare_render(m,c)
    m.draws={};local a=m.actor
    if a.phase==1 then M.draw(m,c,a.x,a.y,16,a.sprite)
    elseif a.phase==2 or a.phase==3 then
        local top,bottom=V.wrap(a.y-256),V.wrap(a.y+256)
        if a.phase==2 then M.draw(m,c,a.x,top,0,a.sprite);M.draw(m,c,a.x,bottom,0,a.sprite+1)
        else M.draw(m,c,a.x,top,0,math.floor(c.frame/8)%5+147,a.damaged~=0);M.draw(m,c,a.x,bottom,0,146,a.damaged~=0);a.damaged=0 end
    elseif a.phase==254 then M.defeat_render(m,c)end;return m.draws
end
return S
