-- TH05 Extra Alice：18阶段、四组充能攻击、Bomb伤害门、火墙与蛇弹。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local B=dofile('mod/GAME/original/pc98/th05_boss.lua');local Mid=dofile('mod/GAME/original/pc98/th05_midboss.lua');local C=dofile('mod/GAME/original/pc98/th05_cheetos.lua');local L=dofile('mod/GAME/original/pc98/th05_lasers.lua');local bit=require('bit');local E={}
local regular={{1,2},{4,5},{7,8},{10,11}};local hp_regular={21000,15100,9600,3400};local hp_charge={18100,12600,6800,0};local next_regular={3,6,9,12};local next_charge={4,7,10}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function emit(c,slot,out)local t={};for k,v in pairs(c.bullet_template)do t[k]=v end;out('bullet',{slot=slot,template=t,special_parameter=c.special_parameter,special_angle=c.special_angle})end
function E.firewave_add(c,amp,right)for i=0,1 do local w=c.firewaves[i];if w.alive==0 then w.alive,w.right,w.bottom,w.amp=1,right and 1 or 0,16,M.word(amp);return end end end
function E.firewaves_update(c)for i=0,1 do local w=c.firewaves[i];if w.alive~=0 then w.bottom=M.word(w.bottom+4);if w.bottom>=608 then w.alive=0 end end end end
function E.hittest(m,c,host,out)
    if c.bombing~=0 then c.exalice_bomb_invincibility=39 end
    if c.exalice_bomb_invincibility==0 then return B.hittest(m,c,host,out)end;return false
end
function E.phase_next(m,p,c,explosion,next_hp,random,out)
    if explosion~=-1 then out('explosion_small',explosion);if c.boss_phase_timed_out==0 then c.bullet_zap_drop_point_items,c.bullet_zap=1,1;B.items_drop(m,p,random,out)end end
    c.boss_phase_timed_out=1;m.phase,m.phase_frame,m.mode,m.phase_state,m.hp,m.end_hp=(m.phase+1)%256,0,0,0,m.end_hp,M.word(next_hp)
