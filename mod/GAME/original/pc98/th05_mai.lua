-- TH05四面舞单人战：双36轮攻击、旋转固定激光与可击破反击雪弹。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local B=dofile('mod/GAME/original/pc98/th05_boss.lua');local Mid=dofile('mod/GAME/original/pc98/th05_midboss.lua');local Snow=dofile('mod/GAME/original/pc98/th05_b4balls.lua');local L=dofile('mod/GAME/original/pc98/th05_lasers.lua');local Y=dofile('mod/GAME/original/pc98/th05_yuki.lua');local bit=require('bit');local A={render=Y.render}
local function emit(c,slot,out)local t={};for k,v in pairs(c.bullet_template)do t[k]=v end;out('bullet',{slot=slot,template=t,special_parameter=c.special_parameter,special_angle=c.special_angle})end
local function finish(m)m.phase_frame,m.mode=0,0;return true end
local function pursuit(m,c,random)if m.phase_state>=2 and m.phase_frame>=64 then B.fly_random(m,c,m.phase_frame%64,random)end end
local function eight_fans(t,c,out)for _=1,8 do emit(c,0,out);t.spread_delta,t.speed=(t.spread_delta+8)%256,(t.speed+6)%256 end;out('sound',3)end
function A.pattern(m,c,pattern,random,host,out)
    local frame,t,s,state=m.phase_frame,c.bullet_template,c.custom[0],c.boss_state
    if pattern==1 then
        if frame==32 then t.spawn_type,t.group,t.pattern,t.spread,t.angle,m.sprite=16,2,46,2,64,192
        elseif frame>32 then
            if frame%16==0 then t.spread_delta,t.speed=12,48;eight_fans(t,c,out)end;if frame==160 then return finish(m)end;pursuit(m,c,random)
        end
    elseif pattern==2 then
        if frame==32 then t.spawn_type,t.group,c.special_parameter,t.special_motion,t.pattern,t.stack,t.stack_delta,t.speed,m.sprite,state[15]=16,6,1,2,116,c.rank+4,16,32,192,96
        elseif frame>32 then
            if frame%16==0 then
                if frame%32==0 then t.angle,c.special_angle=state[15],192 else t.angle,c.special_angle=(128-state[15])%256,64 end;emit(c,3,out);state[15]=(state[15]+9)%256;out('sound',3)
            end;if frame==192 then return finish(m)end;pursuit(m,c,random)
        end
    elseif pattern==3 or pattern==4 or pattern==5 then
        local cycle=(frame-32)%256
        if cycle==0 then
            if pattern==5 then s.speed,s.angle,s.val3,s.val2,s.sprite=48,128,24,1,212;t.spawn_type,t.group,t.pattern,t.spread,t.speed=18,12,0,4,32
            else t.spawn_type,t.group,t.special_motion,t.pattern,t.speed,t.angle=18,pattern==3 and 2 or 4,2,116,48,0;if pattern==3 then t.spread,t.spread_delta=3,12 else t.spread=24 end end;host.tune(t)
        end
        if cycle<=128 and cycle%(pattern==3 and 4 or 16)==0 then
            if pattern==5 then for _,delta in ipairs({16,-16,-16})do s.angle=(s.angle+delta)%256;Snow.add(c)end;s.angle=(s.angle+4)%256
            else emit(c,0,out);t.angle=(t.angle+(pattern==3 and 6 or 1))%256 end
        end
    elseif pattern==6 then
        if frame==32 then m.sprite,s.speed,s.val3,s.val2,s.sprite=192,48,24,1,212
        elseif frame>32 then
            if frame%16==0 then
                t.spawn_type,t.group,t.pattern,t.spread,t.angle,t.spread_delta,t.speed=16,2,45,2,64,12,48;eight_fans(t,c,out);t.group,t.pattern,t.spread,t.speed=12,0,3,32
                if frame%32==0 then s.angle=(M.angle(s.x,s.y,c.player_x,c.player_y)+32)%256;Snow.add(c);s.angle=(s.angle-32)%256;Snow.add(c);s.angle=(s.angle-32)%256;Snow.add(c)end
            end;if frame==224 then return finish(m)end;pursuit(m,c,random)
        end
    elseif pattern==7 then
        if frame==32 then t.spawn_type,t.group,c.special_parameter,t.special_motion,t.pattern,t.spread,t.spread_delta,t.stack,t.stack_delta,t.speed,m.sprite,c.special_angle=16,8,1,2,116,2,8,2,8,48,192,182
        elseif frame>32 then
            if frame%16==0 then t.angle=128;emit(c,3,out);c.special_angle=(-c.special_angle)%256;t.angle=0;emit(c,3,out);c.special_angle=(-c.special_angle+8)%256;out('sound',3)end
            if frame==192 then return finish(m)end;pursuit(m,c,random)
        end
    elseif pattern==8 then
        if frame==32 then m.sprite,s.speed,s.val3,s.val2,s.angle,s.sprite=192,28,6,1,128,212
        elseif frame>32 then
            if frame<=128 then t.spawn_type,t.group,t.pattern,t.spread,t.speed=16,13,46,8,24;if frame%4==0 then s.angle=state[10];Snow.add(c);state[10]=(state[10]+state[11])%256;out('sound',3)end
            else state[11]=(-state[11])%256;state[10]=state[11]<127 and 0 or 128;return finish(m)end
        end
    elseif pattern==9 then
        if frame==16 then m.sprite=192;local delta=bit.band(random:next16(),15)+16;local l=c.lasers.template;l.active_age,l.shrink_age,l.angle=32,90,(64-delta-math.floor(delta/2))%256;L.fixed(c.lasers,0,false,out);for i=1,3 do l.angle=(l.angle+delta)%256;L.fixed(c.lasers,i,false,out)end;state[13]=248
        elseif frame>32 then
            if frame<=128 then
                if frame%8==0 then t.spawn_type,t.group,t.pattern,t.stack,t.stack_delta,t.speed,t.special_motion,c.special_parameter,t.angle=16,6,116,8,6,24,8,1,state[13];emit(c,2,out);t.angle=(128-state[13])%256;emit(c,2,out);state[13]=(state[13]+8)%256;if state[13]>48 then state[13]=248 end;out('sound',3)end
                t.spawn_type,t.group,t.pattern,t.spread,t.speed=16,13,46,6,24
            else return finish(m)end
        end
    else error('TH05舞单人攻击回调未知')end;return false
