-- TH05六面神绮：13阶段、翅膀与Devil共享工作字节、63大玉和蛇弹。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local B=dofile('mod/GAME/original/pc98/th05_boss.lua');local Mid=dofile('mod/GAME/original/pc98/th05_midboss.lua');local Balls=dofile('mod/GAME/original/pc98/th05_b6balls.lua');local C=dofile('mod/GAME/original/pc98/th05_cheetos.lua');local L=dofile('mod/GAME/original/pc98/th05_lasers.lua');local bit=require('bit');local S={}
local function emit(c,slot,out)local t={};for k,v in pairs(c.bullet_template)do t[k]=v end;out('bullet',{slot=slot,template=t,special_parameter=c.special_parameter,special_angle=c.special_angle})end
local function wing_x(m,random)return M.word(random:next16()%4096+m.x-2048)end
local function wing_y(m,random)return M.word(m.y-random:next16()%1024+256)end
local function origin(t,m,r,a)local x,y=M.polar(a%256,r);t.x,t.y=M.word(m.x+x),M.word(m.y+y)end
local function tone(c,value)c.palette_tone,c.palette_changed=value,1 end
function S.early(m,c,random,host,out)
    local frame,t,state=m.phase_frame,c.bullet_template,c.boss_state;local pattern=c.shinki_early_pattern
    if pattern==1 then
        if frame==32 then t.spawn_type,t.pattern,t.speed,t.group,t.special_motion,t.angle,t.spread=18,45,32,4,10,random:next16()%256,16;state[15]=bit.band(random:next16(),1)~=0 and 2 or 254;host.tune(t);out('sound',15)end
        if frame%4==0 then emit(c,2,out);t.speed,t.angle=(t.speed+8)%256,(t.angle+state[15])%256 end;return frame==60
    elseif pattern==2 then
        if frame==32 then t.spawn_type,t.pattern,t.group,t.angle,t.spread,state[15]=18,44,4,random:next16()%256,16,({16,12,8,4})[c.rank+1]end
        assert(state[15]~=0,'TH05神绮双速环间隔未初始化')
        if frame%state[15]==0 then origin(t,m,random:next16()%512,t.angle);t.speed=32;emit(c,0,out);t.speed,t.angle=64,(t.angle+8)%256;emit(c,0,out);out('sound',3)end;return frame==96
    elseif pattern==3 then
        if frame==32 then t.spawn_type,t.speed,t.group,t.spread=18,28,13,3;host.tune(t);out('sound',15)end
        if frame%2==0 then t.pattern,t.x=52,M.word(t.x-256);emit(c,0,out);t.pattern,t.x=116,M.word(t.x+512);emit(c,0,out)end;return B.fly_random(m,c,frame-64,random)
    elseif pattern==4 then
        if frame==32 then t.spawn_type,t.pattern,t.group,t.angle,t.spread,t.spread_delta=18,44,9,0,2,4;t.stack,t.stack_delta,t.speed=({5,6,6,7})[c.rank+1],({12,12,13,13})[c.rank+1],32 end
        if frame%4==0 then emit(c,0,out);out('sound',15)end;return B.fly_random(m,c,frame-64,random)
    else error('TH05神绮前段回调未知')end
end
function S.charge_early(m,c,random,host,out)
    if m.phase_frame<32 then
        out('gather_3stack',{frame=M.word(m.phase_frame-16),first=7,other=6})
        if m.phase_frame==2 then m.sprite=181;local t=c.bullet_template;t.spawn_type,t.pattern,t.group,t.speed,t.spread=19,48,4,60,16;host.tune(t);out('sound',8)end
    elseif S.early(m,c,random,host,out)then m.sprite,m.phase_frame,m.mode=180,0,0 end
