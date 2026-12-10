-- TH05四面双Boss：独立随机移动、五组攻击表、共享血量门与存活者交接。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local B=dofile('mod/GAME/original/pc98/th05_boss.lua');local Mid=dofile('mod/GAME/original/pc98/th05_midboss.lua');local C=dofile('mod/GAME/original/pc98/th05_cheetos.lua');local L=dofile('mod/GAME/original/pc98/th05_lasers.lua');local bit=require('bit');local Q={}
local mai_first={1,3,2,4};local mai_final={7,3,5,5};local yuki_first={1,3,2,4};local yuki_laser={2,6,5,1};local yuki_final={8,7,7,3}
local function signed(n)return(n+128)%256-128 end
local function emit(c,slot,out)local t={};for k,v in pairs(c.bullet_template)do t[k]=v end;out('bullet',{slot=slot,template=t,special_parameter=c.special_parameter,special_angle=c.special_angle})end
local function muzzle(t,m)t.x,t.y=m.x,M.word(m.y-128)end
local function serpent(c,m,other,color,mai,out)
    local t=c.custom[0];t.x,t.y,t.sprite,t.speed=m.x,m.y,color,32;local offset=(mai and m.x<other.x or not mai and other.x>=m.x)and 64 or -64;t.angle=(M.angle(t.x,t.y,c.player_x,c.player_y)+offset)%256;C.add(c.cheetos);out('sound',15)
end
function Q.fly_one(m,c,frame,latch,random)
    if frame==0 then
        if m.x<2304 then m.angle=(random:next16()%96-48)%256 elseif m.x>3840 then m.angle=(bit.band(random:next16(),96)+48)%256 else m.angle=random:next16()%256 end
        if c[latch]==1 and m.angle<128 or c[latch]==2 and m.angle>=128 then m.angle=(-m.angle)%256 end;c[latch]=0
    end
    if frame>=0 then
        m.vx,m.vy=M.polar(m.angle,M.word(100-frame*2));m.x,m.y=M.word(m.x+m.vx),M.word(m.y+m.vy);m.sprite=m.vx<0 and 182 or 181
        if m.y<384 then m.y,c[latch]=384,2 elseif m.y>2048 then m.y,c[latch]=2048,1 end;m.x=math.max(512,math.min(5632,m.x));if frame>=48 then m.sprite=180;return true end
    end;return false
end
function Q.fly(m,c,frame,random)frame=M.word(frame);Q.fly_one(m,c,frame,'mai_next_y_direction',random);return Q.fly_one(c.boss2,c,frame,'yuki_next_y_direction',random)end
function Q.tracking(m,c,out)
    local frame,l=m.phase_frame,c.lasers.template
    if frame==48 then l.x,l.y=m.x,m.y;l.angle=M.angle(l.x,l.y,c.player_x,c.player_y);l.color,l.width=8,8;L.fixed(c.lasers,0,true,out)end
    if frame==80 then L.grow(c.lasers,0,out)end
    if frame%4==0 and(frame>=80 and frame<144 or frame%8==0)then local e=c.lasers.entities[0];local delta=signed(M.angle(l.x,l.y,c.player_x,c.player_y)-e.angle);if delta~=0 then e.angle=(e.angle+(delta>0 and 1 or -1))%256 end end
    if frame==160 then L.stop(c.lasers,0);return true end;return false
end
function Q.mai_pattern(m,c,random,host,out)
    local frame,t,state=m.phase_frame,c.bullet_template,c.boss_state;local pattern=c.mai_pattern
    if pattern==6 then return Q.tracking(m,c,out)elseif pattern==7 then if frame==48 or frame==96 then serpent(c,m,c.boss2,9,true,out)end;return frame==128 end
    if pattern==1 then
        if frame%6==0 then t.spawn_type,t.group,t.angle,t.pattern=18,7,(bit.band(random:next16(),63)-32)%256,47;muzzle(t,m);t.stack,t.stack_delta,t.speed=2,6,bit.band(random:next16(),31)+16;host.tune(t);emit(c,0,out);out('sound',3)end;return frame==128
    elseif pattern==2 then
        if frame==48 then t.spawn_type,t.group,t.special_motion,t.angle,t.pattern=18,3,1,0,116;muzzle(t,m);t.spread,t.spread_delta,t.speed=16,8,60;host.tune(t);emit(c,3,out);out('sound',3)end;return frame==96
    elseif pattern==3 then
        if frame==48 then state[15]=240 end
        if frame%4==0 then t.spawn_type,t.group,t.angle,t.pattern=18,2,state[15],0;state[15]=(state[15]+5)%256;muzzle(t,m);t.spread,t.spread_delta,t.speed=5,10,50;host.tune(t);emit(c,1,out);out('sound',3)end;return frame==160
    elseif pattern==4 then
        if frame%8==0 then t.spawn_type,t.group,t.angle,t.pattern=18,2,64,46;muzzle(t,m);t.spread,t.spread_delta,t.speed=8,12,64;host.tune(t);emit(c,0,out);out('sound',3)end;return frame==128
    elseif pattern==5 then
        if frame==48 then state[15],state[12]=32,252 end
        if frame%4==0 then
            t.spawn_type,t.group,t.angle,t.pattern=16,4,state[15],46;state[15]=(state[15]+state[12])%256;muzzle(t,m);t.spread,t.speed=4,38;host.tune(t);emit(c,0,out)
            if frame%16==0 then state[15]=(state[15]-(bit.band(random:next16(),7)+16))%256;state[12]=(-state[12])%256 end;out('sound',3)
        end;return frame==256
    else error('TH05舞的双人战回调未知')end
