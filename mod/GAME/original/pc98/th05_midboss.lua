-- TH05 midboss/lifecycle.cpp、default.cpp、stage1.cpp与原绘制/失效函数。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local F={}
function F.new()
    return{x=0,y=0,px=0,py=0,vx=0,vy=0,frames_until=0,hp=0,sprite=0,phase=0,phase_frame=0,damage=0,angle=0,invalidate=0,render=0,update=0,render_func=0,update_func=0,defeat_angle=0}
end
function F.reset(m,c)m.invalidate,m.render,m.update=c.null_near,c.null_near,c.null_far;m.hp=0 end
function F.activate(m,frame,c)
    if m.frames_until~=frame%65536 then return end
    m.invalidate,m.render,m.update=c.midboss_invalidate_func,m.render_func,m.update_func;m.phase,m.phase_frame,c.midboss_active=0,0,1
end
function F.bonus(center,c,units,boss,random,out)
    units=units%65536;local value=boss and 1000 or 1280
    c.score_delta=(c.score_delta+(boss and units*value or units*value%65536))%4294967296;c.pointnum_times_2=0
    local left,top=M.word(center.x-1024),M.word(center.y-1024)
    for _=1,units do local x=M.word(left+random:next16()%2048);x=math.max(0,math.min(6144,x));local y=M.word(top+random:next16()%2048)
        out('pointnum',{x=x,y=y,points=value,yellow=true})
    end
    if boss then c.boss_phase_timed_out=0 end
end
function F.defeat(m,c)
    if m.phase==254 then
        if m.phase_frame==1 then c.shake_time,c.midboss_active=10,0 end
        if m.phase_frame%16==0 then m.sprite=(m.sprite+1)%256;if m.sprite>=12 then m.phase=255 end end
    else F.reset(m,c)end
end
function F.hittest(m,c,rx,ry,sound,host,out)
    c.against_boss=1;c.shot_box_x,c.shot_box_y,c.shot_box_rx,c.shot_box_ry=m.x,m.y,M.word(rx),M.word(ry)
    local damage=assert(host.shots_hittest(c))%65536;if damage~=0 then out('sound',sound)end;c.against_boss=0;return damage
end
local function emit(c,slot,out)local copy={};for k,v in pairs(c.bullet_template)do copy[k]=v end;out('bullet',{slot=slot,template=copy,special_parameter=c.special_parameter,special_angle=c.special_angle})end
function F.pattern1(m,c,random,host,out)
    local interval=m.hp<=200 and 12 or 16;if m.phase_frame%interval~=0 then return end
    local t=c.bullet_template;t.spawn_type,t.pattern,t.speed,t.group,t.special_motion,t.spread,t.spread_delta=0,0,32,2,10,4,2
    t.angle=c.boss_angle;c.boss_angle=(c.boss_angle+20)%256;host.tune(t);emit(c,2,out)
    t.group,t.spawn_type,t.speed,t.pattern=0,2,24,44;host.tune(t);t.angle=random:next16()%256
    local dx,dy=M.polar(t.angle,512);t.x,t.y=M.word(m.x+dx),M.word(m.y+dy);emit(c,0,out)
end
function F.update1(m,c,random,host,out)
    local t=c.bullet_template;t.x,t.y=m.x,m.y;m.phase_frame=M.word(m.phase_frame+1)
    if m.phase==0 then if m.phase_frame>=256 then m.phase,m.phase_frame,m.sprite=1,0,204 end
    elseif m.phase==1 or m.phase==2 then
        F.hittest(m,c,192,192,10,host,out)
        if m.phase_frame>=64 then m.phase=(m.phase+1)%256;m.phase_frame,m.vx,c.boss_angle=0,0,224 end
    elseif m.phase==3 then
        F.pattern1(m,c,random,host,out);m.damage=F.hittest(m,c,384,384,4,host,out)%256;m.hp=M.word(m.hp-m.damage)
        m.vx=M.word(math.floor((M.word(1000-m.hp)%4294967296*1024)%4294967296/1000))
        m.px,m.py=m.x,m.y;local dx,dy=M.polar(m.angle,m.vx);m.x,m.y=M.word(3072+dx),M.word(1536+dy);m.angle=(m.angle-2)%256
        local finish=true
        if m.phase_frame<1500 then
            if m.hp>0 then finish=false else c.bullet_zap=1;F.bonus(m,c,5,false,random,out);out('item',{x=m.x,y=m.y,type=3})end
        end
        if finish then m.phase,m.sprite,m.phase_frame=254,4,0;out('sparks_circle',{x=m.x,y=m.y,radius=128,count=48});out('sound',12)end
    else F.defeat(m,c);out('hud_hp',{current=m.hp,maximum=1000});return end
    out('hud_hp',{current=m.hp,maximum=1000});c.homing_x,c.homing_y=m.x,m.y