end
function S.wing_preparation(m,c,random,host,out)
    local frame,state=m.phase_frame,c.boss_state
    if frame==16 then
        for i,angle in ipairs({80,72,64,64,56,48})do c.lasers.template.angle=angle;L.fixed(c.lasers,i-1,true,out)end;out('sound',8);m.sprite,state[15],state[14]=181,0,100
    end
    if frame<=16 then return false end
    if c.lasers.entities[2].angle<128 then
        if c.frame_mod2~=0 then for i=0,5 do local e=c.lasers.entities[i];e.angle=(e.angle+(i<3 and 1 or -1))%256 end;tone(c,state[14]);state[14]=(state[14]+1)%256 end;return false
    end
    if state[15]==0 then
        local t=c.bullet_template;t.spawn_type,t.pattern,t.group=18,44,0;host.tune(t)
        for _=1,50 do t.x,t.y=wing_x(m,random),wing_y(m,random);t.angle=random:next16()%96+16;t.speed=(random:next16()%64+24)%256;emit(c,0,out)end
        m.sprite=184;for i=0,5 do L.grow(c.lasers,i,out)end;out('sound',15);c.shake_time=8
    else tone(c,c.frame_mod2~=0 and 150 or 100);if state[15]>=8 then tone(c,100);for i=0,5 do L.stop(c.lasers,i)end;return true end end
    state[15]=(state[15]+1)%256;return false
end
function S.rain(m,c,random,host,out)
    if m.phase_frame<=128 then return end
    local t,s=c.bullet_template,c.custom[0]
    if m.phase_frame%8==0 then s.x,s.y=random:next16()%6144,random:next16()%1024+512;s.angle,s.speed,s.sprite=64,random:next16()%32+48,200;Balls.add(c);out('sound',3)end
    if m.phase_frame%24==0 then t.x,t.y=wing_x(m,random),M.word(m.y-random:next16()%1024);t.spawn_type,t.pattern,t.group,t.spread,t.spread_delta,t.angle,t.speed=18,44,3,5,({16,12,10,8})[c.rank+1],0,48;host.tune(t);emit(c,0,out)end
end
function S.walls(m,c,random,out)
    local frame,state,t,s=m.phase_frame,c.boss_state,c.bullet_template,c.custom[0]
    if frame<128 then return end;if frame==128 then state[14],state[15]=({128,48,32,24})[c.rank+1],({32,40,48,56})[c.rank+1]end
    local cycle=frame%state[14]
    if cycle%8==0 then t.pattern,t.spawn_type,t.group,t.speed,t.spread,t.spread_delta,t.angle=45,18,2,random:next16()%32+48,6,8,104;emit(c,0,out);t.angle=24;emit(c,0,out)
        if cycle==0 then s.sprite,s.speed,s.angle=11,64,random:next16()%3*64;C.add(c.cheetos);out('sound',3)end
    end
end
function S.purple(m,c,random,out)
    local frame=m.phase_frame
    if frame<160 then return false elseif frame<192 then m.y=M.word(m.y+(frame%2~=0 and 32 or -32))
    elseif frame==192 then local s=c.custom[0];s.sprite=201;for _=1,16 do s.x,s.y=wing_x(m,random),wing_y(m,random);s.angle,s.speed=random:next16()%64+32,random:next16()%64+32;Balls.add(c)end;m.sprite=192;out('sound',15);c.shake_time=8 end;return frame==200
end
function S.symmetric(m,c,out)
    local frame,state,s,t=m.phase_frame,c.boss_state,c.custom[0],c.bullet_template
    if frame<=128 then return end;if frame==129 then state[15]=({96,32,28,24})[c.rank+1]end
    if frame%state[15]==0 then s.angle,s.speed,s.sprite=M.angle(s.x,s.y,c.player_x,c.player_y),64,201;Balls.add(c)end
    if frame%4==0 then local cycle=frame%128;t.x=M.word(t.x-2048);t.group,t.special_motion,t.spread,t.spread_delta,t.spawn_type,t.speed,t.pattern,t.angle=2,10,3,2,18,40,84,(cycle<64 and cycle*3 or 64-cycle*3)%256;emit(c,2,out);t.angle,t.x=(128-t.angle)%256,M.word(t.x+4096);emit(c,2,out);out('sound',15)end