end
function A.laser_cycle(m,c,random,host,out)
    local state,l=c.boss_state,c.lasers.template
    if m.phase_frame==32 then
        l.color,l.width=8,8;local phase=random:next16();c.mai_laser_count=c.rank+5
        for i=0,c.mai_laser_count-1 do l.angle=(math.floor(i*256/c.mai_laser_count)+phase%256)%256;L.fixed(c.lasers,i,true,out)end
        c.mai_laser_fraction,c.mai_laser_speed,c.mai_laser_pattern,state[15],state[10]=0,1,3,1,0
    elseif m.phase_frame>32 then
        local phase=(m.phase_frame-32)%256
        for i=0,c.mai_laser_count-1 do local e=c.lasers.entities[i];e.x,e.y=m.x,m.y end
        if phase==160 then for i=0,c.mai_laser_count-1 do L.grow(c.lasers,i,out)end
        elseif phase==212 then for i=0,c.mai_laser_count-1 do c.lasers.entities[i].flag=6 end
        elseif phase==180 then state[15]=(-state[15])%256 end
        if phase<=112 then c.mai_laser_speed=math.min(128,M.word(c.mai_laser_speed+c.frame_mod2))
        elseif phase<=192 then c.mai_laser_speed=math.max(0,M.word(c.mai_laser_speed-2))
        else c.mai_laser_speed=M.word(c.mai_laser_speed+c.frame_mod2);if phase>212 and bit.band(random:next16(),31)==0 then m.phase_frame=M.word(m.phase_frame+255-phase)end end
        if phase==0 then c.mai_laser_pattern=state[10]%3+3;state[10]=(state[10]+1)%256 end
        if m.phase_frame>=288 then A.pattern(m,c,c.mai_laser_pattern,random,host,out);if m.phase_frame>=544 and phase<=96 then B.fly_random(m,c,phase-32,random)end end
        c.mai_laser_fraction=M.word(c.mai_laser_fraction+c.mai_laser_speed)
        if c.mai_laser_fraction>=16 then
            local delta=math.floor(c.mai_laser_fraction/16)*state[15];c.mai_laser_fraction=c.mai_laser_fraction%16;for i=0,c.mai_laser_count-1 do local e=c.lasers.entities[i];e.angle=(e.angle+delta)%256 end
        end
    end;return false