end
function F.move2(m,c)
    m.px,m.py=m.x,m.y;local dx,dy=M.polar(m.angle,m.vx);m.x,m.y=M.word(c.orbit_center_x+dx),M.word(c.orbit_center_y+dy)
    c.orbit_center_x=M.word(c.orbit_center_x+(c.boss_state[14]+128)%256-128)
    if c.orbit_center_x<2048 then c.boss_state[14]=(c.boss_state[14]+2)%256 elseif c.orbit_center_x>4096 then c.boss_state[14]=(c.boss_state[14]-2)%256 end
    if c.boss_state[15]==0 then m.vx=M.word(m.vx+16);if m.vx>1024 then c.boss_state[15]=1 end
    else m.vx=M.word(m.vx-16);if m.vx<=16 then c.boss_state[15]=0 end end
    m.angle=(m.angle-2)%256
end
function F.pattern2(m,c,random,host,out)
    if c.frame_mod16~=0 then return end
    local t=c.bullet_template;t.spawn_type,t.pattern,t.group,t.stack,t.stack_delta,t.speed,t.angle=16,48,6,3,8,24,random:next16()%256;host.tune(t);emit(c,0,out)
    t.spawn_type,t.pattern,t.group,t.spread,t.speed,t.angle=18,0,13,m.hp<=600 and 6 or m.hp<=800 and 4 or 3,24,random:next16()%256;host.tune(t);emit(c,0,out)
end
function F.pattern2_final(m,c,random,host,out)
    if c.frame_mod4~=0 then return end
    local t=c.bullet_template;t.spawn_type,t.pattern,t.group,t.stack,t.stack_delta,t.speed,t.angle=16,44,6,3,15,24,random:next16()%256;host.tune(t);emit(c,0,out)
end
local function move(m)m.px,m.py=m.x,m.y;m.x,m.y=M.word(m.x+m.vx),M.word(m.y+m.vy)end
function F.update2(m,c,random,host,out)
    local t=c.bullet_template;t.x,t.y=m.x,m.y;m.phase_frame=M.word(m.phase_frame+1)
    if m.phase==0 then
        move(m);F.hittest(m,c,384,384,10,host,out)
        if m.phase_frame>=256 then m.phase,m.phase_frame,m.angle=1,0,0;c.boss_state[15],c.boss_state[14],m.vx,c.orbit_center_x,c.orbit_center_y=0,32,0,3072,m.y end
    elseif m.phase==1 then
        F.pattern2(m,c,random,host,out);F.move2(m,c);m.damage=F.hittest(m,c,384,384,4,host,out)%256;m.hp=M.word(m.hp-m.damage)
        local finish=true
        if m.phase_frame<1000 then if m.hp>400 then finish=false else F.bonus(m,c,5,false,random,out);if c.bullet_clear_time<20 then c.bullet_clear_time=20 end end end
        if finish then
            m.phase,m.sprite,m.phase_frame=2,206,0;out('sparks_circle',{x=m.x,y=m.y,radius=64,count=32});out('sound',15)
            m.vx,m.vy=M.polar(M.angle(m.x,m.y,3072,1024),1)
        end
    elseif m.phase==2 then
        F.pattern2_final(m,c,random,host,out);move(m);m.damage=F.hittest(m,c,384,384,4,host,out)%256;m.hp=M.word(m.hp-m.damage)
        local finish=true
        if m.phase_frame<800 then if m.hp>0 then finish=false else c.bullet_zap=1;F.bonus(m,c,15,false,random,out);out('item',{x=m.x,y=m.y,type=4})end end
        if finish then m.phase,m.sprite,m.phase_frame=254,4,0;out('sparks_circle',{x=m.x,y=m.y,radius=128,count=48});out('sound',12)end
    else F.defeat(m,c);out('hud_hp',{current=m.hp,maximum=1400});return end
    out('hud_hp',{current=m.hp,maximum=1400});c.homing_x,c.homing_y=m.x,m.y
