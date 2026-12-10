-- TH04 port64/yuuka5.cpp、yuuka5_render.cpp，N0zoM1z0 MIT：五面幽香七种攻击及全阶段。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local L=dofile('mod/GAME/original/pc98/th04_lasers.lua')
local C=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local Y={}
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
local function emit(sink,kind,x,y,value,count)C.emit(sink,kind,x,y,value,count)end
function Y.new(rank,previous)
    local s=previous and C.copy(previous)or C.snapshot();s.phase,s.mode,s.patterns_or_bonus,s.phase_frame,s.damage,s.vx,s.vy=0,0,0,0,0,0,0
    s.small[0].alive,s.small[1].alive,s.timed_out=0,0,1;s.x,s.y,s.px,s.py,s.sprite,s.hitbox_x,s.hitbox_y=3072,1024,3072,1024,128,416,416
    s.additional[0]=({144,160,168,180})[(rank<4 and rank or 1)+1]
    return{boss=s,sweep_x=0,midboss_frames_until=0,cloud_step=0,cloud_accumulator=0,palette_tone=0,move_state=0,stage_vm_disabled=false}
end
function Y.bad_ending_after_defeat(stage,rank,continues)return stage==4 and(continues~=0 or rank==0)end
function Y.move(m,centered,random)
    local s=m.boss
    if m.move_state==0 then m.move_state,s.damage,s.y=1,0,V.wrap(s.y+256)end
    if m.move_state==1 then
        if s.phase_frame<32 then return false end;s.phase_frame,m.move_state=0,2
        local x,y
        if centered~=0 then x,y=3072,1280 else x,y=random:next16()%4096+1024,random:next16()%1024+1024 end
        s.vx,s.vy=trunc(V.wrap(x-s.x)/64),trunc(V.wrap(y-s.y)/64);return false
    end
    if m.move_state==2 then C.move(s);if s.phase_frame<64 then return false end;s.phase_frame,m.move_state=0,3;return false end
    if m.move_state==3 then
        if s.phase_frame<8 then return false end;s.phase_frame,m.move_state,s.mode=0,0,254;s.y=V.wrap(s.y-256);return true
    end;return false