end
function S.devil(m,c,random,out)
    local frame,t,s,l,state=m.phase_frame,c.bullet_template,c.custom[0],c.lasers.template,c.boss_state
    if frame<192 then return end
    if(m.hp<=5600 or frame>=1800)and c.shinki_laser_grow_delay==0 then l.width,l.angle,l.color,l.x=6,64,14,M.word(l.x+1536);L.fixed(c.lasers,0,true,out);for i=1,3 do l.x=M.word(l.x-1024);L.fixed(c.lasers,i,true,out)end;c.shinki_laser_grow_delay=M.word(c.shinki_laser_grow_delay+1);out('explosion_small',0)end
    local function col(angle)t.angle=angle%256;emit(c,1,out)end
    if frame%4==0 then
        if frame==192 then state[14],state[15],state[13],state[12],state[11],state[10],state[8],state[9],state[7]=32,0,({64,40,32,28})[c.rank+1],0,0,0,64,64,0 end
        t.spawn_type,t.pattern,t.group=18,84,2;if state[15]==64 and state[12]==0 then state[12]=(state[12]+1)%256 end;t.spread,t.spread_delta,t.speed=state[12]==0 and 1 or 3,48,112
        t.x=M.word(t.x+1536);col(state[15]);t.x=M.word(t.x-1024);col(state[14]);t.x=M.word(t.x-1024);col(128-state[14]);t.x=M.word(t.x-1024);col(128-state[15])
        if state[12]==0 then state[15],state[14]=(state[15]+4)%256,(state[14]+2)%256
        else
            t.pattern,t.spawn_type,t.spread,t.spread_delta=0,16,3,48;t.x=M.word(t.x+3072);col(128+state[15]);t.x=M.word(t.x-1024);col(128+state[14]);t.x=M.word(t.x-1024);col(-state[14]);t.x=M.word(t.x-1024);col(-state[15])
            if state[11]==0 then state[15],state[14]=(state[15]-2)%256,(state[14]-1)%256;if state[15]==48 then state[11]=(state[11]+1)%256 end
            else state[15],state[14]=(state[15]+2)%256,(state[14]+1)%256;if state[15]==64 then state[11]=(state[11]-1)%256 end end
        end
        if state[12]~=0 and frame%state[13]==0 then s.x,s.y=wing_x(m,random),wing_y(m,random);s.angle,s.speed,s.sprite=M.angle(s.x,s.y,c.player_x,c.player_y),60,201;Balls.add(c)end;out('sound',3)
    end
    local delay=c.shinki_laser_grow_delay
    if delay==0 then return elseif delay<64 then c.shinki_laser_grow_delay=M.word(delay+1)
    elseif delay==64 then for i=0,3 do L.grow(c.lasers,i,out)end;c.shinki_laser_grow_delay=M.word(delay+1)
    elseif state[10]==0 then if state[15]==48 then state[10]=(state[10]+1)%256 end
    elseif frame%8==0 then
        c.lasers.entities[0].angle,c.lasers.entities[1].angle,c.lasers.entities[2].angle,c.lasers.entities[3].angle=state[9],state[8],(128-state[8])%256,(128-state[9])%256
        if state[7]==0 then state[9],state[8]=(state[9]+1)%256,(state[8]-1)%256;if state[8]==56 then state[7]=(state[7]+1)%256 end
        else state[9],state[8]=(state[9]-1)%256,(state[8]+1)%256;if state[8]==65 then state[7]=(state[7]-1)%256 end end
        if m.hp<=3800 or frame>=2500 then c.shinki_laser_grow_delay=M.word(delay+1);if delay==65 then state[13]=({52,20,16,12})[c.rank+1];out('explosion_small',0)end end
    end