end
function F.reposition3(m,c)
    if m.phase_frame%4~=0 then return end
    if c.boss_state[15]==0 then
        m.sprite=(m.sprite+1)%256
        if m.sprite>=220 then m.sprite=219;m.y=M.word(m.y+192);m.x=math.max(1024,math.min(5120,c.player_x));c.boss_state[15]=(c.boss_state[15]+1)%256 end
    else
        m.sprite=(m.sprite-1)%256
        if m.sprite<212 then m.sprite,c.boss_state[15],m.phase_frame,c.boss_state[14]=208,0,0,0 end
    end
end
function F.charge3(m,out)
    out('gather_3stack',{frame=M.word(m.phase_frame-1),first=11,other=10})
    if m.phase_frame==1 then out('sound',8);m.sprite=210;return end
    if m.phase_frame==16 then m.sprite=211 end
end
function F.pattern3(m,c,attack,host,out)
    local frame,t=m.phase_frame,c.bullet_template
    if frame<32 then F.charge3(m,out);return end
    local fire=false;local tune=attack~=2
    if attack==1 then
        if frame==32 then t.spawn_type,t.pattern,t.speed,t.group,t.spread,t.spread_delta,t.stack,t.stack_delta,t.angle=2,44,24,8,3,16,4,8,64;fire=true
        elseif frame==48 then t.pattern,t.speed,t.spread,t.spread_delta,t.stack,t.stack_delta=48,48,4,5,4,8;fire=true
        elseif frame==64 then t.pattern,t.speed,t.spread,t.spread_delta,t.stack,t.stack_delta=44,32,7,10,4,8;fire=true end
    elseif attack==2 then
        if frame==32 then t.spawn_type,t.pattern,t.speed,t.group,t.stack,t.stack_delta,t.angle=18,44,24,7,8,8,0;fire=true
        elseif frame==48 or frame==64 then
            assert(c.rank>=0 and c.rank<=3,'TH05三面道中Boss只出现在四种本篇难度')
            local count,delta
            if frame==48 then t.group,t.pattern=9,48;count,delta=({1,2,3,4})[c.rank+1],({1,4,3,4})[c.rank+1]
            else t.pattern=44;count,delta=({1,3,4,5})[c.rank+1],({1,5,5,4})[c.rank+1]end
            t.spread,t.spread_delta,t.stack,t.stack_delta=count,delta,8,8;fire=true
        end
    elseif attack==3 then
        if frame==32 then t.spawn_type,t.pattern,t.speed,t.group,t.spread,t.spread_delta,t.angle=18,52,48,2,16,8,64;fire=true
        elseif frame==48 then t.speed,t.spread,t.spread_delta=48,21,4;fire=true
        elseif frame==64 then t.spread,t.spread_delta=16,8;fire=true end
    end
    if fire then if tune then host.tune(t)end;emit(c,0,out);out('sound',15);m.py=m.y;m.y=M.word(m.y-64);return end
    if frame>=96 then F.reposition3(m,c)end
end
function F.update3(m,c,random,host,out)
    local t=c.bullet_template;t.x,t.y=m.x,m.y;c.gather_template.x,c.gather_template.y=m.x,m.y;m.phase_frame=M.word(m.phase_frame+1)
    if m.phase==0 then
        move(m);F.hittest(m,c,384,384,10,host,out)
        if m.phase_frame>=192 then m.phase,m.phase_frame,m.angle=1,0,0;c.boss_state[15],c.boss_state[14],c.boss_state[13],m.vx=0,1,1,0 end
    elseif m.phase==1 then
        m.px,m.py=m.x,m.y;local explode=false;local attack=c.boss_state[14]
        if attack==0 then
            if m.phase_frame>=32 then c.boss_state[14]=c.boss_state[13]%3+1;c.boss_state[13]=(c.boss_state[13]+1)%256;m.phase_frame=0;if c.boss_state[13]>=13 then explode=true end end
        elseif attack>=1 and attack<=3 then F.pattern3(m,c,attack,host,out)end
        if not explode then
            if m.sprite<212 then m.damage=F.hittest(m,c,384,384,4,host,out)%256;m.hp=M.word(m.hp-m.damage)end
            if m.hp<=0 then c.bullet_zap=1;F.bonus(m,c,15,false,random,out);out('item',{x=m.x,y=m.y,type=5});explode=true end
        end
        if explode then m.phase,m.sprite,m.phase_frame=254,4,0;out('sparks_circle',{x=m.x,y=m.y,radius=128,count=48});out('sound',12)end
    else F.defeat(m,c);out('hud_hp',{current=m.hp,maximum=1400});return end
    out('hud_hp',{current=m.hp,maximum=1400});c.homing_x,c.homing_y=m.x,m.y
