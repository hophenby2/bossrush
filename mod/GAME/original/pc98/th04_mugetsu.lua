-- TH04 port64/mugetsu.cpp，N0zoM1z0 MIT：Extra梦月三种转场、七攻击与完整交接前流程。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local C=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local M={}
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
local function emit(sink,kind,x,y,value,count)C.emit(sink,kind,x,y,value,count)end
function M.new(previous)
    local s=previous and C.copy(previous)or C.snapshot();s.phase,s.mode,s.patterns_or_bonus,s.phase_frame,s.damage,s.vx,s.vy=0,0,0,0,0,0,0
    s.small[0].alive,s.small[1].alive,s.timed_out=0,0,1;s.x,s.y,s.px,s.py,s.sprite,s.hitbox_x,s.hitbox_y,s.additional[0]=3072,1280,3072,1280,128,384,768,0
    return{boss=s,anchor_x=0,anchor_y=0,gather_offset=0,midboss_frames_until=0,transition=0,cycle=0,flash=0,bomb_invincibility=0,stage_vm_disabled=false}
end
function M.transition(m,c,bullets,gathers,sink)
    local s,g=m.boss,gathers.scratch;m.gather_offset=m.transition==0 and 16 or(m.transition==1 and 0 or -80)
    local frame=V.wrap(s.phase_frame+m.gather_offset)
    if frame==32 or frame==34 or frame==36 then
        if frame==32 then g.radius,g.x,g.y,g.ring_points,g.color=5120,m.anchor_x,V.wrap(m.anchor_y-160),16,14 end;if frame==34 then g.color=7 end
        g.angle_delta=254;F.gather.add(gathers,g,bullets.scratch,true);g.angle_delta=2;F.gather.add(gathers,g,bullets.scratch,true)
    elseif frame==48 then emit(sink,2,g.x,g.y);s.circle_color=15 end
    local f=s.phase_frame
    if m.transition==0 then
        if f<16 then return 0 end;if f==16 then s.sprite=129;return 0 end;if s.sprite<24 then return 0 end
        if f<48 then if f==24 then emit(sink,0,0,0,8)end;s.sprite=c.frame%2==1 and 130 or 129;return 0 end
        if f==48 then s.sprite=128;return 1 end;return f<128 and 2 or 3
    end
    if f==34 then s.sprite,s.x,s.y=0,m.anchor_x,m.anchor_y
    elseif f==32 or f==38 then s.sprite=135 elseif f==30 or f==40 then s.sprite=134
    elseif f==28 or f==42 then s.sprite=133 elseif f==26 or f==44 then s.sprite=132
    elseif f==24 or f==46 then s.sprite=131 elseif f==16 or f==48 then s.sprite=129 end
    local limit,finish=m.transition==1 and 64 or 128,m.transition==1 and 144 or 192
    if f<48 then return 0 end
    if f<limit then if m.transition==2 and f==48 then emit(sink,0,0,0,8)end;s.sprite=c.frame%2==1 and 130 or 129;return 0 end
    if f==limit then s.sprite=128;return 1 end;return f<finish and 2 or 3