end
function Y.pattern(m,attack,c,bullets,gathers,lasers,random,sink)
    local s,t,g=m.boss,bullets.scratch,gathers.scratch
    local function sound(id)emit(sink,0,0,0,id)end
    local function tune()B.tune(t,c.bullets.rank,c.bullets.performance)end
    local function fire(special,fixed)
        local previous=bullets.player_hit;bullets.player_hit=false;B.add(bullets,t,c.bullets,random,special,fixed)
        local contact=bullets.player_hit;if contact then lasers.player_hit=1 end;bullets.player_hit=previous or contact
    end
    local function gather_only()F.gather.add(gathers,g,t,true)end
    local function circle()emit(sink,2,t.x,t.y)end
    local function finish()s.mode,s.phase_frame=255,0 end
    local frame=s.phase_frame
    if attack==0 then
        if frame==1 then m.sweep_x=V.wrap(s.x-512);t.spawn_type,t.pattern,t.group,t.count,t.delta,t.speed=2,59,45,11,5,40;tune()
        elseif frame==15 then t.angle=0
        elseif frame==31 or frame==63 or frame==95 or frame==127 then m.sweep_x=V.wrap(m.sweep_x+1024);t.angle=({[31]=128,[63]=112,[95]=96,[127]=80})[frame]
        elseif frame==47 or frame==79 or frame==111 then m.sweep_x=V.wrap(m.sweep_x-1024);t.angle=({[47]=16,[79]=32,[111]=48})[frame]
        elseif frame==140 then finish()end
        if math.fmod(s.phase_frame,16)==15 then t.x,t.y=m.sweep_x,s.y;fire();sound(3)end
    elseif attack==1 then
        if frame==1 then t.angle,t.spawn_type,t.pattern,t.group,t.count,t.speed=0,4,76,38,(c.bullets.rank+1)%256,64;m.cloud_step,m.cloud_accumulator=1,0;return end
        if frame<128 or(frame>128 and frame<256)then
            if m.cloud_accumulator>=16 then t.angle=(t.angle+(frame<128 and 7 or -7))%256;fire();sound(3);m.cloud_step,m.cloud_accumulator=(m.cloud_step+1)%256,(m.cloud_accumulator-16)%256 end
            m.cloud_accumulator=(m.cloud_accumulator+m.cloud_step)%256;return
        end
        if frame==128 or frame==256 then
            t.spawn_type,t.pattern,t.angle,t.speed,t.special_motion,bullets.special_parameter,t.count=2,59,frame==128 and 128 or 0,16,130,1,32;tune();fire(true,true)
            if frame==128 then t.spawn_type,t.speed,t.count,m.cloud_step,m.cloud_accumulator=4,64,(c.bullets.rank+1)%256,1,0;sound(9);t.pattern=76 else sound(9)end;return
        end;if frame==288 then finish()end
    elseif attack==2 then
        if frame==1 then g.x,g.y,g.ring_points,g.color,g.radius,g.angle_delta=t.x,t.y,32,11,4096,3;gather_only()
        elseif frame==3 then g.color=10;gather_only()elseif frame==5 then gather_only()
        elseif frame==17 then circle();s.circle_color=15;t.spawn_type,t.speed,t.special_motion,t.group,t.count,t.delta,t.pattern=2,32,135,45,7,8,59;tune();bullets.special_parameter=1 end
        if frame>=32 and frame%16==0 then t.angle=random:next16()%256;fire(true);sound(9)end
    elseif attack==3 then
        if frame==1 then t.spawn_type,t.pattern,t.group,t.delta,t.speed,t.special_motion,t.count,bullets.special_parameter=2,59,44,6,16,130,8,1
        elseif frame==170 then finish()end
        if math.fmod(s.phase_frame,16)==15 then fire(true);t.count=(t.count+3)%256;sound(3)end
    elseif attack==4 then
        if frame==1 then t.angle,t.spawn_type,t.pattern,t.group,t.count,t.delta,t.speed=V.angle(t.x,t.y,c.bullets.player_x,c.bullets.player_y),4,57,45,5,66,80;tune()
        elseif frame==128 then finish()end
        if math.fmod(s.phase_frame,8)==7 then t.delta=(t.delta-4)%256;fire();sound(3)end
    elseif attack==5 then
        if frame==16 then g.angle_delta=3
        elseif frame==48 or frame==56 or frame==64 or frame==72 or frame==80 or frame==40 then
            if frame==48 then t.angle=0;sound(8);m.palette_tone=100 end
            if frame~=40 then s.circle_color=15;circle()end
            g.angle_delta,g.x,g.y,g.ring_points,g.color,g.radius=(-g.angle_delta)%256,t.x,t.y,8,9,4096;gather_only()
        elseif frame==44 or frame==52 or frame==60 or frame==68 or frame==76 or frame==84 then gather_only()
        elseif frame==42 or frame==50 or frame==58 or frame==66 or frame==74 or frame==82 then g.color=8;gather_only()
        elseif frame==96 then
            local beam=lasers.scratch;beam.x,beam.y,beam.maximum_radius,beam.radius_speed,beam.line_frames,beam.static_frames,beam.outline=t.x,t.y,s.additional[0],6,32,144,8;L.add(lasers,sound)
        end
        if frame<128 then return end
        if frame<=160 then m.palette_tone=(m.palette_tone+2)%256;s.palette_tone,s.palette_changed=m.palette_tone,1
        elseif m.palette_tone>100 then m.palette_tone=(m.palette_tone-frame%2)%256;s.palette_tone,s.palette_changed=m.palette_tone,1 end
        if frame%32==0 then t.spawn_type,t.group,t.count,t.pattern,t.speed=2,38,32,76,72;tune();fire();t.angle=(t.angle+2)%256;sound(9)end
        if frame>=192 and c.bullets.frame_mod2~=0 then t.spawn_type,t.group,t.pattern,t.speed,t.count=2,27,55,32,2;tune();fire()end
    elseif attack==6 then
        if frame==48 then circle();s.circle_color,s.angle,s.additional[15],t.special_motion=15,16,16,255;return end
        if frame<64 or frame%8~=0 then return end
        t.spawn_type,t.count,t.delta,t.group,t.pattern,t.speed=4,5,1,45,57,40;tune();t.x,t.angle=V.wrap(t.x+512),s.angle;fire(true)
        t.x,t.angle=V.wrap(t.x-1024),(128-s.angle)%256;fire(true);s.angle=(s.angle-16)%256
        t.spawn_type,t.count,t.speed=1,3,24;tune();t.angle=s.additional[15];fire(true);t.x,t.angle=V.wrap(t.x+1024),(128-s.additional[15])%256;fire(true);s.additional[15]=(s.additional[15]+9)%256;sound(3)
    else error('幽香五面攻击未知：'..tostring(attack))end