end
function F.transition4(m,c,random,out)
    if m.phase_frame<16 then return false end
    local frame=M.word(m.phase_frame-16)
    if frame<32 then
        if frame==0 then c.boss_state[15]=0;out('sound',13);c.transition_center_x=m.x end
        if frame>20 then frame=20+math.floor((frame-20)/2)end
        m.x=M.word(c.transition_center_x+(c.frame_mod2~=0 and 1 or -1)*frame*32)
    elseif frame==32 then c.transition_center_x=random:next16()%4096+1024;m.y=random:next16()%512+1024
    else
        frame=M.word(64-frame);if frame>20 then frame=20+math.floor((frame-20)/2)end
        m.x=M.word(c.transition_center_x+(c.frame_mod2~=0 and 1 or -1)*frame*32)
        if frame==0 then c.boss_state[15]=1;return true end
    end;return false
end
function F.pattern4(m,c,attack,random,host,out)
    local frame,t=m.phase_frame,c.bullet_template
    if frame==16 then
        out('sound',8)
        if attack==1 then t.spawn_type,t.group,t.spread=2,13,7;host.tune(t);m.sprite=212
        elseif attack==2 then t.group,t.spread=4,16;host.tune(t);m.sprite,t.pattern=212,84
        elseif attack==3 then t.spawn_type,t.group,t.angle,t.spread,t.spread_delta,t.stack,t.stack_delta,t.speed,t.pattern=18,9,32,3,8,4,4,16,44;host.tune(t);m.sprite=212 end
    end
    if frame>=48 and frame<=80 then
        if attack==1 and frame%8==0 then
            t.speed=8
            for i=0,3 do t.pattern=i%2~=0 and 116 or 0;t.x=M.word(random:next16()%768+m.x-384);t.y=M.word(random:next16()%768+m.y-512);emit(c,1,out);t.speed=(t.speed+16)%256 end
            out('sound',15)
        elseif attack==2 and frame%4==0 then
            t.speed,t.spawn_type=frame%8==0 and 56 or 40,frame%8==0 and 2 or 0;emit(c,0,out);t.angle=(t.angle+4)%256;out('sound',3)
        elseif attack==3 and frame%4==0 then emit(c,0,out);t.speed=(t.speed+12)%256;t.angle=(t.angle-8)%256;out('sound',15)end
    end
    if frame>=96 then m.sprite,m.phase_frame,c.boss_state[14]=208,0,0 end
end
function F.update4(m,c,random,host,out)
    local t=c.bullet_template;t.x,t.y=m.x,m.y;c.gather_template.x,c.gather_template.y=m.x,m.y;m.phase_frame=M.word(m.phase_frame+1)
    if m.phase==0 then
        if m.phase_frame==1 then c.boss_state[15]=1 end
        move(m);F.hittest(m,c,384,384,10,host,out)
        if m.phase_frame>=192 then m.phase,m.phase_frame,m.angle=1,0,0;c.boss_state[14],c.boss_state[13],m.vx=1,0,0 end
    elseif m.phase==1 then
        m.px,m.py=m.x,m.y;local explode=false;local attack=c.boss_state[14]
        if attack==0 then
            if F.transition4(m,c,random,out)then m.phase_frame=0;c.boss_state[13]=(c.boss_state[13]+1)%256;c.boss_state[14]=c.boss_state[13]%3+1;if c.boss_state[13]>=16 then explode=true end end
        elseif attack>=1 and attack<=3 then F.pattern4(m,c,attack,random,host,out)end
        if not explode then
            if c.boss_state[15]~=0 then m.damage=F.hittest(m,c,384,384,4,host,out)%256;m.hp=M.word(m.hp-m.damage)end
            if m.hp<=0 then c.bullet_zap=1;F.bonus(m,c,15,false,random,out);out('item',{x=m.x,y=m.y,type=4});explode=true end
        end
        if explode then m.phase,m.sprite,m.phase_frame=254,4,0;out('sparks_circle',{x=m.x,y=m.y,radius=128,count=48});out('sound',12)end
    else F.defeat(m,c);out('hud_hp',{current=m.hp,maximum=1100});return end
    out('hud_hp',{current=m.hp,maximum=1100});c.homing_x,c.homing_y=m.x,m.y