end
function E.pattern(m,c,pattern,random,host,out)
    local frame,t,s,l,state=m.phase_frame,c.bullet_template,c.custom[0],c.lasers.template,c.boss_state
    if pattern==1 then
        t.spawn_type,t.speed,t.angle,t.group,t.pattern,t.spread,t.spread_delta=16,bit.band(random:next16(),31)+40,(bit.band(random:next16(),120)-64)%256,3,84,5,12;emit(c,0,out);if frame%4==0 then out('sound',3)end;return frame==128
    elseif pattern==2 then
        if frame==64 then state[15]=(1-state[15])%256 end
        if frame%4==0 then t.spawn_type,t.speed,t.angle,t.group,t.special_motion,c.special_parameter,t.spread,t.spread_delta,t.pattern=19,64,(t.angle+(state[15]~=0 and 2 or -2))%256,4,1,1,12,10,48;if frame%8==0 then emit(c,0,out)else t.spread,t.pattern=8,84;emit(c,2,out)end;out('sound',3)end
        B.fly_random(m,c,frame-100,random);return frame==128
    elseif pattern==3 then
        if frame==64 then state[14],state[13],c.pellet_bottom_color=64,0,7 end
        if frame%2==0 then
            if frame%4==0 then
                t.spawn_type,t.pattern,t.group,t.spread,t.spread_delta,t.speed,t.angle=16,0,3,5,6,80,state[14];emit(c,0,out);t.angle=(-t.angle)%256;emit(c,0,out)
                if state[13]==0 then state[14]=(state[14]-3)%256;if state[14]<=20 then state[13]=(state[13]+1)%256 end else state[14]=(state[14]+3)%256;if state[14]>=64 then state[13]=(state[13]-1)%256 end end
                if frame%16==0 then c.exalice_aim_x=M.word(random:next16()%1536+t.x-768);c.exalice_aim_y=M.word(random:next16()%1024+t.y-512);state[15]=M.angle(c.exalice_aim_x,c.exalice_aim_y,c.player_x,c.player_y)end
            end
            t.x,t.y,t.spawn_type,t.angle,t.group,t.speed,t.pattern=c.exalice_aim_x,c.exalice_aim_y,18,state[15],0,96,84;emit(c,0,out)
        end
        if frame%128==0 then E.firewave_add(c,128,frame%256==0);out('sound',13)end;if frame>=256 then B.fly_random(m,c,frame%128-96,random)end;return false
    elseif pattern==4 then
        if frame%2==0 then
            t.spawn_type,t.speed,t.angle,t.group,t.special_motion,c.special_parameter,t.pattern,t.spread,t.spread_delta=16,bit.band(random:next16(),31)+12,(bit.band(random:next16(),127)+128)%256,2,9,1,46,3,12;emit(c,2,out)
            if frame%4==0 then out('sound',3);t.spawn_type=18;t.x=M.word(random:next16()%1536-768+t.x);t.y=M.word(random:next16()%1024-512+t.y);t.pattern,t.group,t.speed,t.stack,t.stack_delta,t.angle=0,7,48,4,6,0;emit(c,0,out)end
        end;return frame==128
    elseif pattern==5 then
        if frame==64 then state[15]=(1-state[15])%256 end
        if frame%8==0 then t.spawn_type,t.speed,t.angle,t.group,t.spread,t.spread_delta,t.pattern=19,88,(t.angle+(state[15]~=0 and 3 or -3))%256,4,22,8,52;emit(c,0,out);out('sound',3)end;return frame==128
    elseif pattern==6 then
        if frame==64 then t.spread=8 end
        if frame%16==0 then t.pattern,t.spawn_type,t.speed,t.group,t.special_motion=52,19,32,4,8;if frame%128==0 and t.spread<14 then t.spread=(t.spread+1)%256 end;c.special_parameter,t.angle=1,(t.angle+2)%256;emit(c,2,out);out('sound',3)end;return false
    elseif pattern==7 then
        local cycle=frame%16;l.color,l.width,l.active_age,l.shrink_age=3,8,47,80
        if frame<144 then
            if cycle==0 or cycle==8 then l.angle=(M.angle(l.x,l.y,c.player_x,c.player_y)+(cycle==0 and 48 or -48))%256;L.fixed(c.lasers,c.exalice_laser_slot,false,out);c.exalice_laser_slot=M.word(c.exalice_laser_slot+1)
                if cycle==0 then t.spawn_type,t.pattern,t.group,t.angle,t.speed,t.spread,t.spread_delta=16,68,4,random:next16()%256,64,32,10;emit(c,0,out)end
            end
        end
        c.exalice_laser_slot=bit.band(c.exalice_laser_slot,15);for i=0,15 do local e=c.lasers.entities[i];if e.flag==2 then e.angle=(e.angle+(i%2==1 and 1 or -1))%256 end end
        if frame==208 then c.exalice_laser_slot=0;return true end;return false
    elseif pattern==8 then
        if frame%2==0 then t.spawn_type,t.group,t.special_motion,c.special_parameter,t.speed,t.spread,t.spread_delta,t.pattern=18,3,3,2,64,7,9,68;t.x=M.word(random:next16()%768-384+t.x);t.angle=0;emit(c,2,out);out('sound',3)end;B.fly_random(m,c,frame-100,random);return frame==128
    elseif pattern==9 then
        if frame==64 then l.color,l.width,l.angle,l.active_age,l.speed,state[15]=2,6,0,30,88,0 end
        if frame%4==0 then if state[15]==0 then l.angle=(l.angle+8)%256;if l.angle>=128 then state[15]=1 end elseif state[15]==1 then l.angle=(l.angle-8)%256;if l.angle==0 then state[15]=0 end end;L.shootout(c.lasers,c,out)end
        if frame>=256 then B.fly_random(m,c,frame%64-32,random);if frame>=512 and frame%16==0 then t.spawn_type,t.group,t.angle,t.speed,t.spread,t.spread_delta,t.pattern=16,5,0,64,32,10,68;emit(c,0,out)end end;return false
    elseif pattern==10 or pattern==11 then
        if pattern==10 and frame%16==0 then t.speed,t.spawn_type,t.group,t.pattern,t.angle,t.spread,t.spread_delta=56,18,3,47,0,9,15;emit(c,0,out)end
        if frame%(pattern==10 and 64 or 8)==0 then s.sprite,s.speed=11,pattern==10 and 48 or 64;local flip=frame%(pattern==10 and 128 or 16)==0;s.angle=(M.angle(s.x,s.y,c.player_x,c.player_y)+(pattern==10 and(flip and 32 or -32)or(flip and 64 or -64)))%256;C.add(c.cheetos);out('sound',15)end
        if pattern==11 then B.fly_random(m,c,frame%32,random)end;return frame==(pattern==10 and 256 or 128)
    elseif pattern==12 then
        t.y=M.word(t.y+1664);local gather=c.gather_template;gather.x,t.x=c.exalice_sweep_x,c.exalice_sweep_x
        if frame==64 then s.angle,t.angle,s.speed,t.speed,t.spawn_type,t.group,t.spread,t.spread_delta,t.pattern,state[15],state[14],state[13]=196,32,80,48,18,2,3,8,47,0,0,0;out('sound',8)end
        if frame<128 then
            if frame%8==0 then gather.color,gather.y,gather.radius,gather.angle_delta=14,t.y,4096,frame%16==0 and 2 or 254;out('gather_only',0)end
        elseif frame%2==0 then
            if frame%16==0 then gather.y,gather.radius,gather.angle_delta=t.y,2048,frame%32==0 and 2 or 254;out('gather_only',0)end
            t.angle=(128-t.angle)%256;emit(c,1,out);t.angle=(128-t.angle)%256;emit(c,1,out);out('sound',3);t.angle=(t.angle-state[15])%256
            if frame%32==0 then state[15]=(state[15]+state[14])%256;if state[13]==0 then state[14]=(state[14]+1)%256;if state[14]>=16 then state[13]=(state[13]+1)%256 end else state[14]=(state[14]-1)%256;if state[14]==0 then c.exalice_sweep_x=c.player_x;return true end end end
        end;return false
    else error('TH05 Extra Alice攻击回调未知')end