end
function A.update(m,p,c,digits,random,host,out)
    c.homing_x,c.homing_y=m.x,m.y;local t,g,s,l,state=c.bullet_template,c.gather_template,c.custom[0],c.lasers.template,c.boss_state;t.x,t.y,g.x,g.y,l.x,l.y,s.x,s.y=m.x,m.y,m.x,m.y,m.x,m.y,m.x,m.y;m.phase_frame=M.word(m.phase_frame+1)
    if m.phase==0 then
        if m.phase_frame==1 then m.hp,m.end_hp,g.radius,g.angle_delta,g.ring_points,m.sprite=7800,5800,1024,2,8,180;c.boss_sprite_left,c.boss_sprite_right,c.boss_sprite_stay,s.sprite=182,181,180,212 end
        B.hittest_invincible(m,c,host,out);if m.phase_frame>=64 then m.phase,m.phase_frame=1,0;out('sound',13);c.bg_bombing_func=c.mai_yuki_bg_func end
    elseif m.phase==1 then
        B.hittest_invincible(m,c,host,out);if m.phase_frame>=64 then m.sprite,m.phase,m.phase_frame,c.boss_custombullets_render=204,2,0,c.b4balls_render_func end
    elseif m.phase==2 then
        B.hittest_invincible(m,c,host,out)
        if B.fly_towards(m,c,3072,1536)then m.sprite,m.phase,m.phase_frame,m.mode,m.phase_state=188,3,0,1,0;out('explosion_small',4);out('circle_growing',{x=m.x,y=m.y});c.boss_solo_pattern=1;c.boss_sprite_left,c.boss_sprite_right,c.boss_sprite_stay=190,189,188 end
    elseif m.phase==3 or m.phase==7 or m.phase==9 then
        local completed=false
        if m.mode==0 then
            if B.fly_random(m,c,m.phase_frame-(m.phase==9 and 4 or 32),random)then
                m.phase_frame,m.mode=0,(m.mode+1)%256;m.phase_state=(m.phase_state+1)%256
                if m.phase_state>=(m.phase==9 and 20 or 36)then completed=true;if m.phase==9 then m.phase_state=0 end
                else c.boss_solo_pattern=m.phase==3 and(m.phase_state%2+1)or m.phase==7 and(m.phase_state%2+6)or(m.phase_state%2+8)end
            end
        elseif m.mode==1 then A.pattern(m,c,c.boss_solo_pattern,random,host,out)end
        if not completed and B.hittest(m,c,host,out)then if m.phase==9 then m.phase_state=1 else Mid.bonus(m,c,10,true,random,out)end;completed=true end
        if completed then
            if m.phase==9 then out('explosion_small',4);m.phase_frame,m.phase,c.boss_custombullets_render=0,253,c.null_near;Snow.reset(c)
            else B.phase_next(m,p,c,1,m.phase==3 and 2800 or 0,random,out)end
        end
    elseif m.phase==4 or m.phase==6 or m.phase==8 then
        B.hittest(m,c,host,out)
        if B.fly_towards(m,c,3072,m.phase==4 and 2048 or 1536)then local phase=m.phase;m.phase,m.phase_frame=(m.phase+1)%256,0;if phase~=4 then state[10],state[11]=128,252 end end
    elseif m.phase==5 then
        A.laser_cycle(m,c,random,host,out);local completed=m.phase_frame>=5000
        if not completed and B.hittest(m,c,host,out)then Mid.bonus(m,c,10,true,random,out);completed=true end
        if completed then for i=0,9 do L.stop(c.lasers,i)end;B.phase_next(m,p,c,3,1200,random,out)end
    else B.defeat_update(m,p,c,70,digits,random,out);return end
    Snow.update(c,host,out);out('hud_hp',{current=m.hp,maximum=7800})
end
return A