end
local pattern5_ids={0x157d,0x15c1,0x162a}
function F.flystep5(m,c)
    if m.phase_frame==1 then m.vx=(c.boss_state[15]==0 or c.boss_state[15]==3)and -32 or 32;c.boss_state[15]=(c.boss_state[15]+1)%4 end
    move(m);return m.phase_frame>=32
end
function F.pattern5(m,c,random,out)
    local frame,t=m.phase_frame,c.bullet_template
    if c.pattern5==pattern5_ids[1]then
        if frame%4==0 then t.spawn_type,t.pattern,t.speed,t.group,t.spread,t.spread_delta=18,116,88,2,13,7;emit(c,0,out);out('sound',3)end;return frame>=96
    elseif c.pattern5==pattern5_ids[2]then
        if frame%4==0 then t.spawn_type,t.pattern,t.speed,t.group,t.spread=16,68,32,4,16;t.x=M.word(t.x+random:next16()%1024-512);t.y=M.word(t.y+random:next16()%1024-512);t.angle=random:next16()%256;emit(c,0,out);out('sound',3)end;return frame>=96
    elseif c.pattern5==pattern5_ids[3]then
        if frame==32 then
            t.spawn_type,t.pattern,t.group,t.angle,t.spread,t.spread_delta,t.stack,t.stack_delta,t.speed=18,0,9,0,5,10,5,6,32;emit(c,0,out)
            t.group,t.stack_delta,t.spread=11,4,32;emit(c,0,out);out('sound',15)
        end;return frame>=64
    else error('TH05五面道中Boss攻击回调未知')end
end
function F.pattern5_update(m,c,random,out)
    if m.phase_frame<32 then
        out('gather_3stack',{frame=M.word(m.phase_frame-16),first=3,other=2})
        if m.phase_frame==16 then out('sound',8)end
        if m.phase_frame==20 or m.phase_frame==24 or m.phase_frame==28 then m.sprite=(m.sprite+1)%256 end
        c.bullet_template.angle=M.angle(m.x,m.y,c.player_x,c.player_y);return
    end
    if m.sprite<219 and m.phase_frame%4==0 then m.sprite=(m.sprite+1)%256 end
    if F.pattern5(m,c,random,out)then m.phase_frame,c.boss_state[14],m.sprite=0,0,212 end
end
function F.update5(m,c,random,host,out)
    local t=c.bullet_template;t.x,t.y=m.x,m.y;c.gather_template.x,c.gather_template.y=m.x,m.y;m.phase_frame=M.word(m.phase_frame+1)
    if m.phase==0 then
        move(m);F.hittest(m,c,384,384,10,host,out)
        if m.phase_frame>=192 then m.phase,m.phase_frame,m.angle=1,0,0;c.boss_state[15],c.boss_state[14],c.boss_state[13],m.vy,c.pattern5=0,1,0,0,pattern5_ids[1]end
    elseif m.phase==1 then
        m.px,m.py=m.x,m.y;local explode=false
        if c.boss_state[14]==0 then
            if F.flystep5(m,c)then m.phase_frame=0;c.boss_state[13]=(c.boss_state[13]+1)%256;c.pattern5=pattern5_ids[c.boss_state[13]%3+1];c.boss_state[14]=(c.boss_state[14]+1)%256;if c.boss_state[13]>=16 then explode=true end end
        elseif c.boss_state[14]==1 then F.pattern5_update(m,c,random,out)end
        if not explode then
            m.damage=F.hittest(m,c,384,384,4,host,out)%256;m.hp=M.word(m.hp-m.damage)
            if m.hp<=0 then c.bullet_zap=1;F.bonus(m,c,30,false,random,out);out('item',{x=m.x,y=m.y,type=5});explode=true end
        end
        if explode then m.phase,m.sprite,m.phase_frame=254,4,0;out('sparks_circle',{x=m.x,y=m.y,radius=128,count=48});out('sound',12)end
    else F.defeat(m,c);out('hud_hp',{current=m.hp,maximum=1550});return end
    out('hud_hp',{current=m.hp,maximum=1550});c.homing_x,c.homing_y=m.x,m.y