end
function M.pattern(m,attack,c,bullets,gathers,random,sink)
    local s,t=m.boss,bullets.scratch;local function sound(id)emit(sink,0,0,0,id)end
    local function fire(special,fixed)B.add(bullets,t,c.bullets,random,special,fixed)end
    local function finish()s.phase_frame,s.mode=0,255 end
    if attack==5 then
        if c.frame%8~=0 then return end;t.angle,t.group,t.count,t.speed=s.angle,38,16,(trunc(s.phase_frame/256)+32)%256;fire()
        t.pattern,t.spawn_type,t.angle,t.count,t.speed=76,2,(-t.angle*2)%256,4,(t.speed+16)%256;fire();s.angle=(s.angle+(math.fmod(s.phase_frame,1024)<512 and 3 or -3))%256;return
    elseif attack==6 then
        if c.frame%8~=0 then return end;t.group,t.count,t.pattern,t.spawn_type,t.angle,t.speed=38,32,76,2,random:next16()%256,112;fire();return
    end
    local step=M.transition(m,c,bullets,gathers,sink)
    if attack==0 then
        if step==1 then t.group,t.count,t.speed,t.angle,s.additional[15]=38,8,32,random:next16()%256,random:next16()%2
        elseif step==2 and c.frame%4==0 then fire();t.speed,t.angle=(t.speed+3)%256,(t.angle+(s.additional[15]~=0 and 4 or -4))%256;sound(3)
        elseif step==3 then finish()end
    elseif attack==1 then
        if step==1 then
            sound(15);t.spawn_type,t.pattern,t.angle,t.group,t.count,t.special_motion,t.speed=2,59,0,38,32,129,40
            bullets.special_parameter,bullets.special_angle=2,224;B.tune(t,c.bullets.rank,c.bullets.performance);fire(true,true);bullets.special_angle=32;fire(true,true)
            t.angle,t.delta=V.angle(s.x,s.y,c.bullets.player_x,c.bullets.player_y),66
        elseif step==2 then
            local mod=s.phase_frame%8;if mod==0 then t.delta=(t.delta-8)%256 end;t.spawn_type,t.pattern,t.speed,t.group,t.count=2,76,(mod*12+32)%256,45,2;fire();if c.frame%4==0 then sound(3)end
        elseif step==3 then finish()end
    elseif attack==2 then
        if step==1 then t.spawn_type,t.pattern,t.group,t.count,t.speed,t.angle=5,57,38,40,16,random:next16()%256;fire();sound(15)elseif step==2 then finish()end
    elseif attack==3 then
        if step==1 then t.special_motion,t.group,bullets.special_parameter=129,0,1
        elseif step==2 and c.frame%2==1 then
            t.spawn_type,t.pattern,t.speed=2,58,random:next16()%64+16;t.x,t.y=V.wrap(s.x-512+random:next16()%1024),V.wrap(s.y-416+random:next16()%512)
            t.angle,bullets.special_angle=0,64;fire(true);t.speed,t.angle,bullets.special_angle=random:next16()%64+16,128,192;fire(true);sound(9)
        elseif step==3 then finish()end
    elseif attack==4 then
        if step==1 then t.group,t.count=38,32;B.tune(t,c.bullets.rank,c.bullets.performance)
        elseif step==2 and c.frame%8==0 then
            t.spawn_type,t.pattern,t.speed=random:next16()%2,57,random:next16()%64+16;t.x,t.y=V.wrap(s.x-512+random:next16()%1024),V.wrap(s.y-416+random:next16()%512);t.angle=random:next16()%256;fire();sound(3)
        elseif step==3 then finish()end
    end