end
function E.charge(m,c,random,host,out)
    out('gather_3stack',{frame=M.word(m.phase_frame-48),first=6,other=7});if m.phase_frame==48 then m.sprite=181;out('sound',8)end
    if m.phase_frame>=64 and E.pattern(m,c,c.exalice_pattern,random,host,out)then m.phase_frame,m.mode=0,0;return true end;return false
end
function E.final_fan(m,c,random,out)
    local frame,t,state=m.phase_frame,c.bullet_template,c.boss_state;out('gather_3stack',{frame=M.word(frame-64),first=6,other=7})
    if frame==64 then m.sprite=181;out('sound',8);t.pattern,t.group,t.angle,t.spread,t.spread_delta,state[15],m.vx=116,2,random:next16()%256,5,21,0,0 end
    if frame>=128 then
        local lost=M.word(3400-m.hp)%4294967296
        if frame%2==0 then t.speed=(math.floor(lost*64%4294967296/3400)+40)%256;emit(c,0,out);t.angle=(t.angle+128)%256;emit(c,0,out);t.angle=(t.angle+135)%256;out('sound',9)end
        local _,dy=M.polar(state[15],m.vx);m.x=M.word(3072+dy);state[15]=(state[15]+2)%256;m.vx=M.word(math.floor(lost*64%4294967296*16%4294967296/3400))
    end