end
local patternx_ids={wait=0x1234,spread=0x1246,random=0x12a7,decelerate=0x12de}
local dash_angles={16,112,128,128,144,240,0,0}
function F.pattern7(m,c,random,out)
    local frame,t=m.phase_frame,c.bullet_template
    if c.patternx==patternx_ids.wait then return frame>=112
    elseif c.patternx==patternx_ids.spread then
        if frame==94 then c.boss_state[13]=random:next16()%2~=0 and 1 or 255 end
        if frame<=114 then t.spawn_type,c.special_parameter,t.special_motion,t.spread,t.spread_delta,t.group,t.speed,t.pattern=16,2,3,18,16,4,8,47;t.angle=(t.angle+c.boss_state[13])%256;emit(c,2,out)end
    elseif c.patternx==patternx_ids.random then
        if c.page_back~=0 then t.spawn_type,t.group,t.speed,t.spread,t.spread_delta,t.pattern=18,13,16,12,10,0;emit(c,0,out)end
    elseif c.patternx==patternx_ids.decelerate then
        if frame%16==0 then
            t.spawn_type,c.special_parameter,t.special_motion,t.group,t.spread,t.spread_delta,t.stack,t.stack_delta,t.speed,t.pattern=19,1,2,8,5,8,4,16,24,47
            t.angle,c.special_angle=128,200;emit(c,2,out);t.angle,c.special_angle=0,56;emit(c,2,out);out('sound',3)
        end
    else error('TH05 Extra道中Boss攻击回调未知')end
    return frame>=128
end
function F.dash7(m,c,frame,random,out)
    frame=M.word(frame);if frame< -8 then return false end
    if frame<0 then m.sprite=221
    elseif frame<30 then
        if frame==0 then out('sound',8)end;frame=frame*2;m.vx,m.vy=M.polar(m.angle,64-frame);move(m);m.sprite=(frame<16 or frame>48)and 222 or 223
    elseif frame<40 then
        if frame==30 then out('sound',15)end;m.px,m.py=m.x,m.y;m.sprite=221;F.pattern7(m,c,random,out)
    else m.sprite=220;return F.pattern7(m,c,random,out)end
    return false
end
function F.update7(m,c,random,host,out)
    local t=c.bullet_template;t.x,t.y=m.x,m.y;c.gather_template.x,c.gather_template.y=m.x,m.y;m.phase_frame=M.word(m.phase_frame+1)
    if m.phase==0 then
        F.hittest(m,c,384,384,10,host,out);m.angle=64
        if F.dash7(m,c,m.phase_frame,random,out)then m.phase,m.phase_frame,m.angle=1,0,0;c.boss_state[15],c.boss_state[14],c.boss_state[12],c.patternx=0,0,0,patternx_ids.spread end
    elseif m.phase==1 then
        if F.dash7(m,c,M.word(m.phase_frame-64),random,out)then
            if c.boss_state[12]==0 and m.hp<1000 then F.bonus(m,c,10,false,random,out);if c.bullet_clear_time<20 then c.bullet_clear_time=20 end;out('sound',15);c.boss_state[12]=(c.boss_state[12]+1)%256 end
            c.boss_state[15],m.phase_frame,m.angle=1,0,dash_angles[c.boss_state[14]%8+1];c.boss_state[14]=(c.boss_state[14]+1)%256
            c.patternx=c.boss_state[12]==0 and(c.boss_state[14]%2==0 and patternx_ids.spread or patternx_ids.random)or patternx_ids.decelerate
        end
        m.damage=F.hittest(m,c,384,384,4,host,out)%256;m.hp=M.word(m.hp-m.damage)
        local explode=true
        if c.boss_state[14]<20 then if m.hp>0 then explode=false else c.bullet_zap=1;F.bonus(m,c,30,false,random,out);out('item',{x=m.x,y=m.y,type=5})end end
        if explode then m.phase,m.sprite,m.phase_frame=254,4,0;out('sparks_circle',{x=m.x,y=m.y,radius=128,count=48});out('sound',12)end
    else F.defeat(m,c);out('hud_hp',{current=m.hp,maximum=3000});return end
    out('hud_hp',{current=m.hp,maximum=3000});c.homing_x,c.homing_y=m.x,m.y