end
function Y.update(m,c,bullets,gathers,lasers,random,sink)
    local s,t=m.boss,bullets.scratch
    local function sound(id)emit(sink,0,0,0,id)end
    local function increment()s.phase_frame=V.wrap(s.phase_frame+1)end
    local function hit(se)emit(sink,1,s.x,s.y,s.hitbox_x,s.hitbox_y);local damage=c.hit and c.hit(s.x,s.y,s.hitbox_x,s.hitbox_y)%65536 or 0;if damage~=0 then sound(se)end;return damage end
    local function invulnerable()increment();hit(10)end
    local function hit_phase()increment();s.damage=hit(4)%256;s.hp=V.wrap(s.hp-s.damage);return s.hp<=s.end_hp end
    local function small(kind)C.start_explosion(s.small[s.small[0].alive~=0 and 1 or 0],s.x,s.y,kind);sound(15)end
    local function bonus(units)
        s.point_times_two=0;s.score_delta=(s.score_delta+(units*1280)%65536)%4294967296;local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024)
        for i=1,units do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048);emit(sink,3,math.max(0,math.min(x,6144)),y,1280)end;s.timed_out=0
    end
    local function items()
        local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024);for i=0,4 do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048);emit(sink,4,x,y,c.power>=128 and 1 or(c.power<=123 and i==2 and 3 or 0))end
    end
    local function reset_attack()s.phase_frame,s.patterns_or_bonus,s.mode=0,0,0 end
    local function attack(a)Y.pattern(m,a,c,bullets,gathers,lasers,random,sink)end
    local function finish()s.homing_x,s.homing_y=s.x,s.y;L.update(lasers,c.bullets.player_x,c.bullets.player_y,sound);emit(sink,5,0,0,s.hp,9000)end
    t.x,t.y=s.x,V.wrap(s.y+256)
    if s.phase==0 then
        if s.phase_frame==0 then m.stage_vm_disabled,m.midboss_frames_until=true,0 end;invulnerable()
        if s.phase_frame<=128 then finish();return end
        s.phase,s.phase_frame=(s.phase+1)%256,0;sound(13);m.move_state,s.tile_column,s.background=0,15,5
    elseif s.phase==1 then
        invulnerable();if s.phase_frame==32 then s.palette_zero,s.palette_changed={64,64,64},1 end
        if s.phase_frame<64 then finish();return end
        s.phase,s.vx=(s.phase+1)%256,0;reset_attack();s.hp,s.end_hp,s.y=9000,7900,V.wrap(s.y-256)
    elseif s.phase==2 or s.phase==5 or s.phase==8 or s.phase==11 or s.phase==14 then
        local early=s.phase<11
        if s.mode==0 then attack(early and 0 or 3)elseif s.mode==1 then attack(early and 1 or 4)
        elseif s.mode==254 then s.phase_frame=0;s.patterns_or_bonus=(s.patterns_or_bonus+1)%256;s.mode=s.patterns_or_bonus%2
        elseif s.mode==255 then Y.move(m,0,random)end
        if m.move_state==0 then
            if s.patterns_or_bonus<4 then if not hit_phase()then finish();return end;bonus(15);items()end
            B.clear(bullets);small(0);s.phase=(s.phase+1)%256;s.hp=s.end_hp;if early then s.end_hp=V.wrap(s.end_hp-800)end
        else increment()end
    elseif s.phase==3 or s.phase==6 or s.phase==9 or s.phase==12 or s.phase==15 then
        increment();if not Y.move(m,1,random)then finish();return end;s.phase=(s.phase+1)%256;reset_attack()
    elseif s.phase==4 or s.phase==7 or s.phase==10 then
        attack(2);if s.phase_frame<500 then if not hit_phase()then finish();return end;bonus(15);items()end
        B.clear(bullets);small(1);s.phase=(s.phase+1)%256;reset_attack();s.hp=s.end_hp;s.end_hp=V.wrap(s.end_hp-(s.phase<10 and 1100 or 1200))
    elseif s.phase==13 or s.phase==16 then
        attack(5);invulnerable();if s.phase_frame<288 then finish();return end
        small(4);B.clear(bullets);s.phase=(s.phase+1)%256;s.hp=s.end_hp
        if s.phase==17 then s.end_hp,s.palette_zero,s.palette_changed=0,{128,64,64},1 else s.end_hp=V.wrap(s.end_hp-1200)end
        reset_attack();s.palette_tone,s.palette_changed=100,1
    elseif s.phase==17 then
        attack(6);if not hit_phase()and s.phase_frame<1000 then finish();return end
        small(1);s.phase=(s.phase+1)%256;s.patterns_or_bonus=s.phase_frame<1000 and 1 or 0;s.phase_frame,s.mode,s.palette_tone,s.palette_changed=0,0,100,1
    elseif s.phase==18 then
        increment();if s.phase_frame==16 then small(4)end
        if s.phase_frame==32 then
            C.start_explosion(s.big,s.x,s.y,2);sound(15);s.phase=254;bullets.zap_frame=s.patterns_or_bonus;if s.patterns_or_bonus~=0 then bonus(60)end
            s.sprite,s.phase_frame=4,0;sound(12);s.palette_zero,s.palette_changed,s.invincibility={0,0,0},1,255
        end
    else C.update_defeat(s,c,sink);return end;finish()