end
local function palette_wave(c,wave)
    local p=c.palette0
    if wave==0 then if p.r<96 then p.r=(p.r+2)%256;c.palette_changed=1 end
    elseif wave==1 then if p.b<96 then p.b,p.r=(p.b+2)%256,(p.r-2)%256;c.palette_changed=1 end
    elseif wave==2 then if p.r<48 then p.r,p.b=(p.r+1)%256,(p.b-1)%256;c.palette_changed=1 end
    else if p.g<64 then if p.r>0 then p.r=p.r-1 end;p.g=p.g+1;if p.b>0 then p.b=p.b-1 end;c.palette_changed=1 end end
end
function E.update(m,p,c,digits,random,host,out)
    if c.exalice_bomb_invincibility~=0 then c.exalice_bomb_invincibility=(c.exalice_bomb_invincibility-1)%256 end
    c.homing_x,c.homing_y=m.x,m.y;local t,g,s,l,state=c.bullet_template,c.gather_template,c.custom[0],c.lasers.template,c.boss_state;t.x,t.y,g.x,g.y,l.x,l.y,s.x,s.y=m.x,m.y,m.x,m.y,m.x,m.y,m.x,m.y;m.phase_frame=M.word(m.phase_frame+1)
    local wave=state[9];local approach=m.phase==3 or m.phase==5 or m.phase==7 or m.phase==9 or m.phase==11 or m.phase==13 or m.phase==15
    local regular_phase=m.phase==2 or m.phase==6 or m.phase==10 or m.phase==14;local charged=m.phase==4 or m.phase==8 or m.phase==12 or m.phase==16
    if m.phase==3 or m.phase==4 then palette_wave(c,0)elseif m.phase==5 or m.phase==6 then palette_wave(c,1)elseif m.phase==9 or m.phase==10 then palette_wave(c,2)elseif m.phase==13 or m.phase==14 then palette_wave(c,3)end
    if m.phase==0 then
        if m.phase_frame==1 then m.hp,m.end_hp,g.radius,g.angle_delta,g.ring_points,m.sprite=26500,23800,2048,2,8,180;c.boss_sprite_left,c.boss_sprite_right,c.boss_sprite_stay,c.exalice_bomb_invincibility=186,184,180,0;c.boss_clamp.left,c.boss_clamp.right,c.boss_clamp.top,c.boss_clamp.bottom=1024,5120,768,1536;for pattern=204,219 do out('convert_tiny',pattern)end end
        B.hittest_invincible(m,c,host,out);if m.phase_frame>=192 then m.phase,m.phase_frame=1,0;out('sound',13);c.palette0.r,c.palette0.g,c.palette0.b,c.palette_changed,c.exalice_backdrop,c.bg_bombing_func=0,0,0,1,196,c.exalice_bg_func end
    elseif m.phase==1 then
        B.hittest_invincible(m,c,host,out);if m.phase_frame>=64 then m.phase,m.mode,m.phase_state,m.phase_frame,c.boss_custombullets_render,state[15],c.exalice_pattern,state[9]=2,1,0,0,c.exalice_custom_render_func,0,1,0 end
    elseif regular_phase then
        local completed=false
        if m.mode==0 then
            if B.fly_random(m,c,m.phase_frame-32,random)then m.phase_frame,m.phase_state,m.mode=0,(m.phase_state+1)%256,(m.mode+1)%256;c.exalice_pattern=regular[wave+1][m.phase_state%2+1];completed=m.phase_state>=32 end
        elseif m.mode==1 then E.charge(m,c,random,host,out)end
        if not completed and E.hittest(m,c,host,out)then Mid.bonus(m,c,20,true,random,out);completed=true end
        if completed then E.phase_next(m,p,c,wave,hp_regular[wave+1],random,out);c.exalice_pattern=next_regular[wave+1]end
    elseif approach then
        if B.fly_towards(m,c,3072,1024)then m.phase_frame,m.phase,m.mode=0,(m.phase+1)%256,1 end;E.hittest(m,c,host,out)
    elseif charged then
        local done=E.charge(m,c,random,host,out);local completed=m.phase==16 and done and m.phase_state>=8 or m.phase~=16 and m.phase_frame>4000
        if m.phase==16 and done then m.phase_state=(m.phase_state+1)%256;completed=m.phase_state>8 end
        if not completed and E.hittest(m,c,host,out)then Mid.bonus(m,c,20,true,random,out);completed=true end
        if completed then E.phase_next(m,p,c,wave+1,hp_charge[wave+1],random,out);if wave<3 then c.exalice_pattern=next_charge[wave+1]end;c.pellet_bottom_color,c.exalice_backdrop,state[9]=9,200,(wave+1)%256 end
    elseif m.phase==17 then
        local pal=c.palette0
        if state[10]==0 then if pal.g>0 then pal.g=pal.g-1 else state[10]=1 end
        elseif state[10]==1 then pal.r,pal.g,pal.b=(pal.r+2)%256,(pal.g+1)%256,(pal.b+2)%256;if pal.r>=128 then state[10]=2 end
        else pal.r,pal.g,pal.b=(pal.r-2)%256,(pal.g-1)%256,(pal.b-2)%256;if pal.r==0 then state[10]=1 end end;c.palette_changed=1;E.final_fan(m,c,random,out)
        local completed=m.phase_frame>5000;if not completed and E.hittest(m,c,host,out)then m.phase_state=1;completed=true end
        if completed then out('explosion_small',4);m.phase_frame,m.phase,c.boss_custombullets_render,c.bullet_zap_drop_point_items=0,253,c.null_near,0 end
    else B.defeat_update(m,p,c,200,digits,random,out)end
    c.cheetos.player_hit=c.player_hit;C.update(c.cheetos,c);c.player_hit=c.cheetos.player_hit;E.firewaves_update(c);out('hud_hp',{current=m.hp,maximum=26500})