end
function Q.yuki_pattern(m,c,random,host,out)
    local y,t,state,frame=c.boss2,c.bullet_template,c.boss_state,m.phase_frame;local pattern=c.yuki_pattern
    if pattern==8 then if frame==48 or frame==96 then serpent(c,y,m,11,false,out)end;return false end
    local interval=16
    if pattern==4 or pattern==5 then interval=8 elseif pattern==6 then interval=2 elseif pattern==7 then interval=4 end
    if pattern==7 and frame==48 then state[14],state[13]=0,4 end
    if frame%interval~=0 then return false end
    t.spawn_type=pattern==4 and 18 or 16;muzzle(t,y)
    if pattern==1 then t.group,t.angle,t.pattern=3,(bit.band(random:next16(),63)-32)%256,50;t.spread,t.spread_delta,t.special_motion,t.speed=7,5,10,bit.band(random:next16(),31)+16;host.tune(t);emit(c,2,out)
    elseif pattern==2 then t.group,t.angle,t.pattern,t.spread,t.speed=4,random:next16()%256,50,32,40;host.tune(t);emit(c,0,out)
    elseif pattern==3 or pattern==5 then t.group,t.angle,t.pattern,t.stack,t.stack_delta,t.speed=7,0,pattern==3 and 50 or 48,8,pattern==3 and 4 or 6,32;host.tune(t);emit(c,0,out)
    elseif pattern==4 then t.group,t.angle,t.pattern,t.spread,t.spread_delta,t.speed=2,64,50,8,12,64;host.tune(t);emit(c,0,out);out('sound',3)
    elseif pattern==6 then t.group,t.angle,t.pattern=2,random:next16()%256,0;t.spread,t.spread_delta,t.speed=2,2,bit.band(random:next16(),31)+24;host.tune(t);emit(c,0,out)
    elseif pattern==7 then t.group,t.angle,t.pattern,t.spread,t.speed=4,state[14],50,4,38;state[14]=(state[14]+state[13])%256;host.tune(t);emit(c,0,out);if frame%16==0 then state[14]=(bit.band(random:next16(),7)+state[14]+16)%256;state[13]=(-state[13])%256 end
    else error('TH05雪的双人战回调未知')end;return false
end
function Q.patterns(m,c,random,host,out)
    if m.phase_frame<48 then
        c.gather_template.x,c.gather_template.y=m.x,m.y;out('gather_3stack',{frame=M.word(m.phase_frame-24),first=9,other=8});m.sprite=183;if m.phase_frame==32 then out('sound',8)end
    elseif Q.mai_pattern(m,c,random,host,out)then m.phase_frame,m.mode,m.sprite,c.boss2.sprite=0,0,180,180 else m.sprite=184 end
    if m.phase_frame<48 then c.gather_template.x,c.gather_template.y=c.boss2.x,c.boss2.y;out('gather_3stack',{frame=M.word(m.phase_frame-24),first=9,other=8});c.boss2.sprite=183
    elseif not Q.yuki_pattern(m,c,random,host,out)then c.boss2.sprite=184 end
end
function Q.yuki_hittest(c,sound,host,out)
    local y=c.boss2;c.against_boss=1;c.shot_box_x,c.shot_box_y,c.shot_box_rx,c.shot_box_ry=y.x,y.y,384,384;local damage=M.word(assert(host.shots_hittest(c)));if damage~=0 then out('sound',sound)end;c.against_boss=0;return damage
end
function Q.hittest(m,c,host,out)
    if B.hittest(m,c,host,out)then return 1 end
    local y=c.boss2;y.damage=Q.yuki_hittest(c,4,host,out)%256;y.hp=M.word(y.hp-y.damage);return y.hp<=y.end_hp and 2 or 0
