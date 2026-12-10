-- TH05 boss/louise：蓝红旋转、镜像扇、扫射激光、转折环及末段瞄准。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local B=dofile('mod/GAME/original/pc98/th05_boss.lua');local Mid=dofile('mod/GAME/original/pc98/th05_midboss.lua');local L=dofile('mod/GAME/original/pc98/th05_lasers.lua');local Q={}
local function emit(c,slot,out)local t={};for k,v in pairs(c.bullet_template)do t[k]=v end;out('bullet',{slot=slot,template=t,special_parameter=c.special_parameter,special_angle=c.special_angle})end
local function finish(m)m.mode,m.phase_frame,m.sprite=0,0,180 end
function Q.charge(m,last,out)
    if m.phase_frame>=16 then
        if m.phase_frame<32 then m.sprite=184;out('gather_3stack',{frame=M.word(m.phase_frame-16),first=9,other=8});if m.phase_frame==16 then out('sound',8)end
        else if m.phase_frame==32 then m.sprite=188;return 1 end;if m.phase_frame<last then return 2 end;return 3 end
    end;return 0
end
function Q.flystep(m,speed,last,random)
    if m.phase_frame==1 then m.vx,m.vy=M.polar(random:next16()%256,speed)end
    m.x,m.y=M.word(m.x+m.vx),M.word(m.y+m.vy)
    if m.x<=768 or m.x>=5376 then m.vx=M.word(-m.vx)end;if m.y<=768 or m.y>=1536 then m.vy=M.word(-m.vy)end
    return m.phase_frame>=last
end
function Q.blue(m,c,host,out)
    local state,t=c.boss_state,c.bullet_template;local charge=Q.charge(m,64,out)
    if charge==1 then
        t.spawn_type,t.pattern,t.group,t.speed,t.spread,t.spread_delta,t.special_motion=0,44,2,state[10],5,6,10;state[15]=(1-state[15])%256;t.angle=state[15]~=0 and 32 or 96
        host.tune(t);out('sound',15);if state[10]<36 then state[10]=(state[10]+4)%256 end
    end
    if charge==1 or charge==2 then
        if m.phase_frame%2==0 then emit(c,0,out);t.angle=(t.angle+128)%256;emit(c,0,out);t.angle=(t.angle+(state[15]~=0 and 135 or 121))%256;t.speed=(t.speed+4)%256 end
    elseif charge==3 then finish(m)end
end
function Q.red(m,c,out)
    local state,t=c.boss_state,c.bullet_template;local charge=Q.charge(m,96,out)
    if charge==1 then
        assert(c.rank>=0 and c.rank<=3,'TH05 Louise只出现在四种本篇难度')
        t.spawn_type,t.pattern,t.group,t.speed,t.stack,t.stack_delta,t.angle=18,84,6,32,({10,12,12,14})[c.rank+1],({5,5,6,6})[c.rank+1],192
    elseif charge==2 then
        if m.phase_frame%2==0 then emit(c,0,out);t.angle=(t.angle+(state[15]~=0 and -8 or 8))%256;out('sound',15)end
    elseif charge==3 then finish(m)end
end
function Q.mirror(m,c,host,out)
    if m.phase_frame%32~=0 then return end
    local t=c.bullet_template;t.spawn_type,t.group,t.pattern=3,0,0;host.tune(t);t.speed=48
    local axis;if m.phase_frame%64==0 then t.angle,axis=36,64 else t.angle,axis=100,192 end
    for _=1,8 do local saved=t.angle;emit(c,0,out);t.angle=(t.angle+128)%256;emit(c,0,out);t.angle=(axis-t.angle)%256;emit(c,0,out);t.angle=(t.angle+128)%256;emit(c,0,out);t.angle=(saved+8)%256;t.speed=(t.speed-5)%256 end
end
function Q.sweep(m,c,random,out)
    local charge=Q.charge(m,128,out);local l=c.lasers.template
    if charge==1 then l.x,l.y,l.width,l.color,l.angle,l.active_age,l.speed=m.x,m.y,6,8,240,30,104;c.boss_state[15]=random:next16()%2 end
    if charge==1 or charge==2 then
        if(l.angle>=240 or l.angle<=128)and m.phase_frame%4==0 then
            if c.boss_state[15]~=0 then L.shootout(c.lasers,c,out)else l.angle=(128-l.angle)%256;L.shootout(c.lasers,c,out);l.angle=(128-l.angle)%256 end
            l.angle=(l.angle+10)%256
        end
    elseif charge==3 then finish(m)end