end
function E.render(m,c,out)
    local large=m.phase==254
    if large then out('boss_sprite',{left=math.floor(m.x/16),top=math.floor(m.y/16)-16,pattern=m.sprite,large=true})
    else local pattern=m.sprite+(c.exalice_bomb_invincibility%2~=0 and 8 or 0);out('boss_sprite',{left=math.floor(m.x/16),top=math.floor(m.y/16)-16,pattern=pattern,white=m.damage~=0});if m.damage~=0 then m.damage=0 end;if pattern<=181 and m.phase>=2 then out('boss_sprite',{left=math.floor(m.x/16),top=math.floor(m.y/16)-16,pattern=c.exalice_backdrop+math.floor(c.frame_mod16/4)})end end
    out('explosions_small_update',0);out('explosions_big_update',0)
end
function E.custom_render(c,out)
    for i=0,1 do local w=c.firewaves[i]
        if w.alive~=0 then
            local angle=math.floor(bit.band(w.bottom,15)/2);local top=bit.band(w.bottom,65520);top=M.word(top)
            while top>=16 and angle<128 do
                if top<384 then
                    local _,x=M.polar(angle,w.amp);if w.right==0 then x=M.word(x+16)else x=M.word(416-x)end;local left=x
                    if w.right==0 then
                        if x>32 then out('firewave_box',{left_byte=4,top=top,right_byte=trunc((x-1)/8),bottom=top+15})end
                        if(trunc(c.player_y/16)-top)%65536<16 and trunc(c.player_x/16)<x-32 then c.player_hit=1 end
                    else
                        x=M.word(x+16);if x<416 then out('firewave_box',{left_byte=trunc(x/8),top=top,right_byte=51,bottom=top+15})end
                        if(trunc(c.player_y/16)-top)%65536<16 and trunc(c.player_x/16)>x-32 then c.player_hit=1 end
                    end
                    out('firewave_sprite',{left=left,top=top,pattern=168+w.right})
                end;top,angle=top-16,angle+8
            end
        end
    end;C.render(c.cheetos,out)
end
return E
