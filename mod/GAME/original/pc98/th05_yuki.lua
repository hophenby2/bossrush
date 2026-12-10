-- TH05四面雪单人战：两轮独立计数、雪弹十字、加速弹与36轮末段。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local B=dofile('mod/GAME/original/pc98/th05_boss.lua');local Mid=dofile('mod/GAME/original/pc98/th05_midboss.lua');local Snow=dofile('mod/GAME/original/pc98/th05_b4balls.lua');local bit=require('bit');local Y={}
local function emit(c,slot,out)local t={};for k,v in pairs(c.bullet_template)do t[k]=v end;out('bullet',{slot=slot,template=t,special_parameter=c.special_parameter,special_angle=c.special_angle})end
local function finish(m)m.phase_frame,m.mode=0,0;return true end
local function pursuit(m,c,offset,random)if m.phase_state>=2 and m.phase_frame>=64 then B.fly_random(m,c,m.phase_frame%64-offset,random)end end
function Y.pattern(m,c,pattern,random,host,out)
    local frame,t,s,state=m.phase_frame,c.bullet_template,c.custom[0],c.boss_state
    if pattern==1 then
        if frame==48 then state[15],state[14]=random:next16()%256,1;t.spawn_type,t.group,t.special_motion,t.pattern,t.spread,t.speed=16,4,10,50,c.rank+5,54;m.sprite=208;host.tune(t)
        elseif frame>48 then
            if frame%2==0 then t.angle=state[15];state[15]=(state[15]+state[14])%256;emit(c,2,out);if frame%16==0 then state[15]=(state[15]+state[14]*12)%256 end;out('sound',3)end
            if frame==160 then state[14]=(-state[14])%256 end;if frame==256 then return finish(m)end;pursuit(m,c,0,random)
        end
    elseif pattern==2 then
        if frame==8 then t.angle,t.spawn_type,t.group,m.sprite,t.pattern=128,18,2,208,48
        elseif frame>8 then
            if frame%2==0 then t.speed,t.spread,t.spread_delta=bit.band(random:next16(),31)+8,bit.band(random:next16(),7),6;host.tune(t);emit(c,0,out);t.angle=(t.angle+6)%256;out('sound',3)end
            if frame==256 then return finish(m)end;pursuit(m,c,0,random)
        end
    elseif pattern==3 then
        if frame==8 then t.spawn_type,t.group,t.pattern,t.spread=18,4,0,24;host.tune(t);m.sprite=208
        elseif frame>8 then
            if frame%16==0 then t.angle,t.speed=random:next16()%256,bit.band(random:next16(),31)+32;emit(c,0,out);out('sound',15)end
            if frame==160 then return finish(m)end;pursuit(m,c,32,random)
        end
    elseif pattern==4 then
        if frame<32 then out('gather_3stack',{frame=M.word(frame-16),first=9,other=8});t.spawn_type,t.group,t.pattern,t.spread,t.spread_delta,t.angle=18,3,48,5,12,0;host.tune(t);m.sprite,s.speed=208,64
        else
            if frame%32==0 then t.speed=bit.band(random:next16(),31)+16;emit(c,0,out);s.angle=M.angle(s.x,s.y,c.player_x,c.player_y);Snow.add(c);for _,delta in ipairs({-12,-12,36,12})do s.angle=(s.angle+delta)%256;Snow.add(c)end;out('sound',15)end
            if frame==160 then return finish(m)end;pursuit(m,c,32,random)
        end
    elseif pattern==5 then
        if frame<32 then out('gather_3stack',{frame=M.word(frame-16),first=9,other=8});m.sprite,s.speed=208,32
        else
            if frame==32 then out('sound',15)end
            if frame%4==0 then for _=1,4 do Snow.add(c);s.angle=(s.angle+64)%256 end;s.angle=(s.angle+state[13])%256 end
            if frame==64 then finish(m);state[13]=(-state[13])%256;return true end
        end
    elseif pattern==6 then
        if frame==24 then t.spawn_type,t.group,t.pattern,t.stack,t.stack_delta,t.angle,t.speed=18,6,84,8,6,16,32;host.tune(t);m.sprite=208
        elseif frame>=24 then
            if frame%2==0 then t.angle=state[15];emit(c,0,out);state[15]=(state[15]+state[14])%256;out('sound',15)end
            if frame==64 then state[14]=(-state[14])%256;state[15]=state[14]<127 and 16 or 112;return finish(m)end
            if m.phase_state>2 then B.fly_random(m,c,frame%64-25,random)end
        end
    elseif pattern==7 then
        if frame==8 then t.spawn_type,t.group,t.special_motion,c.special_parameter,t.pattern,t.spread,m.sprite,t.speed=16,12,3,1,84,c.rank*2+4,208,32
        elseif frame>8 then if frame%4==0 then emit(c,2,out)end;if frame>=128 then B.fly_random(m,c,frame%64-(frame<320 and 32 or 0),random)end end
    else error('TH05雪单人攻击回调未知')end;return false
