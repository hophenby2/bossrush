-- TH05 boss/sara/sara.cpp：三阶段八种随机攻击、激光走廊及原入场时钟。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local B=dofile('mod/GAME/original/pc98/th05_boss.lua');local Mid=dofile('mod/GAME/original/pc98/th05_midboss.lua');local L=dofile('mod/GAME/original/pc98/th05_lasers.lua');local bit=require('bit');local S={}
local function emit(c,slot,out)local t={};for k,v in pairs(c.bullet_template)do t[k]=v end;out('bullet',{slot=slot,template=t,special_parameter=c.special_parameter,special_angle=c.special_angle})end
function S.pattern(m,c,random,host,out)
    local frame,t,state=m.phase_frame,c.bullet_template,c.boss_state;local pattern=c.sara_pattern
    if pattern==1 or pattern==2 then
        if frame%2==0 then local index=pattern==1 and 15 or 14;t.spawn_type,t.pattern,t.group,t.angle,t.speed=2,44,0,state[index],24;host.tune(t);emit(c,0,out);state[index]=(state[index]+(pattern==1 and -10 or 10))%256 end
    elseif pattern==3 then
        if frame==32 then t.spawn_type,t.pattern,t.group,t.angle,t.spread,t.spread_delta,t.stack,t.stack_delta,t.speed=18,48,9,0,5,16,5,7,16;host.tune(t);emit(c,0,out);out('sound',15)end
    elseif pattern==4 then
        if frame%8==0 then t.spawn_type,t.pattern,t.group,t.angle,t.stack,t.stack_delta,t.speed=18,48,6,(m.angle+state[13]-128)%256,8,6,16;host.tune(t);emit(c,0,out);state[13]=(state[13]-8)%256;out('sound',15)end
    elseif pattern==5 then
        if frame%8==0 then
            t.spawn_type,t.pattern,t.group,t.angle,t.spread,t.spread_delta,t.special_motion,t.speed=16,0,2,(random:next16()%(frame*2)-frame+64)%256,3,3,10,16+bit.band(random:next16(),31);host.tune(t);emit(c,2,out)
            t.spawn_type,t.pattern,t.group,t.angle,t.speed=3,44,0,(random:next16()%(frame*2)-frame+64)%256,24+bit.band(random:next16(),31);host.tune(t);emit(c,0,out);out('sound',3)
        end
    elseif pattern==6 then
        if frame%16==0 then t.spawn_type,t.pattern,t.group,t.angle,t.speed,t.spread=2,48,4,random:next16()%256,32,12;host.tune(t);emit(c,0,out);out('sound',3)end
    elseif pattern==7 or pattern==8 then
        if frame%8==0 then
            local index=pattern==7 and 15 or 14;t.spawn_type,t.group,t.spread,t.pattern,t.angle,t.speed=0,4,3,44,state[index],state[13]
            if frame%16==0 then t.speed=math.floor(t.speed/2)end;host.tune(t);emit(c,0,out);out('sound',3);state[index]=(state[index]+(pattern==7 and 6 or -6))%256;state[13]=(state[13]+4)%256
        end
    else error('TH05 Sara攻击回调未知')end
end
function S.phase2_pattern(m,c,random,host,out)
    local state=c.boss_state
    if m.phase_frame<16 then
        out('gather_3stack',{frame=M.word(m.phase_frame-1),first=9,other=8})
        if m.phase_frame==1 then out('sound',8);state[15],state[14],state[13]=128,0,8 end;return
    end
    if B.fly_random(m,c,M.word(m.phase_frame-16),random)then m.phase_frame,m.mode=0,0 end
    S.pattern(m,c,random,host,out)
end
function S.phase3_pattern(m,c,random,host,out)
    local frame,state=m.phase_frame,c.boss_state
    if frame<32 then
        out('gather_3stack',{frame=M.word(frame-16),first=9,other=8})
        if frame==16 then out('sound',8);m.sprite,state[15],state[14],state[13]=188,56,72,24 end;return
    end
    if frame<64 or frame<96 and frame%2==0 or frame<128 and frame%4==0 or frame<160 and frame%8==0 then m.sprite=(m.sprite+1)%256 end
    if m.sprite>=192 then m.sprite=188 end
    S.pattern(m,c,random,host,out)
    if m.phase_frame>=state[9]then m.phase_frame,m.mode,m.sprite=0,0,180 end