end
local function scroll(y,c)
    y=math.floor(M.word(y)/16);if c.scroll_active~=0 then y=M.word(y+c.scroll_line)end;if y>=400 then y=y-400 elseif y<0 then y=y+400 end;return y
end
function F.defeat_render(m,c,out)
    local radius=M.word(m.phase_frame*16);if radius>=768 then radius=768;m.defeat_angle=(m.defeat_angle+1)%256 end
    for _=1,16 do local dx,dy=M.polar(m.defeat_angle,radius);local x,y=M.word(m.x+dx),M.word(m.y+dy)
        if y> -256 and y<6144 and x> -256 and x<6400 then out('midboss_sprite',{left=math.floor(x/16)+16,top=scroll(y,c),pattern=m.sprite,white=false})end
        m.defeat_angle=(m.defeat_angle+16)%256
    end
end
function F.render1(m,c,out)
    if m.phase<254 then
        out('midboss_sprite',{left=math.floor(m.x/16)+16,top=scroll(m.y,c),pattern=m.sprite+math.floor(c.frame_mod16/4),white=false})
        if m.phase==2 or m.phase==3 then
            local white=m.phase==3 and m.damage~=0;out('midboss_sprite',{left=math.floor(m.x/16),top=scroll(m.y-256,c),pattern=(m.phase==2 and 208 or 212)+math.floor(c.frame_mod8/2),white=white})
            if white then m.damage=0 end
        end
    elseif m.phase==254 then F.defeat_render(m,c,out)end
end
function F.render2(m,c,out)
    if m.phase<254 then
        if m.y<0 then return end
        local white=m.damage~=0;out('midboss_sprite',{left=math.floor(m.x/16),top=scroll(m.y-256,c),pattern=m.sprite==202 and 202+math.floor(c.frame_mod16/4)or 206+math.floor(c.frame_mod8/2),white=white})
        if white then m.damage=0 end
    elseif m.phase==254 then F.defeat_render(m,c,out)end
end
function F.render3(m,c,out)
    if m.phase<254 then
        if m.y<0 then return end
        local white=m.damage~=0;out('midboss_sprite',{left=math.floor(m.x/16),top=scroll(m.y-256,c),pattern=m.sprite==208 and 208+math.floor(c.frame_mod16/8)or m.sprite,white=white})
        if white then m.damage=0 end
    elseif m.phase==254 then F.defeat_render(m,c,out)end
end
function F.render4(m,c,out)
    if m.phase<254 then
        if m.y<0 then return end
        local white=m.damage~=0 or c.boss_state[15]==0;out('midboss_sprite',{left=math.floor(m.x/16),top=scroll(m.y-256,c),pattern=m.sprite+math.floor(c.frame_mod16/4),white=white})
        if white then m.damage=0 end
    elseif m.phase==254 then F.defeat_render(m,c,out)end
end
function F.render5(m,c,out)
    if m.phase<254 then
        if m.y<0 then return end
        local white=m.damage~=0;out('midboss_sprite',{left=math.floor(m.x/16),top=scroll(m.y-256,c),pattern=m.sprite,white=white});if white then m.damage=0 end
    elseif m.phase==254 then F.defeat_render(m,c,out)end
end
F.render7=F.render5
function F.invalidate(m,out)
    local exploding=m.phase>=254;local size=exploding and 128 or 64
    out({x=exploding and m.x or m.px,y=exploding and m.y or m.py,width=size,height=size});return size,size
end
return F