end
function M.update(m,c,bullets,gathers,random,sink)
    local s,t=m.boss,bullets.scratch;local function sound(id)emit(sink,0,0,0,id)end
    local function tick()s.phase_frame=V.wrap(s.phase_frame+1)end
    local function hit()
        if m.bomb_invincibility~=0 then emit(sink,1,s.x,s.y,768,768);local d=c.hit and c.hit(s.x,s.y,768,768)%65536 or 0;if d~=0 then sound(10)end
        elseif s.sprite<=130 and s.sprite~=0 then
            tick();emit(sink,1,s.x,s.y,s.hitbox_x,s.hitbox_y);local d=c.hit and c.hit(s.x,s.y,s.hitbox_x,s.hitbox_y)%65536 or 0;if d~=0 then sound(4)end
            s.damage=d%256;s.hp=V.wrap(s.hp-s.damage);return s.hp<=s.end_hp
        end;tick();return false
    end
    local function small(kind)C.start_explosion(s.small[s.small[0].alive~=0 and 1 or 0],s.x,s.y,kind);sound(15)end
    local function bonus(units)
        s.point_times_two=0;s.score_delta=(s.score_delta+(units*1280)%65536)%4294967296;local x,y=V.wrap(s.x-1024),V.wrap(s.y-1024)
        for i=1,units do local px,py=V.wrap(x+random:next16()%2048),V.wrap(y+random:next16()%2048);emit(sink,3,math.max(0,math.min(px,6144)),py,1280)end;s.timed_out=0
    end
    local function drops()
        local x,y=V.wrap(s.x-1024),V.wrap(s.y-1024);for i=0,4 do local px,py=V.wrap(x+random:next16()%2048),V.wrap(y+random:next16()%2048);emit(sink,4,px,py,c.power>=128 and 1 or(c.power<=123 and i==2 and 3 or 0))end
    end
    if c.bombing then m.bomb_invincibility=32 end;if m.bomb_invincibility~=0 then m.bomb_invincibility=(m.bomb_invincibility-1)%256 end
    t.x,t.y,t.spawn_type=s.x,V.wrap(s.y-160),1
    local function attack(a)M.pattern(m,a,c,bullets,gathers,random,sink)end
    local function tail()s.homing_x,s.homing_y=s.x,s.y;emit(sink,5,0,0,s.hp,9400)end
    if s.phase==0 then
        if s.phase_frame==0 then m.stage_vm_disabled,m.midboss_frames_until,m.transition,m.bomb_invincibility,s.hp,s.end_hp,m.anchor_x,m.anchor_y=true,0,0,0,9400,3700,s.x,s.y end
        hit();if s.phase_frame<=128 then tail();return end;s.phase,s.phase_frame=(s.phase+1)%256,0;sound(13);s.tile_column,s.background=15,4
    elseif s.phase==1 then hit();if s.phase_frame<64 then tail();return end;s.phase,s.mode,s.patterns_or_bonus,s.phase_frame,s.vx,m.cycle=(s.phase+1)%256,0,2,0,0,0
    elseif s.phase==2 then
        if s.mode==0 or s.mode==6 then attack(0)elseif s.mode==3 then attack(3)
        elseif s.mode==1 or s.mode==4 or s.mode==5 then attack(2)elseif s.mode==2 or s.mode==7 then attack(1)
        elseif s.mode==255 and s.phase_frame>16 then
            if random:next16()%4==0 then m.transition=0
            else
                m.transition=1;local mode;repeat mode=random:next16()%5 until mode~=s.patterns_or_bonus;s.patterns_or_bonus,m.anchor_x,m.anchor_y=mode,V.wrap(mode*1024+1024),s.y
            end;s.phase_frame=0;m.cycle=(m.cycle+1)%256;s.mode=m.cycle%8
        end
        if m.cycle>=32 and s.mode~=255 and s.phase_frame>24 then attack(6)end
        if m.cycle<36 then if not hit()then tail();return end;bonus(100)end
        B.clear(bullets);drops();small(0);s.phase,s.phase_frame,s.mode,s.patterns_or_bonus=(s.phase+1)%256,0,0,0;s.hp,s.end_hp,m.cycle,m.anchor_x=s.end_hp,0,0,3072
    elseif s.phase==3 then hit();if s.phase_frame<64 then tail();return end;s.phase,m.transition,s.phase_frame=(s.phase+1)%256,2,0
    elseif s.phase==4 then hit();attack(4);if s.phase_frame~=0 then tail();return end;small(3);s.phase,s.phase_frame,s.sprite=(s.phase+1)%256,0,129
    elseif s.phase==5 then hit();if s.phase_frame<128 then tail();return end;s.phase,s.phase_frame=(s.phase+1)%256,0
    elseif s.phase==6 then
        attack(5);if s.phase_frame>=3000 then attack(6)end;if not hit()and s.phase_frame<4000 then tail();return end
        small(1);s.phase=(s.phase+1)%256;s.patterns_or_bonus=s.phase_frame<4000 and 1 or 0;s.phase_frame,s.mode,s.palette_tone,s.palette_changed=0,0,100,1
    elseif s.phase==7 then
        tick();if s.phase_frame==16 then small(4)end
        if s.phase_frame==32 then
            C.start_explosion(s.big,s.x,s.y,2);sound(15);s.phase=254;bullets.zap_frame=s.patterns_or_bonus;if s.patterns_or_bonus~=0 then bonus(200)end
            s.sprite,s.phase_frame=4,0;sound(12);s.palette_changed,s.invincibility=1,255
        end
    elseif s.phase==254 then C.update_defeat(s,c,sink);return
    else error('梦月阶段需要Extra对话所有者：'..tostring(s.phase))end;tail()
end
function M.prepare_render(m)
    local s=m.boss;s.draws={};local x,y=math.floor(s.x/16),math.floor(s.y/16)-32
    if s.sprite~=0 then
        if s.phase<254 then
            if s.damage==0 then
                C.draw(s,0,x,y,s.sprite);if m.bomb_invincibility~=0 and(m.bomb_invincibility>=32 or m.bomb_invincibility%2==1)then C.draw(s,0,x-15,y,136);C.draw(s,0,x+33,y,137)end
            else m.flash=(m.flash+1)%256;C.draw(s,m.flash%2==1 and 0 or 1,x,y,s.sprite);s.damage=0 end
        elseif s.phase==254 then C.draw(s,2,x,y,s.sprite)end
    end;C.prepare_explosions(s)
end
function M.background(phase,clock)
    if phase==0 then return clock<=2 and{{kind=5},{kind=0}}or{{kind=1}}end
    if phase==1 then local cel=trunc(clock/4)%256;if cel<8 then return{{kind=0},{kind=3,x=cel}}end;return{{kind=4},{kind=2,x=32,y=16,value=16},{kind=3,x=cel}}end
    if phase<254 then return{{kind=2,x=32,y=16,value=16},{kind=4}}end;return{{kind=(phase==254 or clock<=2)and 0 or 1}}
end
return M