end
function S.spirals(m,c,random,out)
    local frame,s,t,state=m.phase_frame,c.custom[0],c.bullet_template,c.boss_state
    if frame<128 then return end;if frame==128 then s.angle,state[15],state[14]=0,0,0 end
    if frame%8==0 then s.sprite=200;origin(s,m,1024,s.angle);Balls.add(c);s.angle=(s.angle+128)%256;origin(s,m,1024,s.angle);Balls.add(c);s.angle=(s.angle-120)%256;out('sound',3)end
    if frame>=256 then local cycle=frame%256
        if frame%8==0 and cycle<128 then t.spawn_type,t.group,t.angle,t.pattern,t.speed,t.spread=18,4,state[15],84,32,12;emit(c,0,out);state[15]=(state[15]-2)%256 end
        if frame>=512 and frame%8==0 and cycle>=128 then t.spawn_type,t.group,t.angle,t.pattern,t.speed,t.spread=18,4,state[14],0,32,12;emit(c,0,out);state[14]=(state[14]+4)%256 end
    end;if frame>=720 then B.fly_random(m,c,(frame-720)%128-96,random)end
end
function S.float(m,c)
    if c.frame_mod4~=0 then return end
    if c.shinki_float_direction==0 then m.vy=M.word(m.vy+1);if m.vy>=16 then c.shinki_float_direction=(c.shinki_float_direction+1)%256 end
    else m.vy=M.word(m.vy-1);if m.vy<=-16 then c.shinki_float_direction=(c.shinki_float_direction-1)%256 end end;m.y=M.word(m.y+m.vy)
end
function S.wing(m,c,random,host,out)
    if c.shinki_wing_pattern==1 then S.rain(m,c,random,host,out)elseif c.shinki_wing_pattern==2 then S.walls(m,c,random,out)elseif c.shinki_wing_pattern==3 then S.symmetric(m,c,out)elseif c.shinki_wing_pattern==4 then S.devil(m,c,random,out)else error('TH05神绮翅膀攻击回调未知')end
