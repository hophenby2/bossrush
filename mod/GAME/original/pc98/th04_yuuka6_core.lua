-- TH04 port64/yuuka6_core.cpp，N0zoM1z0 MIT：主/镜像受弹、全阶段与共享实体尾部。
return function(Y,V,B,F,L,C,E)
local function emit(sink,kind,x,y,value,count)C.emit(sink,kind,x,y,value,count)end
local function small(s,kind,sink)C.start_explosion(s.small[s.small[0].alive~=0 and 1 or 0],s.x,s.y,kind);emit(sink,0,0,0,15)end
function Y.mirror_hittest(m,c,sink)
    if m.mirror_state~=2 then return false end
    m.shot_x,m.shot_y,m.shot_rx,m.shot_ry=m.mirror_x,m.mirror_y,384,768;emit(sink,1,m.shot_x,m.shot_y,384,768)
    m.mirror_damage=(c.ordinary_hit and c.ordinary_hit(m.shot_x,m.shot_y,384,768)or 0)%256
    if m.mirror_damage~=0 then emit(sink,0,0,0,4)end;m.boss.hp=V.wrap(m.boss.hp-m.mirror_damage);return m.boss.hp<0
end
function Y.phase_next(m,kind,end_hp,bullets,sink)
    local s=m.boss;if bullets.clear_time<20 then B.clear(bullets)end;small(s,kind,sink)
    s.phase,s.phase_frame,s.patterns_or_bonus,s.mode=(s.phase+1)%256,0,0,0;s.hp,s.end_hp=s.end_hp,end_hp;m.animation_frame,s.sprite,m.sprite_flag=0,128,1
