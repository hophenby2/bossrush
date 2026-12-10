-- TH05 boss/generic.cpp；共享命中、掉落、换阶段和原488帧关卡退出流程。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local Mid=dofile('mod/GAME/original/pc98/th05_midboss.lua');local bit=require('bit');local B={}
function B.new()return{x=0,y=0,px=0,py=0,vx=0,vy=0,hp=0,sprite=0,phase=0,phase_frame=0,damage=0,mode=0,angle=0,phase_state=0,end_hp=0}end
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function B.fly_random(m,c,frame,random)
    frame=M.word(frame)
    if frame==0 then
        if m.x<2304 then m.angle=(random:next16()%96-48)%256
        elseif m.x>3840 then m.angle=(bit.band(random:next16(),96)+48)%256
        else m.angle=random:next16()%256 end
        if c.next_y_direction==1 and m.angle<128 or c.next_y_direction==2 and m.angle>=128 then m.angle=(-m.angle)%256 end
        c.next_y_direction=0
    end
    if frame>=0 then
        m.vx,m.vy=M.polar(m.angle,M.word(64-frame*2));m.x,m.y=M.word(m.x+m.vx),M.word(m.y+m.vy);m.sprite=(m.vx<0 and c.boss_sprite_left or c.boss_sprite_right)%256
        if m.y<c.boss_clamp.top then m.y=c.boss_clamp.top;c.next_y_direction=2 elseif m.y>c.boss_clamp.bottom then m.y=c.boss_clamp.bottom;c.next_y_direction=1 end
        m.x=math.max(c.boss_clamp.left,math.min(c.boss_clamp.right,m.x))
        if frame>=28 then m.sprite=c.boss_sprite_stay%256;return true end
    end;return false
end
function B.fly_towards(m,c,x,y)
    x,y=M.word(x),M.word(y);local reached=0;local distance=M.word(x-m.x);local step=trunc(distance/16)
    if step~=0 then m.x=M.word(m.x+step)else step=trunc(distance/4);if step~=0 then m.x=M.word(m.x+step)else m.x=x;reached=reached+1 end end
    m.sprite=(distance<0 and c.boss_sprite_left or c.boss_sprite_right)%256;distance=M.word(y-m.y);step=trunc(distance/16)
    if step~=0 then m.y=M.word(m.y+step)else step=trunc(distance/2);if step~=0 then m.y=M.word(m.y+step)else m.y=y;reached=reached+1 end end
    if reached==2 then m.sprite=c.boss_sprite_stay%256;return true end;return false
end
function B.hittest_player(m,c)
    if(m.y-c.player_y+256)%65536<=512 and(m.x-c.player_x+256)%65536<=512 then c.player_hit=1 end
end
function B.hittest_damage(m,c,rx,ry,sound,host,out)
    local damage=Mid.hittest(m,c,rx,ry,sound,host,out);B.hittest_player(m,c);return damage
end
function B.hittest(m,c,host,out)
    m.damage=B.hittest_damage(m,c,c.boss_hitbox_rx,c.boss_hitbox_ry,4,host,out)%256;m.hp=M.word(m.hp-m.damage);return m.hp<=m.end_hp
end
function B.hittest_invincible(m,c,host,out)B.hittest_damage(m,c,c.boss_hitbox_rx,c.boss_hitbox_ry,10,host,out)end
function B.items_drop(m,p,random,out)
    local left,top=M.word(m.x-1024),M.word(m.y-1024)
    for i=0,4 do local kind=p.power<128 and(i==2 and 3 or 0)or 1
        local x,y=M.word(left+random:next16()%2048),M.word(top+random:next16()%2048);out('item',{x=x,y=y,type=kind})
    end
end
function B.phase_next(m,p,c,explosion_type,next_end_hp,random,out)
    if M.word(explosion_type)~= -1 then
        out('explosion_small',M.word(explosion_type))
        if c.boss_phase_timed_out==0 then if c.bullet_clear_time<20 then c.bullet_clear_time=20 end;B.items_drop(m,p,random,out)end
    end
    c.boss_phase_timed_out=1;m.phase=(m.phase+1)%256;m.phase_frame,m.mode,m.phase_state=0,0,0;m.hp,m.end_hp=m.end_hp,M.word(next_end_hp)
end
function B.defeat_update(m,p,c,bonus_units,score_digits,random,out)
    if m.phase==253 then
        if m.phase_frame==1 then m.damage=0;out('explosion_small',0);out('sound',13)end
        if m.phase_frame==16 then out('explosion_small',4)end
        if m.phase_frame==32 then
            out('explosion_big',0);m.phase=(m.phase+1)%256;c.bullet_zap=m.phase_state
            if m.phase_state~=0 then Mid.bonus(m,c,bonus_units,true,random,out)end
            m.sprite,m.phase_frame,p.invincibility=4,0,255
        end
        c.homing_x,c.homing_y=-15984,-15984;return
    elseif m.phase==254 then
        if m.phase_frame<12 then c.shake_x=c.frame_mod2==0 and -4 or 4;c.shake_y=c.frame_mod4<=1 and -4 or 4 end
        c.bg_bombing_func,c.slowdown=c.tiles_render_all,2
        if m.phase_frame%8==0 then
            m.sprite=(m.sprite+1)%256
            if m.sprite>=12 then m.phase=(m.phase+1)%256;m.phase_frame,c.bombing_disabled,c.boss_fg_render=0,1,c.null_near end
        end;return
    end
    c.palette_tone,c.palette_changed=60,1
    if m.phase_frame==1 then
        c.resident.graze=(c.resident.graze+c.stage_graze)%65536
        if c.stage_id~=5 then out('dialog_animate',0);out(c.stage_id~=6 and'stage_clear_bonus'or'stage_allclear_bonus',0)
        else out('stage_allclear_bonus',0)end
    elseif m.phase_frame==416 then
        if c.stage_id<6 then local row=assert(c.resident.stage_score[c.stage_id]);for i=0,7 do row[i]=score_digits[i]end end
        if c.stage_id==5 then out('end_game',0)elseif c.stage_id==6 then out('end_extra',0)end
        c.overlay1=c.overlay_stage_leave_func;out('kaja_interrupt',0x020a)
    elseif m.phase_frame==488 then c.resident.stage=(c.resident.stage+1)%256;c.quit=2;out('frame_delay',1)end
    c.homing_x,c.homing_y=-15984,-15984
end
return B