end
function S.update(m,p,c,digits,random,host,out)
    c.homing_x,c.homing_y=m.x,m.y;local t,g,s,l,state=c.bullet_template,c.gather_template,c.custom[0],c.lasers.template,c.boss_state;t.x,t.y,g.x,g.y,l.x,l.y,s.x,s.y=m.x,m.y,m.x,m.y,m.x,m.y,m.x,m.y;m.phase_frame=M.word(m.phase_frame+1)
    if m.phase==0 then
        if m.phase_frame==1 then m.hp,m.end_hp,g.radius,g.angle_delta,g.ring_points,m.sprite,m.vy=22800,20600,1024,2,8,180,0;c.boss_sprite_left,c.boss_sprite_right,c.boss_sprite_stay=183,182,180;for pattern=200,207 do out('convert_tiny',pattern)end end
        B.hittest_invincible(m,c,host,out);if m.phase_frame>=192 then m.phase,m.phase_frame=1,0;out('sound',13);c.bg_bombing_func=c.shinki_bg_func end
    elseif m.phase==1 then
        B.hittest_invincible(m,c,host,out);if m.phase_frame==32 then c.palette0.r,c.palette0.g,c.palette0.b,c.palette_changed=0,0,0,1 end;if m.phase_frame>=64 then m.phase,m.mode,m.phase_frame,c.shinki_early_pattern,state[10]=2,1,0,1,0 end
    elseif m.phase==2 or m.phase==3 then
        local completed=false
        if m.mode==0 then if B.fly_random(m,c,m.phase_frame-32,random)then m.phase_frame,m.phase_state,m.mode=0,(m.phase_state+1)%256,(m.mode+1)%256;c.shinki_early_pattern=state[10]*2+m.phase_state%2+1;completed=m.phase_state>=16 end
        elseif m.mode==1 then S.charge_early(m,c,random,host,out)end
        if not completed and B.hittest(m,c,host,out)then Mid.bonus(m,c,10,true,random,out);completed=true end
        if completed then if state[10]==0 then B.phase_next(m,p,c,1,18400,random,out);m.mode,c.shinki_early_pattern=1,3 else B.phase_next(m,p,c,1,14600,random,out)end;state[10]=(state[10]+1)%256 end
    elseif m.phase==4 then
        B.hittest(m,c,host,out);if B.fly_towards(m,c,3072,1280)then m.phase,m.phase_frame=5,0 end
    elseif m.phase==5 then
        B.hittest(m,c,host,out);if S.wing_preparation(m,c,random,host,out)then m.phase,m.phase_frame,m.vy,c.boss_custombullets_render=6,0,0,c.shinki_custom_render_func;c.boss_hitbox_rx=({800,560,720,800})[c.playchar+1];c.shinki_wing_pattern,state[10]=1,0 end
    elseif m.phase==6 or m.phase==7 or m.phase==9 or m.phase==10 then
        local late=m.phase>=9;local pal=c.palette0
        if late then
            if pal.b>0 then if c.frame_mod8==0 then pal.b=pal.b-1 end;c.palette_changed=1 elseif pal.r<128 then if c.frame_mod16==0 then pal.r=pal.r+1 end;c.palette_changed=1 end
        elseif pal.b<128 then if c.frame_mod16==0 then pal.b=pal.b+1 end;c.palette_changed=1 end
        S.float(m,c);S.wing(m,c,random,host,out);local completed=m.phase_frame>=3000
        if not completed then
            completed=B.hittest(m,c,host,out)
            if late and c.bombing~=0 then m.hp=M.word(m.hp+m.damage-1);completed=false end
            if completed then Mid.bonus(m,c,25,true,random,out)end
        end
        if completed then
            if state[10]==0 then B.phase_next(m,p,c,2,late and 2800 or 11600,random,out);c.shinki_wing_pattern=late and 4 or 2;m.phase_frame=0;state[10]=(state[10]+1)%256
            else B.phase_next(m,p,c,3,late and 0 or 8600,random,out);if late then c.shake_time=16;for i=0,3 do L.stop(c.lasers,i)end end end
        end
    elseif m.phase==8 then
        if c.palette0.b>0 then if c.frame_mod8==0 then c.palette0.b=c.palette0.b-1 end;c.palette_changed=1 end
        B.hittest(m,c,host,out);if S.purple(m,c,random,out)then m.phase,m.phase_frame,c.shinki_wing_pattern,state[10]=9,0,3,0 end
    elseif m.phase==11 then
        B.hittest(m,c,host,out);tone(c,m.phase_frame%2==0 and 150 or 100)
        if m.phase_frame>16 then m.phase,m.sprite,c.boss_hitbox_rx,c.palette0.r,c.palette0.b=12,180,384,96,0;out('sound',13)end
    elseif m.phase==12 then
        S.spirals(m,c,random,out);local completed=m.phase_frame>=3000
        if not completed and B.hittest(m,c,host,out)then m.phase_state=1;completed=true end
        if completed then out('explosion_small',4);m.phase_frame,m.phase=0,253 end
    else B.defeat_update(m,p,c,65,digits,random,out)end
    Balls.update(c);c.cheetos.player_hit=c.player_hit;C.update(c.cheetos,c);c.player_hit=c.cheetos.player_hit;out('hud_hp',{current=m.hp,maximum=22800})
end
function S.render(m,c,out)
    local left,top=math.floor(m.x/16),math.floor(m.y/16)-16
    if m.phase==254 then out('boss_sprite',{left=left,top=top,pattern=m.sprite,large=true})
    else
        if m.sprite<184 then out('boss_sprite',{left=left,top=top,pattern=m.sprite,white=m.damage~=0})
        else left,top=left-96,top-16;local pattern=m.sprite+(m.damage~=0 and 4 or 0);for i=0,3 do out('wing_sprite',{left=left+i*64,top=top,pattern=pattern+i})end end;m.damage=0
    end;out('explosions_small_update',0);out('explosions_big_update',0)
end
function S.custom_render(c,out)Balls.render(c,out);C.render(c.cheetos,out)end
return S