end
function Y.update(m,c,bullets,gathers,sparks,lasers,entities,random,sink)
    local s=m.boss
    local function increment()s.phase_frame=V.wrap(s.phase_frame+1)end
    local function sound(id)emit(sink,0,0,0,id)end
    local function hit(se)
        m.shot_x,m.shot_y,m.shot_rx,m.shot_ry=s.x,s.y,s.hitbox_x,s.hitbox_y;emit(sink,1,m.shot_x,m.shot_y,m.shot_rx,m.shot_ry)
        local damage=c.hit and c.hit(m.shot_x,m.shot_y,m.shot_rx,m.shot_ry)%65536 or 0;if damage~=0 then sound(se)end;return damage%256
    end
    local function invulnerable()increment();hit(10)end
    local function hit_phase()increment();s.damage=hit(4);s.hp=V.wrap(s.hp-s.damage);return s.hp<=s.end_hp end
    local function bonus(units)
        s.point_times_two=0;s.score_delta=(s.score_delta+(units*1280)%65536)%4294967296;local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024)
        for i=1,units do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048);emit(sink,3,math.max(0,math.min(x,6144)),y,1280)end;s.timed_out=0
    end
    local function items()
        local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024);for i=0,4 do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048);emit(sink,4,x,y,c.power>=128 and 1 or(c.power<=123 and i==2 and 3 or 0))end
    end
    local function attack(a)Y.attack(m,a,c,bullets,gathers,lasers,entities,random,sink)end
    local function next_phase(kind,end_hp)Y.phase_next(m,kind,V.wrap(end_hp),bullets,sink)end
    local function tail()
        s.homing_x,s.homing_y=s.x,s.y;L.update(lasers,c.bullets.player_x,c.bullets.player_y,sound)
        entities.player_hit,entities.score_delta,entities.hit_x,entities.hit_y,entities.hit_rx,entities.hit_ry=lasers.player_hit,s.score_delta,m.shot_x,m.shot_y,m.shot_rx,m.shot_ry;entities.draws={}
        E.update(entities,{frame=c.frame,boss_x=s.x,boss_y=s.y,bullets=c.bullets,hit=c.ordinary_hit},bullets,sparks,random,sink)
        s.score_delta,m.shot_x,m.shot_y,m.shot_rx,m.shot_ry,lasers.player_hit=entities.score_delta,entities.hit_x,entities.hit_y,entities.hit_rx,entities.hit_ry,entities.player_hit
        emit(sink,5,0,0,s.hp,13300)
    end
    if s.phase==0 then
        if s.phase_frame==0 then m.stage_vm_disabled,m.midboss_frames_until,m.aux_flag,m.mirror_state=true,0,0,0 end
        invulnerable();if s.phase_frame<=128 then tail();return end
        s.phase,s.phase_frame=(s.phase+1)%256,0;sound(13);m.pattern_previous,s.background,s.tile_column=0,5,15
    elseif s.phase==1 then
        invulnerable();if s.phase_frame<64 then tail();return end
        s.phase,s.vx,s.patterns_or_bonus,s.mode,s.hp,s.end_hp,s.phase_frame,m.animation_frame,m.sprite_flag,m.fly_path=(s.phase+1)%256,0,0,0,13300,10600,0,0,1,random:next16()%2
    elseif s.phase==2 then
        local timeout=false
        if s.mode<=2 then attack(s.mode)elseif s.mode==255 and Y.phase2_fly(m)then s.mode=s.patterns_or_bonus%3;timeout=s.patterns_or_bonus>=10 end
        if not timeout then
            if s.sprite==0 then increment();tail();return end
            if not hit_phase()then tail();return end;bonus(20);items()
        end;next_phase(0,7600)
    elseif s.phase==3 then
        increment();if Y.move_towards(m,3072,1280)then s.phase,s.phase_frame,s.patterns_or_bonus=(s.phase+1)%256,0,0 end
    elseif s.phase==4 then
        local timeout=false
        if s.mode==0 then attack(3)
        elseif s.mode==255 and Y.move_towards(m,V.wrap(random:next16()%4608+768),1280)then s.mode=0;timeout=s.patterns_or_bonus>=10 end
        if not timeout then
            if s.sprite==0 or s.mode==255 then increment();tail();return end
            if not hit_phase()then tail();return end;bonus(20);items()
        end;next_phase(0,5400);m.aux_flag=1
    elseif s.phase==5 or s.phase==9 then
        increment();if m.sprite_flag~=0 then Y.animate(m,5)else s.phase,s.phase_frame=(s.phase+1)%256,0 end
    elseif s.phase==6 or s.phase==10 then
        attack(4);increment();Y.horizontal_wave(m)
        if s.phase_frame<320 or s.y~=1280 then tail();return end
        small(s,2,sink);if bullets.clear_time<20 then B.clear(bullets)end;s.phase,s.phase_frame,m.animation_frame=(s.phase+1)%256,0,0
    elseif s.phase==7 or s.phase==11 then
        hit_phase();if not Y.move_to_center(m)then tail();return end
        s.phase,s.patterns_or_bonus,s.mode,s.phase_frame,m.animation_frame,m.sprite_flag,m.mirror_state,m.pattern_previous=(s.phase+1)%256,0,255,0,0,2,1,255
    elseif s.phase==8 or s.phase==12 then
        local timeout=false
        if s.mode==0 then attack(5)elseif s.mode==1 then attack(6)elseif s.mode==2 then attack(11)
        elseif s.mode==255 and Y.move_towards(m,V.wrap(random:next16()%2304+768),1280)then
            repeat s.mode=random:next16()%3 until s.mode~=m.pattern_previous;m.pattern_previous=s.mode;timeout=s.patterns_or_bonus>=10
        end
        if not timeout then
            if s.sprite==0 then increment();tail();return end
            if s.mode<=2 then hit_phase();Y.mirror_hittest(m,c,sink)else increment()end
            if s.hp>s.end_hp then tail();return end;bonus(20);items()
        end
        next_phase(0,s.phase==8 and 3400 or 1200);if s.phase==9 then m.aux_flag=1 end;m.mirror_state=0
    elseif s.phase==13 then
        invulnerable();if not Y.move_to_center(m)then tail();return end
        s.phase,s.patterns_or_bonus,s.mode,s.phase_frame,m.animation_frame,m.sprite_flag,m.mirror_state=(s.phase+1)%256,0,0,0,0,2,1
    elseif s.phase==14 then
        local timeout=false
        if s.mode==0 then attack(7)elseif s.mode==1 then attack(8)elseif s.mode==2 then attack(9)
        elseif s.mode==255 then s.patterns_or_bonus=(s.patterns_or_bonus+1)%256;s.mode=s.patterns_or_bonus%3;timeout=s.patterns_or_bonus>=18 end
        if not timeout then if not hit_phase()then tail();return end;bonus(20);items()end;next_phase(3,0);s.sprite=146
    elseif s.phase==15 then hit_phase();if s.phase_frame<128 then tail();return end;s.phase=(s.phase+1)%256;bullets.scratch.spawn_type,bullets.scratch.angle=1,0
    elseif s.phase==16 then
        attack(10);if not hit_phase()and s.phase_frame<2500 then tail();return end
        small(s,1,sink);s.phase=(s.phase+1)%256;s.patterns_or_bonus=s.phase_frame<2500 and 1 or 0;s.phase_frame,s.mode,s.palette_tone,s.palette_changed=0,0,100,1
    elseif s.phase==17 then
        increment();if s.phase_frame==16 then small(s,4,sink)end
        if s.phase_frame==32 then
            C.start_explosion(s.big,s.x,s.y,2);sound(15);s.phase=254;bullets.zap_frame=s.patterns_or_bonus;if s.patterns_or_bonus~=0 then bonus(70)end
            s.sprite,s.phase_frame=4,0;sound(12);s.palette_changed,s.invincibility=1,255
        end
    else C.update_defeat(s,c,sink);return end;tail()
end
end