end
function Q.rings(m,c,random,host,out)
    local state,t=c.boss_state,c.bullet_template;local charge=Q.charge(m,64,out)
    if charge==1 then
        t.spawn_type,t.pattern,t.group,t.speed=18,84,11,state[10];if state[10]<32 then state[10]=(state[10]+4)%256 end
        t.spread,t.spread_delta,t.stack,t.stack_delta,t.angle,t.special_motion,c.special_parameter=24,8,5,9,0,2,1;c.special_angle=random:next16()%2~=0 and 32 or 224
        host.tune(t);out('sound',15);emit(c,2,out)
    elseif charge==3 then finish(m)end
end
function Q.pellets(m,c,host,out)
    if m.phase_frame%32~=0 then return end
    local t=c.bullet_template;t.spawn_type,t.group,t.pattern,t.special_motion,t.speed,t.spread,t.spread_delta=18,3,0,10,32,32,2;host.tune(t);t.angle=m.phase_frame%64==0 and 31 or 225;emit(c,2,out);out('sound',3)
end
function Q.update(m,p,c,score_digits,random,host,out)
    c.homing_x,c.homing_y=m.x,m.y;m.phase_frame=M.word(m.phase_frame+1);local t,g,state=c.bullet_template,c.gather_template,c.boss_state;t.spawn_type,t.x,t.y=0,m.x,m.y;g.x,g.y=m.x,m.y
    if m.phase==0 then
        if m.phase_frame==1 then m.hp,m.end_hp,g.radius,g.angle_delta,g.ring_points=4400,3000,1024,2,8 end
        B.hittest_invincible(m,c,host,out);if m.phase_frame>=128 then m.phase,m.phase_frame=1,0;out('sound',13);c.bg_bombing_func=c.louise_bg_func end
    elseif m.phase==1 then
        B.hittest_invincible(m,c,host,out);if m.phase_frame>=64 then m.phase,m.phase_frame,m.mode,m.phase_state,state[10],state[15]=2,0,1,0,24,0 end
    elseif m.phase==2 then
        local timed_out=false
        if m.mode==0 then if Q.flystep(m,16,96,random)then m.phase_frame=0;m.phase_state=(m.phase_state+1)%256;m.mode=m.phase_state%2+1;timed_out=m.phase_state>=20 end
        elseif m.mode==1 then Q.blue(m,c,host,out)elseif m.mode==2 then Q.red(m,c,out)end
        local hit=false;if not timed_out then hit=B.hittest(m,c,host,out)end
        if timed_out or hit then if hit then Mid.bonus(m,c,10,true,random,out)end;B.phase_next(m,p,c,1,1900,random,out)end
    elseif m.phase==3 or m.phase==6 then
        B.hittest(m,c,host,out);if m.phase_frame>=64 then m.phase_frame,m.phase,m.sprite=0,(m.phase+1)%256,188 end
    elseif m.phase==4 then
        Q.mirror(m,c,host,out);local timed_out=false
        if Q.flystep(m,14,128,random)then m.phase_frame=0;m.phase_state=(m.phase_state+1)%256;timed_out=m.phase_state>=20 end
        local hit=false;if not timed_out then hit=B.hittest(m,c,host,out)end
        if timed_out or hit then if hit then Mid.bonus(m,c,10,true,random,out)end;B.phase_next(m,p,c,2,500,random,out);state[14],state[10]=0,20 end
    elseif m.phase==5 then
        local timed_out=false
        if m.mode==0 then
            if Q.flystep(m,48,48,random)then m.mode=(state[14]+1)%256;state[14]=(1-state[14])%256;m.phase_frame=0;m.phase_state=(m.phase_state+1)%256;timed_out=m.phase_state>=20 end
        elseif m.mode==1 then Q.sweep(m,c,random,out)elseif m.mode==2 then Q.rings(m,c,random,host,out)end
        local hit=false;if not timed_out then hit=B.hittest(m,c,host,out)end
        if timed_out or hit then if hit then Mid.bonus(m,c,10,true,random,out)end;B.phase_next(m,p,c,1,0,random,out)end
    elseif m.phase==7 then
        Q.pellets(m,c,host,out);local timed_out=false
        if Q.flystep(m,8,128,random)then m.phase_frame=0;m.phase_state=(m.phase_state+1)%256;if m.phase_state>=10 then m.phase_state=0;timed_out=true end end
        local hit=false;if not timed_out then hit=B.hittest(m,c,host,out)end
        if timed_out or hit then if hit then m.phase_state=1 end;m.phase_frame,m.phase=0,253 end
    else B.defeat_update(m,p,c,10,score_digits,random,out)end
    out('hud_hp',{current=m.hp,maximum=4400})
end
function Q.render(m,c,out)
    local large=m.phase==254;out('boss_sprite',{left=math.floor(m.x/16),top=math.floor(m.y/16)-16,pattern=m.sprite+(large and 0 or math.floor(c.frame_mod16/4)),large=large,white=not large and m.damage~=0})
    out('explosions_small_update',0);out('explosions_big_update',0)
end
return Q