end
function Q.update(m,p,c,digits,random,host,out)
    local y,g=c.boss2,c.gather_template
    if m.y>y.y then c.homing_x,c.homing_y=m.x,m.y else c.homing_x,c.homing_y=y.x,y.y end;m.phase_frame=M.word(m.phase_frame+1)
    if m.phase==0 or m.phase==1 then
        if m.phase==0 and m.phase_frame==1 then m.hp,m.end_hp,y.hp,y.end_hp,g.radius,g.angle_delta,g.ring_points=4500,0,4500,0,1024,2,8;for pattern=212,227 do out('convert_tiny',pattern)end end
        B.hittest_invincible(m,c,host,out);Q.yuki_hittest(c,10,host,out)
        if m.phase==0 and m.phase_frame>=128 then m.phase,m.phase_frame=1,0;out('sound',13);c.bg_bombing_func=c.mai_yuki_bg_func
        elseif m.phase==1 and m.phase_frame>=64 then m.phase,m.phase_frame,m.mode,m.phase_state,c.mai_pattern,c.yuki_pattern,c.boss_custombullets_render=2,0,1,0,1,1,c.cheetos_render_func end
    elseif m.phase==2 then
        local result=0
        if m.mode==0 then
            local gate=m.phase_state==9 or m.phase_state==14;local frame=m.phase_frame-(gate and 64 or 16)
            if gate and m.phase_frame==16 then c.bullet_clear_time=math.max(20,c.bullet_clear_time);out('sound',15);out('explosion_small',1);out('explosion2_small',2)end
            if Q.fly(m,c,frame,random)then
                m.phase_frame,m.mode=0,1;m.phase_state=(m.phase_state+1)%256;local index=m.phase_state%4+1
                if m.phase_state<10 then c.mai_pattern,c.yuki_pattern=mai_first[index],yuki_first[index]
                elseif m.phase_state<15 then c.mai_pattern,c.yuki_pattern=6,yuki_laser[index]
                elseif m.phase_state<36 then c.mai_pattern,c.yuki_pattern=mai_final[index],yuki_final[index]
                else m.phase_state=0;result=1 end
            end
        elseif m.mode==1 then Q.patterns(m,c,random,host,out)end
        if result==0 then
            local total=M.word(m.hp+y.hp)
            if total<5500 and m.phase_state<9 then m.mode,m.phase_frame,m.phase_state=0,0,9 elseif total<2250 and m.phase_state<14 then m.mode,m.phase_frame,m.phase_state=0,0,14 end
            result=Q.hittest(m,c,host,out);if result~=0 then m.phase_state=1 end
        end
        if result~=0 then y.phase_state=result-1;m.phase,m.phase_frame=253,0;if c.lasers.entities[0].flag~=0 then L.stop(c.lasers,0)end end
    elseif m.phase==253 then
        if m.phase_frame==16 then out(y.phase_state==0 and'explosion_small'or'explosion2_small',4)
        elseif m.phase_frame==32 then
            if y.phase_state==0 then out('explosion_big',0);m.sprite,y.sprite=4,180 else out('explosion2_big',0);y.sprite,m.sprite=4,180 end
            m.phase,c.bullet_zap,m.phase_frame,p.invincibility=254,m.phase_state,0,255;out('sound',12)
        end
    elseif m.phase==254 then
        if m.phase_frame<12 then c.shake_x=c.frame_mod2==0 and -4 or 4;c.shake_y=c.frame_mod4<=1 and -4 or 4 end;c.bg_bombing_func,c.slowdown=c.tiles_render_all,2
        if m.phase_frame%8==0 then local defeated=y.phase_state==0 and m or y;defeated.sprite=(defeated.sprite+1)%256;if m.phase_frame>=64 then m.phase,m.phase_frame=255,0 end end
    elseif m.phase==255 then
        c.palette_tone,c.palette_changed=60,1
        if m.phase_frame==1 then
            local survivor=y.phase_state==0 and'yuki'or'mai';out('dialog_load',survivor=='yuki'and'_DM09.TX2'or'_DM08.TX2');c.boss_bgm_title=c.mai_yuki_titles[survivor]
            if survivor=='yuki'then m.x,m.y=y.x,y.y end;c.boss_update=survivor;out('dialog_animate',0);c.overlay1=c.overlay_boss_bgm_func;m.phase,m.phase_frame,c.boss_fg_render,m.hp=0,0,c.mai_yuki_survivor_render_func,7900
        end
    end
    c.cheetos.player_hit=c.player_hit;C.update(c.cheetos,c);c.player_hit=c.cheetos.player_hit;out('hud_hp',{current=M.word(m.hp+y.hp),maximum=9000})
end
function Q.sprite(c,x,y,pattern,damage,out)
    if pattern==184 or pattern==200 then pattern=pattern+math.floor(c.frame_mod8/2)end
    out('boss_sprite',{left=math.floor(x/16),top=math.floor(y/16)-16,pattern=pattern,white=damage~=0})
end
function Q.render(m,c,out)
    local y=c.boss2
    if m.phase==254 then
        local e=y.phase_state==0 and m or y;out('boss_sprite',{left=math.floor(e.x/16),top=math.floor(e.y/16)-16,pattern=e.sprite,large=true})
        if y.phase_state==0 then Q.sprite(c,y.x,y.y,y.sprite+16,y.damage,out)else Q.sprite(c,m.x,m.y,m.sprite,m.damage,out)end
    else
        if m.phase<=253 or y.phase_state~=0 then Q.sprite(c,m.x,m.y,m.sprite,m.damage,out)end
        if m.phase<=253 or y.phase_state==0 then Q.sprite(c,y.x,y.y,y.sprite+16,y.damage,out)end
    end
    out('explosions_small_update',0);out('explosions_big_update',0);m.damage,y.damage=0,0
end
return Q