end
function Y.update(m,p,c,digits,random,host,out)
    c.homing_x,c.homing_y=m.x,m.y;local t,g,s,state=m.phase_frame,c.gather_template,c.custom[0],c.boss_state;c.bullet_template.x,c.bullet_template.y,g.x,g.y,s.x,s.y=m.x,m.y,m.x,m.y,m.x,m.y;m.phase_frame=M.word(t+1)
    if m.phase==0 then
        if m.phase_frame==1 then m.hp,m.end_hp,g.radius,g.angle_delta,g.ring_points,m.sprite=7900,4600,1024,2,8,196;c.boss_sprite_left,c.boss_sprite_right,c.boss_sprite_stay,s.sprite=198,197,196,216 end
        B.hittest_invincible(m,c,host,out);if m.phase_frame>=64 then m.phase,m.phase_frame=1,0;out('sound',13);c.bg_bombing_func=c.mai_yuki_bg_func end
    elseif m.phase==1 then
        B.hittest_invincible(m,c,host,out);if m.phase_frame>=64 then m.sprite,m.phase,m.phase_frame,c.boss_custombullets_render=204,2,0,c.b4balls_render_func end
    elseif m.phase==2 then
        B.hittest_invincible(m,c,host,out)
        if B.fly_towards(m,c,3072,1536)then m.sprite,m.phase,m.phase_frame,m.mode,m.phase_state=204,3,0,1,0;c.boss2.x,c.boss2.y=m.x,M.word(m.y+256);out('circle_growing',{x=m.x,y=m.y});out('explosion_small',4);c.boss_solo_pattern=1;c.boss_sprite_left,c.boss_sprite_right,c.boss_sprite_stay=206,205,204 end
    elseif m.phase==3 or m.phase==5 or m.phase==9 then
        local completed=false
        if m.mode==0 then
            local done=m.phase==9 and m.phase_frame>=8
            if m.phase~=9 then done=B.fly_towards(m,c,m.phase==3 and c.boss2.x or m.x,m.phase==3 and c.boss2.y or 1536)end
            if done then
                if m.phase==3 then c.boss2.x,c.boss2.y=m.x,1536 end;m.phase_frame,m.mode=0,(m.mode+1)%256;m.phase_state=(m.phase_state+1)%256
                if m.phase_state>=(m.phase==3 and 12 or m.phase==5 and 24 or 36)then completed=true;if m.phase==9 then m.phase_state=0 end
                elseif m.phase==3 then c.boss_solo_pattern=m.phase_state%2+1
                elseif m.phase==5 then c.boss_solo_pattern=m.phase_state%2+3
                else c.boss_solo_pattern=m.phase_state%5==0 and 5 or 6 end
            end
        elseif m.mode==1 then Y.pattern(m,c,c.boss_solo_pattern,random,host,out)end
        if not completed and B.hittest(m,c,host,out)then if m.phase==9 then m.phase_state=1 else Mid.bonus(m,c,10,true,random,out)end;completed=true end
        if completed then
            if m.phase==9 then out('explosion_small',4);m.phase_frame,m.phase,c.boss_custombullets_render=0,253,c.null_near;Snow.reset(c)
            else B.phase_next(m,p,c,m.phase==3 and 1 or 2,m.phase==3 and 3200 or 1200,random,out)end
        end
    elseif m.phase==4 or m.phase==6 or m.phase==8 then
        B.hittest(m,c,host,out)
        if B.fly_towards(m,c,3072,1536)then
            m.phase,m.phase_frame=(m.phase+1)%256,0
            if m.phase==5 then c.boss_solo_pattern,m.mode=3,1 elseif m.phase==9 then c.boss_solo_pattern,m.mode,state[14],state[15],state[13]=5,1,8,16,248 end
        end
    elseif m.phase==7 then
        Y.pattern(m,c,7,random,host,out);local completed=m.phase_frame>=2000
        if not completed and B.hittest(m,c,host,out)then Mid.bonus(m,c,10,true,random,out);completed=true end
        if completed then B.phase_next(m,p,c,3,0,random,out)end
    else B.defeat_update(m,p,c,50,digits,random,out);return end
    Snow.update(c,host,out);out('hud_hp',{current=m.hp,maximum=7900})
end
function Y.render(m,c,out)
    local large=m.phase==254;local pattern=m.sprite;if not large and(pattern==208 or pattern==192)then pattern=pattern+math.floor(c.frame_mod8/2)end
    out('boss_sprite',{left=math.floor(m.x/16),top=math.floor(m.y/16)-16,pattern=pattern,large=large,white=not large and m.damage~=0});out('explosions_small_update',0);out('explosions_big_update',0)
end
return Y
