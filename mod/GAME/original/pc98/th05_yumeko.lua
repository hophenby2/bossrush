local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH05五面梦子：11阶段、原63把剑及其旋转/碰撞/消散，共用26字节custom记录。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local B=dofile('mod/GAME/original/pc98/th05_boss.lua');local Mid=dofile('mod/GAME/original/pc98/th05_midboss.lua');local Bul=dofile('mod/GAME/original/pc98/th05_bullets.lua');local L=dofile('mod/GAME/original/pc98/th05_lasers.lua');local bit=require('bit');local Y={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function emit(c,slot,out)local t={};for k,v in pairs(c.bullet_template)do t[k]=v end;out('bullet',{slot=slot,template=t,special_parameter=c.special_parameter,special_angle=c.special_angle})end
local function origin(t,m,r,a)local dx,dy=M.polar(a%256,r);t.x,t.y=M.word(m.x+dx),M.word(m.y+dy)end
local function aimed(c,t,plus)return(M.angle(t.x,t.y,c.player_x,c.player_y)+(plus or 0))%256 end
local function reposition(m)m.phase_frame,m.mode=0,0 end
local function charge(m,c,out,lead)
    out('gather_3stack',{frame=M.word(m.phase_frame-(lead or 16)),first=7,other=6})
end
function Y.swords_add(c,out)
    local t=c.custom[0];local speed=Bul.speed_tune(t.speed,c.playperf);c.circles_color=9
    for i=1,63 do local e=c.custom[i];if e.flag==0 then Affix.spawn(e)
        e.flag,e.x,e.y=1,t.x,t.y;out('circle_shrinking',{x=t.x,y=t.y});e.vx,e.vy=M.polar(t.angle,speed);e.angle=t.angle;e.sprite=Bul.patnum(193,t.angle);e.speed,e.val1=speed,t.val1;return
    end end
end
function Y.swords_update(c,out)
    for i=1,63 do local e=c.custom[i]
        if e.flag~=0 then
            if c.bullet_clear_time~=0 and e.flag==1 then e.flag,e.val1=2,0 end
            local moving=true
            if e.val1>0 then
                e.val1=e.val1-1
                if e.val1==0 then e.sprite=Bul.patnum(193,e.angle);out('sound',3)
                else e.sprite=M.word(e.sprite+(i%2==1 and 2 or -2));if e.sprite>=225 then e.sprite=M.word(e.sprite-32)elseif e.sprite<193 then e.sprite=M.word(e.sprite+32)end;moving=false end
            end
            if moving then
                local ox,oy=Affix.position(5,e);e.px,e.py=e.x,e.y;e.x,e.y=M.word(e.x+e.vx),M.word(e.y+e.vy);Affix.move(5,e,ox,oy,8)
                if e.x<=-256 or e.x>=6400 or e.y<=-256 or e.y>=6144 then e.flag=0
                elseif e.flag~=2 then
                    if(e.x-c.player_x+112)%65536<=224 and(e.y-c.player_y+112)%65536<=224 then c.player_hit,e.flag=1,2 end
                elseif e.sprite<225 then e.sprite,e.vx,e.vy,e.val3=225,trunc(e.vx/2),trunc(e.vy/2),0
                else e.val3=M.word(e.val3+1);if e.val3%4==0 then e.sprite=M.word(e.sprite+1);if e.sprite>=229 then e.flag=0 end end end
            end
        end
    end
end
function Y.swords_render(c,out)
    for i=1,63 do local e=c.custom[i];if e.flag~=0 then local top=M.word(math.floor(e.y/16)+(c.scroll_active~=0 and c.scroll_line or 0));if top<0 then top=M.word(top+400)elseif top>=400 then top=M.word(top-400)end;out('sword_sprite',{left=math.floor(e.x/16)+16,top=top,pattern=e.sprite,affix_bullet=true,affix_cancel=e.flag==2,affix_x=32+math.floor(e.x/16),affix_y=(top+16)%400})end end
end
function Y.fly_bounce(m,c,length,end_frame,random)
    if m.phase_frame==1 then m.vx,m.vy=M.polar(random:next16()%256,length);m.sprite=188 end
    m.x,m.y=M.word(m.x+m.vx),M.word(m.y+m.vy)
    if m.x<=768 or m.x>=5376 then m.vx=M.word(-m.vx)end;if m.y<=768 or m.y>=2048 then m.vy=M.word(-m.vy)end
    if m.phase_frame>=end_frame then m.sprite=180;return true end;return false
end
function Y.pattern(m,c,random,host,out)
    local frame,t,s,state=m.phase_frame,c.bullet_template,c.custom[0],c.boss_state;local pattern=c.yumeko_pattern
    if pattern==1 then
        if frame==16 then m.sprite,s.val1,s.speed,s.angle,state[15]=184,48,80,112,bit.band(random:next16(),1);return end
        if frame>32 and frame%2==0 then
            if state[15]~=0 then s.angle=(128-s.angle)%256 end;origin(s,m,768,s.angle);Y.swords_add(c,out);if state[15]~=0 then s.angle=(128-s.angle)%256 end;s.angle=(s.angle-6)%256;if s.angle<=12 then reposition(m)end
        end
    elseif pattern==2 then
        if frame<32 then charge(m,c,out);if frame==16 then m.sprite=184;t.spawn_type,t.pattern,t.group,t.speed,t.spread=19,48,4,60,16;host.tune(t);out('sound',8)end;return end
        if frame%4==0 then t.angle=random:next16()%256;origin(t,m,random:next16()%512,t.angle);emit(c,0,out);out('sound',3)end;if frame==80 then reposition(m)end
    elseif pattern==3 or pattern==6 then
        if frame<32 then
            charge(m,c,out)
            if frame==16 then
                m.sprite=184;t.spawn_type,t.pattern,t.group,t.speed=18,pattern==3 and 84 or 116,0,96;host.tune(t);out('sound',8);s.val1,s.speed,state[13],state[12]=32,76,0,32
                if pattern==6 then local l=c.lasers.template;l.age,l.speed,l.width,l.color,l.active_age=24,100,6,8,28 end
            end;return
        end
        local cycle=frame%64
        if cycle<state[12] and cycle%2==0 then
            t.x,t.y=M.word(t.x-512),M.word(t.y-256)
            if cycle==0 then state[15]=aimed(c,t);state[14]=M.angle(M.word(t.x+1024),t.y,c.player_x,c.player_y)end
            t.angle=state[15];emit(c,0,out);t.x=M.word(t.x+1024);t.angle=state[14];emit(c,0,out);out('sound',3)
        end
        local interval=state[pattern==3 and 0 or 1];assert(interval~=0,'TH05梦子发射间隔未由stage5_setup初始化')
        if frame%interval==0 then
            if pattern==6 then local l=c.lasers.template;l.y,l.x=512,random:next16()%4096+1024;l.angle=aimed(c,l);L.shootout(c.lasers,c,out)end
            for _=1,pattern==3 and 1 or 2 do local offset=bit.band(random:next16(),31)-15;s.y=random:next16()%1536;s.x=random:next16()%5632+256;s.angle=aimed(c,s,offset);Y.swords_add(c,out)end
        end
        if M.word(m.hp-m.end_hp)<(pattern==3 and 600 or 500)and state[13]==0 then
            state[13]=1;state[pattern==3 and 0 or 1]=(pattern==3 and{16,8,4,4}or{34,28,20,20})[c.rank+1];state[12]=(pattern==3 and{40,48,52,52}or{40,48,52,48})[c.rank+1];out('explosion_small',0);if c.bullet_clear_time<20 then c.bullet_clear_time=20 end
        end
    elseif pattern==4 or pattern==5 then
        if frame<16 then
            charge(m,c,out,1)
            if frame==4 then
                m.sprite=184;t.spawn_type,t.group,t.speed=16,pattern==4 and 2 or 3,56
                if pattern==4 then t.special_motion,t.spread,t.spread_delta=10,5,2;state[15],state[14]=96,64
                else t.spread_delta,t.angle,t.pattern=20,0,68;host.tune(t);state[15]=128 end;out('sound',8)
            end;return
        end
        if frame%8==0 then
            if pattern==4 then
                t.pattern=44;origin(t,m,768,state[15]);t.angle=(state[15]+state[14])%256;emit(c,2,out);origin(t,m,768,state[15]+128);t.angle=(t.angle+128)%256;emit(c,2,out)
                t.pattern=0;state[15]=(-state[15])%256;origin(t,m,512,state[15]);t.angle=(state[15]-state[14])%256;emit(c,2,out);origin(t,m,512,state[15]+128);t.angle=(t.angle+128)%256;emit(c,2,out);state[15]=(-state[15]-8)%256;state[14]=(state[14]-6)%256
            else origin(t,m,768,state[15]);t.spread=5;emit(c,0,out);origin(t,m,768,128-state[15]);t.spread=4;emit(c,0,out);state[15]=(state[15]+8)%256 end;out('sound',3)
        end
        if frame==(pattern==4 and 256 or 192)then reposition(m)end
    else error('TH05梦子攻击回调未知')end
end
function Y.sweep(m,c,random,host,out)
    local frame,t,s,state=m.phase_frame,c.bullet_template,c.custom[0],c.boss_state
    if frame<32 then
        charge(m,c,out);if frame==16 then m.sprite=184;t.spawn_type,t.pattern,t.group,t.spread,t.spread_delta,t.speed=16,52,2,5,({24,16,12,10})[c.rank+1],128;out('sound',8);s.val1,s.speed=32,64;c.boss2.y=random:next16()%512;state[15],state[14],state[13]=({40,30,24,16})[c.rank+1],0,0 end;return
    end
    if state[13]==0 then
        if frame%8==0 then s.angle=state[14];s.x=state[14]==0 and 256 or 5888;s.y=c.boss2.y;Y.swords_add(c,out);c.boss2.y=M.word(c.boss2.y+state[15]*16);state[14]=(state[14]+128)%256;if c.boss2.y>=6016 then c.boss2.y=random:next16()%512;state[13]=(state[13]+1)%256 end end
    elseif frame%4==0 then
        if t.speed>96 then t.speed=8;out('sound',15);state[13]=(state[13]+1)%256;if state[13]>5 then state[13]=0;return end;t.angle=aimed(c,t)end
        t.speed=(t.speed+8)%256;emit(c,0,out)
    end
end
function Y.final_ring(m,c,host,out)
    local t,state=c.bullet_template,c.boss_state
    if m.phase_frame<32 then charge(m,c,out);if m.phase_frame==16 then m.sprite=184;t.spawn_type,t.pattern,t.group,t.spread,t.special_motion,t.speed=16,116,4,18,2,38;host.tune(t);out('sound',8);state[15],c.special_parameter,state[14]=0,2,0 end;return end
    if m.phase_frame%16==0 then t.angle=state[14];if state[15]%2~=0 then c.special_angle,t.angle=64,(128-t.angle)%256 else c.special_angle=192 end;emit(c,3,out);state[14],state[15]=(state[14]+1)%256,(state[15]+1)%256;out('sound',3)end
end
function Y.update(m,p,c,digits,random,host,out)
    c.homing_x,c.homing_y=m.x,m.y;local t,g,s,state=c.bullet_template,c.gather_template,c.custom[0],c.boss_state;t.x,t.y,g.x,g.y,s.x,s.y=m.x,m.y,m.x,m.y,m.x,m.y;m.phase_frame=M.word(m.phase_frame+1)
    if m.phase==0 then
        if m.phase_frame==1 then m.hp,m.end_hp,g.radius,g.angle_delta,g.ring_points,m.sprite,m.vx=8300,7500,1024,2,8,180,64;for pattern=193,228 do out('convert_tiny',pattern)end;c.boss_sprite_left,c.boss_sprite_right,c.boss_sprite_stay=180,180,180 end
        if c.boss2.y>=-512 then c.boss2.y=M.word(c.boss2.y-16);c.shot_box_rx,c.shot_box_ry,c.shot_box_x,c.shot_box_y=384,384,c.boss2.x,c.boss2.y;if assert(host.shots_hittest(c))%65536~=0 then out('sound',10)end end
        if m.phase_frame<64 then B.hittest_invincible(m,c,host,out)
        else m.sprite=188;m.x=M.word(m.x+32);if m.x>=3072 then m.sprite,m.phase,m.phase_frame=180,1,0;out('sound',13);c.bg_bombing_func=c.yumeko_bg_func end end
    elseif m.phase==1 then
        B.hittest_invincible(m,c,host,out);if m.phase_frame>=64 then m.phase,m.phase_frame,m.mode,m.phase_state,c.yumeko_pattern,c.boss_custombullets_render=2,0,1,0,1,c.yumeko_swords_render_func end
    elseif m.phase==2 or m.phase==5 then
        local finished=false
        if m.mode==0 then
            if Y.fly_bounce(m,c,32,64,random)then m.phase_frame,m.mode=0,1;m.phase_state=(m.phase_state+1)%256;if m.phase_state>=20 then finished=true else c.yumeko_pattern=(m.phase==2 and{1,2}or{4,5})[m.phase_state%2+1]end end
        elseif m.mode==1 then Y.pattern(m,c,random,host,out)end
        if not finished and m.mode~=0 and B.hittest(m,c,host,out)then Mid.bonus(m,c,10,true,random,out);finished=true end
        if finished then B.phase_next(m,p,c,m.phase==2 and 0 or 3,m.phase==2 and 5700 or 2700,random,out)end
    elseif m.phase==3 or m.phase==6 then
        B.hittest(m,c,host,out);if B.fly_towards(m,c,3072,1024)then m.phase,m.phase_frame=(m.phase+1)%256,0;c.yumeko_pattern=m.phase==4 and 3 or 6 end
    elseif m.phase==4 or m.phase==7 or m.phase==8 then
        if m.phase==8 then Y.sweep(m,c,random,host,out)else Y.pattern(m,c,random,host,out)end
        local finished=m.phase_frame>=2000
        if not finished and B.hittest(m,c,host,out)then Mid.bonus(m,c,10,true,random,out);finished=true end
        if finished then local phase=m.phase;B.phase_next(m,p,c,1,phase==4 and 4500 or phase==7 and 1200 or 0,random,out);if phase==4 then c.yumeko_pattern=4 end;if phase~=8 then m.mode=1 end end
    elseif m.phase==9 then
        B.hittest(m,c,host,out);if B.fly_towards(m,c,3072,1536)then m.phase,m.phase_frame,m.phase_state=10,0,0 end
    elseif m.phase==10 then
        Y.final_ring(m,c,host,out);local finished=m.phase_frame>=1200
        if not finished and B.hittest(m,c,host,out)then m.phase_state=1;finished=true end
        if finished then out('explosion_small',4);m.phase_frame,m.phase,c.boss_custombullets_render=0,253,c.null_near end
    else B.defeat_update(m,p,c,65,digits,random,out);return end
    Y.swords_update(c,out);out('hud_hp',{current=m.hp,maximum=8300})
end
function Y.render(m,c,out)
    if m.phase==254 then out('boss_sprite',{left=math.floor(m.x/16),top=math.floor(m.y/16)-16,pattern=m.sprite,large=true})
    else
        if m.phase==0 then out('gate_sprite',{left=math.floor(c.boss2.x/16),top=math.floor(c.boss2.y/16)-16,pattern=192})end
        out('boss_sprite',{left=math.floor(m.x/16),top=math.floor(m.y/16)-16,pattern=m.sprite+math.floor(c.frame_mod16/4),white=m.damage~=0});m.damage=0
    end;out('explosions_small_update',0);out('explosions_big_update',0)
end
return Y