end
function Y.backdrop(phase,clock)
    if phase==0 then return clock<=2 and 0 or 1,0 elseif phase==1 then local cel=trunc(clock/4)%256;return cel<8 and 3 or 4,cel
    elseif phase<254 then return 2,0 end;return(phase==254 or clock<=2)and 0 or 1,0
end
function Y.prepare_render(m,frame,lasers)
    local s=m.boss;local out={};local function draw(kind,x,y,value,color,ex,ey,mode)
        out[#out+1]={kind=kind,x=V.wrap(x or 0),y=V.wrap(y or 0),value=(value or 0)%65536,color=(color or 0)%65536,end_x=V.wrap(ex or 0),end_y=V.wrap(ey or 0),mode=(mode or 0)%65536}
    end
    local x,y=math.floor(s.x/16),math.floor(s.y/16)
    if s.phase==254 then draw(10,x-16,y-32,s.sprite,0,0,0,3)
    elseif s.phase<=1 then draw(s.damage~=0 and 1 or 0,x,y-16,128);if s.damage~=0 then s.damage=0 end
    elseif s.phase<254 then
        if m.move_state==0 then
            local pattern=129+math.floor(frame%16/4)*2;draw(s.damage~=0 and 1 or 0,x-16,y-32,pattern);draw(s.damage~=0 and 1 or 0,x+32,y-32,pattern+1);if s.damage~=0 then s.damage=0 end
        elseif m.move_state==1 then draw(6,x+32,y+16,V.wrap(80-s.phase_frame*2),15);draw(0,x,y-16,128)
        elseif m.move_state==2 then draw(6,x+32,y+16,16,15)
        elseif m.move_state==3 then draw(6,x+32,y+16,V.wrap(s.phase_frame*8+16),15);draw(0,x,y-16,128)end
    end
    s.draws={};C.prepare_explosions(s);for _,d in ipairs(s.draws)do draw(d.kind,d.left,d.top,d.pattern_or_radius,d.color)end;s.draws=out
    if s.phase>=255 then return end
    local color=0;for _,d in ipairs(L.draws(lasers))do
        if d.kind==1 then color=d.color;draw(5,0,0,0,d.color,0,0,d.mode)
        elseif d.kind==2 then draw(8,d.x,d.y,0,color,0,d.end_y)
        elseif d.kind==3 then draw(6,d.x,d.y,d.radius,color)
        elseif d.kind==4 then draw(7,d.x,d.y,0,color,d.end_x,d.end_y)else draw(9)end
    end
end
return Y