end
function S.corridor(m,c,out)
    local frame,t,state=m.phase_frame,c.bullet_template,c.boss_state;local lasers=c.lasers
    if frame==1 then m.sprite=188 end
    if frame==32 then
        local l=lasers.template;l.x,l.y,l.angle,l.color,l.width=m.x,m.y,224,8,8;L.fixed(lasers,0,true,out);l.angle=160;L.fixed(lasers,1,true,out)
        state[15],state[14],state[13]=0,1,1;return
    end
    if frame<=32 then return end
    if frame==64 then L.grow(lasers,0,out);L.grow(lasers,1,out)end
    local right,left=lasers.entities[0],lasers.entities[1]
    if frame%state[13]==0 and left.angle>74 then
        right.angle,left.angle=(right.angle+1)%256,(left.angle-1)%256
        if left.angle==128 or left.angle==96 or left.angle==88 or left.angle==80 then state[13]=(state[13]+1)%256 end
    end
    if c.frame_mod16==0 then
        assert(c.rank>=0 and c.rank<=3,'TH05 Sara只出现在四种本篇难度')
        t.spawn_type,t.angle,t.group,t.special_motion,t.spread,t.spread_delta,t.speed,t.pattern=16,state[15],2,10,c.rank+5,1,32,0;emit(c,2,out)
        t.group,t.speed,t.spread,t.pattern=13,16,state[14],44;emit(c,0,out);state[15]=(state[15]+14)%256
    end
    if frame%64==0 and state[14]<8 then state[14]=(state[14]+1)%256 end
end
local function select_pattern(m,c,random,delay,limit)
    if not B.fly_random(m,c,M.word(m.phase_frame-delay),random)then return false end
    m.phase_frame=0;m.phase_state=(m.phase_state+1)%256;if m.phase_state>=limit then return true end
    repeat m.mode=random:next16()%4+1 until m.mode~=c.boss_state[10]
    c.boss_state[10]=m.mode;c.sara_pattern=(m.phase-2)*4+m.mode;return false
end
function S.update(m,p,c,score_digits,random,host,out)
    c.homing_x,c.homing_y=m.x,m.y;m.phase_frame=M.word(m.phase_frame+1)
    local t,g,state=c.bullet_template,c.gather_template,c.boss_state;t.spawn_type,t.x,t.y=0,m.x,m.y;g.x,g.y=m.x,m.y
    if m.phase==0 then
        if m.phase_frame==1 then m.hp,m.end_hp=4650,2550 end
        B.hittest_invincible(m,c,host,out)
        if m.phase_frame>=224 then
            if m.phase_frame==224 then g.x,g.y,g.radius,g.ring_points,g.angle_delta,g.color=m.x,m.y,5120,32,3,9 end
            if m.phase_frame%8==0 then out('gather_only',0)end
            if m.phase_frame==224 then g.color=8 end
        end
        if m.phase_frame>=256 then g.radius,g.angle_delta,g.ring_points=1024,2,8;m.phase,m.phase_frame=1,0;out('sound',13);c.bg_bombing_func=c.sara_bg_func end
    elseif m.phase==1 then
        B.hittest_invincible(m,c,host,out)
        if m.phase_frame>=32 then m.phase,m.phase_frame,m.mode,m.phase_state,state[10],state[9]=2,0,0,0,255,64;c.bg_bombing_func=c.sara_bg_func end
    elseif m.phase==2 or m.phase==3 then
        local old_phase=m.phase;local timed_out=false
        if m.mode==0 then timed_out=select_pattern(m,c,random,old_phase==2 and state[9]or 16,old_phase==2 and 32 or 24)
        elseif old_phase==2 then S.phase2_pattern(m,c,random,host,out);if m.phase_frame==0 and state[9]>12 then state[9]=(state[9]-12)%256 end
        else S.phase3_pattern(m,c,random,host,out);if m.phase_frame==0 and state[9]<180 then state[9]=(state[9]+24)%256 end end
        local hit=false;if not timed_out then hit=B.hittest(m,c,host,out)end
        if timed_out or hit then
            if hit then Mid.bonus(m,c,5,true,random,out)end
            B.phase_next(m,p,c,old_phase==2 and 1 or 2,old_phase==2 and 450 or 0,random,out)
            if old_phase==2 then state[9]=80 end
        end
    elseif m.phase==4 then
        S.corridor(m,c,out);local finish=false
        if m.phase_frame>=1300 then m.phase_state=0;finish=true elseif B.hittest(m,c,host,out)then m.phase_state=1;finish=true end
        if finish then L.stop(c.lasers,0);L.stop(c.lasers,1);m.phase_frame,m.phase=0,253 end
    else B.defeat_update(m,p,c,10,score_digits,random,out)end
    out('hud_hp',{current=m.hp,maximum=4650})
end
function S.render(m,c,out)
    local pattern=m.sprite;local large=m.phase==254
    if not large then if pattern==184 or pattern==186 then pattern=pattern+math.floor(c.frame_mod8/4)elseif pattern==180 then pattern=pattern+math.floor(c.frame_mod16/4)end end
    out('boss_sprite',{left=math.floor(m.x/16),top=math.floor(m.y/16)-16,pattern=pattern,large=large,white=not large and m.damage~=0})
    out('explosions_small_update',0);out('explosions_big_update',0)
end
return S
