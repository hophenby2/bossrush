-- TH04 port64/gengetsu.cpp，N0zoM1z0 MIT：Extra幻月完整阶段、波形移动与十二攻击。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local L=dofile('mod/GAME/original/pc98/th04_lasers.lua')
local C=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local G={}
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
local function emit(sink,kind,x,y,value,count)C.emit(sink,kind,x,y,value,count)end
function G.new()
    local m={boss=C.snapshot(),columns={},lasers=L.new(),wave_target=0,wave_amplitude=0,flash=0,bomb_invincibility=0}
    for i=0,15 do local q={unused={[0]=0,0},x=0,y=0,padding={}};for j=0,19 do q.padding[j]=0 end;m.columns[i]=q end;return m
end
function G.prepare_after_dialog(previous)
    local m=C.copy(previous);local s=m.boss;s.additional[0]=1;s.phase,s.mode,s.patterns_or_bonus,s.phase_frame,s.vx,s.vy,s.damage=0,0,0,0,0,0,0
    s.small[0].alive,s.small[1].alive,s.timed_out=0,0,1;s.x,s.y,s.px,s.py,s.sprite,s.hitbox_x,s.hitbox_y,s.bombing_disabled=3072,1536,3072,1536,128,384,768,0;return m
end
function G.gather_intro(m,bullets,gathers,sink)
    local s,g=m.boss,gathers.scratch
    if s.phase_frame==48 then g.radius,g.x,g.y,g.ring_points,g.color=5120,V.wrap(s.x-208),V.wrap(s.y-768),16,15
    elseif s.phase_frame==50 then g.color=9 elseif s.phase_frame==52 then
    elseif s.phase_frame==64 then emit(sink,2,g.x,g.y);s.circle_color=15;return else return end
    g.angle_delta=254;F.gather.add(gathers,g,bullets.scratch,true);g.angle_delta=2;F.gather.add(gathers,g,bullets.scratch,true)
end
function G.wave_step(m)
    local s=m.boss;if s.phase_frame==1 then s.vx=trunc(V.wrap(m.wave_target-s.x)/64)end;s.x=V.wrap(s.x+s.vx)
    m.wave_amplitude=(m.wave_amplitude+(s.phase_frame<=32 and 2 or -2))%256
    if s.phase_frame~=64 then return false end;m.wave_amplitude=0;return true
end
function G.wave_bounce(m)
    local s=m.boss;if s.phase_frame==1 then s.vx=s.x<3072 and 32 or -32 end
    if(s.vx<0 and s.x>=3088)or(s.vx>0 and s.x<=3072)then s.x=V.wrap(s.x+s.vx)end
    m.wave_amplitude=(m.wave_amplitude+(s.phase_frame<=64 and 1 or -1))%256
    if s.phase_frame~=128 then return false end;s.x,m.wave_amplitude=3072,0;return true
end
function G.phase_state(m,c,bullets,gathers,sink)
    local s=m.boss;G.gather_intro(m,bullets,gathers,sink)
    if s.phase_frame<8 then return 0 end;if s.phase_frame==8 then s.sprite=130;return 0 end;if s.sprite<32 then return 0 end
    if s.phase_frame<80 then if s.phase_frame==32 then emit(sink,0,0,0,8)end;s.sprite=c.frame%2==1 and 134 or 130;return 1 end
    if s.phase_frame==80 then s.sprite=132;return 2 end;if s.phase_frame<144 then return 3 end;s.sprite=132;return 4
end
function G.hit(m,c,sink)
    local s=m.boss
    if m.wave_amplitude==0 and(m.bomb_invincibility~=0 or s.sprite~=0)then
        local bomb=m.bomb_invincibility~=0;local rx,ry=bomb and 768 or s.hitbox_x,bomb and 768 or s.hitbox_y
        if not bomb then s.phase_frame=V.wrap(s.phase_frame+1)end;emit(sink,1,s.x,s.y,rx,ry)
        local damage=c.hit and c.hit(s.x,s.y,rx,ry)%65536 or 0;if damage~=0 then emit(sink,0,0,0,bomb and 10 or 4)end
        if not bomb then s.damage=damage%256;s.hp=V.wrap(s.hp-s.damage);return s.hp<=s.end_hp end
    end;s.phase_frame=V.wrap(s.phase_frame+1);return false
end
function G.pattern(m,attack,c,bullets,gathers,random,sink)
    local s,t,g=m.boss,bullets.scratch,gathers.scratch
    local function sound(id)emit(sink,0,0,0,id)end
    local function fire(special,fixed)B.add(bullets,t,c.bullets,random,special,fixed)end
    local function aimed()return V.angle(t.x,t.y,c.bullets.player_x,c.bullets.player_y)end
    local function finish()s.phase_frame,s.mode=0,255 end
    if attack==11 then
        if c.frame%8~=0 then return end;t.group,t.count,t.pattern,t.spawn_type,t.angle,t.speed=38,32,76,2,random:next16()%256,112;fire();return
    elseif attack==8 then
        s.sprite=128;if c.frame%8~=0 then return end;t.angle=random:next16()%256;t.x,t.y=V.wrap(random:next16()%1024+V.wrap(s.x-512)),V.wrap(random:next16()%512+V.wrap(s.y-416))
        t.group,t.count,t.spawn_type,t.pattern,t.speed=38,16,2,76,random:next16()%64+16;fire();sound(3);return
    elseif attack==9 then
        if c.frame%4~=0 then s.sprite=130;return end
        s.sprite=134;t.group,t.delta,t.count,t.speed,t.angle=45,9,8,56,c.frame*2%256;if c.frame%512>=256 then t.angle=(-t.angle)%256 end
        fire();t.angle=(t.angle+128)%256;fire();t.speed,t.spawn_type,t.delta,t.count,t.pattern=32,5,1,3,57
        t.y=V.wrap(random:next16()%512+V.wrap(s.y-416));t.x,t.angle=V.wrap(s.x+s.additional[15]*16),s.additional[14];fire()
        t.x,t.angle=V.wrap(s.x-s.additional[15]*16),(-s.additional[14])%256;fire();s.additional[15]=(s.additional[15]+16)%256;if s.additional[15]>176 then s.additional[15]=16 end
        s.additional[14]=(s.additional[14]+11)%256;sound(3);return
    elseif attack==10 then
        s.sprite=c.frame%2==1 and 134 or 130;if c.frame%4~=0 then return end
        t.spawn_type=random:next16()%2;t.x,t.y=V.wrap(random:next16()%1024+V.wrap(s.x-512)),V.wrap(random:next16()%512+V.wrap(s.y-416))
        t.group,t.count,t.angle,t.speed=38,32,random:next16()%256,100;fire();sound(3);return
    end
    if attack==7 and s.phase_frame==1 then local randomized=random:next16()%2;for i=0,15 do m.columns[i].x,m.columns[i].y=V.wrap(i*384+(randomized~=0 and random:next16()%192+96 or 192)),0 end end
    local step=G.phase_state(m,c,bullets,gathers,sink)
    if attack==0 then
        if step==2 then t.spawn_type,t.pattern,t.speed,t.group,t.count,t.angle=5,62,70,38,90,random:next16()%256;fire();sound(9)elseif step==4 then finish()end
    elseif attack==1 then
        if step==2 then t.group,t.delta,s.additional[15]=45,8,(aimed()-64)%256
        elseif step==3 and c.frame%2==0 then
            t.speed,t.count,t.angle=random:next16()%64+8,random:next16()%4+5,s.additional[15];fire();t.angle=(128-s.additional[15])%256;fire();s.additional[15]=(s.additional[15]+7)%256;sound(9)
        elseif step==4 then finish()end
    elseif attack==2 then
        if step==2 then t.special_motion,bullets.special_parameter=134,4
        elseif step==3 and c.frame%2==1 then
            t.group,t.spawn_type,t.pattern,t.speed=0,2,59,random:next16()%64+42;t.x,t.y=V.wrap(s.x-512+random:next16()%1024),V.wrap(s.y-512+random:next16()%512)
            t.angle=224;fire(true);t.speed,t.angle=random:next16()%64+42,160;fire(true);sound(9)
            if c.frame%16==1 then t.pattern,t.group,t.count,t.speed=76,44,32,80;fire()end
        elseif step==4 then finish()end
    elseif attack==3 then
        if step==2 then bullets.special_parameter=1;return end;if step==4 then finish();return end;if step~=3 then return end
        if c.frame%2==1 then
            t.special_motion,t.group,t.spawn_type,t.pattern,t.speed=129,0,2,58,random:next16()%64+16
            t.x,t.y=V.wrap(s.x-512+random:next16()%1024),V.wrap(s.y-416+random:next16()%512)
            t.speed,t.angle,bullets.special_angle=random:next16()%64+16,128,192;fire(true);t.angle,bullets.special_angle=0,64;fire(true);sound(9)
        end
        if c.frame%4==0 then
            g.ring_points,g.radius,g.color,t.spawn_type,g.y=8,1024,14,1,t.y;g.x=random:next16()%5120+512;t.group,t.count,t.speed=44,16,64;F.gather.add(gathers,g,t,false)
        end
    elseif attack==4 then
        if step==0 then t.pattern,t.group,t.special_motion,t.delta,t.angle,t.count=62,46,255,16,0,2
        elseif step==1 and s.phase_frame%16==8 then
            t.spawn_type,t.speed=4,16;for i=1,4 do fire(true,true);t.speed=(t.speed+20)%256 end;sound(15);t.count,t.delta=(t.count+2)%256,(t.delta-2)%256
        elseif step==2 then t.group,t.count,t.delta,t.speed,t.pattern,t.angle=48,8,10,32,57,0
        elseif step==3 and s.phase_frame%4==0 then t.spawn_type=4;fire();sound(15)elseif step==4 then finish()end
    elseif attack==5 then
        if step==2 then t.speed,t.group,t.count,t.delta,t.angle=80,45,1,6,aimed()
        elseif step==3 and c.frame%4==0 then fire();t.count=(t.count+1)%256;sound(9)elseif step==4 then finish()end
    elseif attack==6 then
        if step==2 then t.pattern,t.group,t.count,t.delta,t.angle,t.speed=76,45,5,11,0,90
        elseif step==3 and c.frame%2==0 then t.spawn_type=2;fire();t.angle=(128-t.angle)%256;fire();t.angle=(120-t.angle)%256;sound(3)elseif step==4 then finish()end
    elseif attack==7 then
        if step==1 then
            t.spawn_type,t.group,t.count,t.delta,t.angle,t.pattern,t.speed=2,45,5,24,192,52,127;B.tune(t,c.bullets.rank,c.bullets.performance);fire();sound(3);s.additional[15]=(aimed()-48)%256
        elseif step==2 then local beam=m.lasers.scratch;beam.x,beam.y,beam.maximum_radius,beam.radius_speed,beam.line_frames,beam.static_frames,beam.outline=t.x,s.y,64,6,32,48,8;L.add(m.lasers,sound)
        elseif step==3 and c.frame%4==0 then
            if c.frame%8==0 then t.spawn_type,t.angle,t.group,t.count,t.speed,t.delta=1,s.additional[15],47,12,32,8;s.additional[15]=(s.additional[15]+12)%256;fire()end
            t.speed,t.angle,t.pattern,t.spawn_type,t.y,t.group=128,64,52,2,0,0;for i=0,15 do t.x=m.columns[i].x;fire(false,true)end;sound(3)
        elseif step==4 then finish()end
    end
end
function G.update(m,c,bullets,gathers,random,sink)
    local s,t=m.boss,bullets.scratch;local function sound(id)emit(sink,0,0,0,id)end
    local function small(kind)C.start_explosion(s.small[s.small[0].alive~=0 and 1 or 0],s.x,s.y,kind);sound(15)end
    local function bonus(units)
        s.point_times_two=0;s.score_delta=(s.score_delta+(units*1280)%65536)%4294967296;local x,y=V.wrap(s.x-1024),V.wrap(s.y-1024)
        for i=1,units do local px,py=V.wrap(x+random:next16()%2048),V.wrap(y+random:next16()%2048);emit(sink,3,math.max(0,math.min(px,6144)),py,1280)end;s.timed_out=0
    end
    local function next_phase(kind,threshold)
        small(kind)
        if s.timed_out==0 then
            B.clear(bullets);local x,y=V.wrap(s.x-1024),V.wrap(s.y-1024);for i=0,4 do local px,py=V.wrap(x+random:next16()%2048),V.wrap(y+random:next16()%2048);emit(sink,4,px,py,c.power>=128 and 1 or(c.power<=123 and i==2 and 3 or 0))end
        end;s.timed_out,s.phase,s.phase_frame,s.mode,s.patterns_or_bonus=1,(s.phase+1)%256,0,0,0;s.hp,s.end_hp=s.end_hp,V.wrap(threshold)
    end
    local function attack(a)G.pattern(m,a,c,bullets,gathers,random,sink)end
    local function hit()return G.hit(m,c,sink)end
    local function tail()if m.wave_amplitude==0 then s.homing_x,s.homing_y=s.x,s.y end;L.update(m.lasers,c.bullets.player_x,c.bullets.player_y,sound);emit(sink,5,0,0,s.hp,18700)end
    if c.bombing then m.bomb_invincibility=32 end;if m.bomb_invincibility~=0 then m.bomb_invincibility=(m.bomb_invincibility-1)%256 end
    t.x,t.y,t.spawn_type=V.wrap(s.x-208),V.wrap(s.y-768),1
    if s.phase==0 then
        hit();s.hp=18700;if s.phase_frame<=128 then tail();return end;s.end_hp,s.phase,s.phase_frame=14700,(s.phase+1)%256,0;sound(13);s.tile_column,s.background=15,4
    elseif s.phase==1 then hit();if s.phase_frame<64 then tail();return end;s.phase,s.mode,s.patterns_or_bonus,s.phase_frame,s.vx=(s.phase+1)%256,0,0,0,0
    elseif s.phase>=2 and s.phase<=5 then
        local phase=s.phase
        if s.mode==0 then attack(({[2]=0,[3]=2,[4]=4,[5]=6})[phase])elseif s.mode==1 then attack(({[2]=1,[3]=3,[4]=5,[5]=7})[phase])
        elseif s.mode==255 then
            if s.phase_frame==1 then m.wave_target=s.patterns_or_bonus%2==1 and math.max(512,math.min(c.bullets.player_x,5632))or V.wrap(random:next16()%4096+1024)end
            if G.wave_step(m)then
                if phase==2 then s.patterns_or_bonus=(s.patterns_or_bonus+1)%256 end;s.mode=s.patterns_or_bonus%2
                if phase~=2 then s.patterns_or_bonus=(s.patterns_or_bonus+1)%256 end;s.phase_frame=0
            end
        end
        if s.patterns_or_bonus>=18 and s.mode~=255 then attack(11)end
        if s.patterns_or_bonus<22 then if not hit()then tail();return end;bonus(100)end
        next_phase(phase==2 and 0 or 3,({[2]=12700,[3]=8900,[4]=5500,[5]=3000})[phase]);s.mode,m.wave_target=255,3072
    elseif s.phase==6 then hit();if G.wave_bounce(m)then s.phase,s.phase_frame=(s.phase+1)%256,32 end
    elseif s.phase==7 then
        attack(8);if s.phase_frame<1500 then if not hit()then tail();return end;bonus(100)end;next_phase(4,0);s.mode,m.wave_target,s.additional[15]=255,3072,16
    elseif s.phase==8 then
        attack(s.phase_frame<=3000 and 9 or 10);if not hit()and s.phase_frame<5000 then tail();return end
        small(1);s.phase=(s.phase+1)%256;s.patterns_or_bonus=s.phase_frame<5000 and 1 or 0;s.phase_frame,s.mode,s.palette_tone,s.palette_changed=0,0,100,1
    elseif s.phase==9 then
        s.phase_frame=V.wrap(s.phase_frame+1);if s.phase_frame==16 then small(4)end
        if s.phase_frame==32 then
            C.start_explosion(s.big,s.x,s.y,3);sound(15);s.phase=254;bullets.zap_frame=s.patterns_or_bonus;if s.patterns_or_bonus~=0 then bonus(200)end
            s.sprite,s.phase_frame=4,0;sound(12);s.palette_changed,s.invincibility=1,255
        end
    elseif s.phase==254 then C.update_defeat(s,c,sink);return
    else error('幻月阶段需要Extra后对话所有者：'..tostring(s.phase))end;tail()
end
function G.prepare_render(m,frame,amplitude_adjacent)
    local s=m.boss;local out={};local x=math.floor(s.x/16);local top,left=math.floor(s.y/16)-32,x-16
    local function draw(kind,px,py,value,color,ex,ey,mode,wavelength,amplitude,phase)
        out[#out+1]={kind=kind,x=V.wrap(px or 0),y=V.wrap(py or 0),value=(value or 0)%65536,color=(color or 0)%65536,end_x=V.wrap(ex or 0),end_y=V.wrap(ey or 0),mode=(mode or 0)%65536,wavelength=V.wrap(wavelength or 0),amplitude=(amplitude or 0)%65536,phase=(phase or 0)%65536}
    end
    local function body(kind)draw(kind,left,top,s.sprite);draw(kind,left+48,top,s.sprite+1)end
    if s.sprite~=0 then
        if s.phase<254 then
            if m.wave_amplitude~=0 then
                local amplitude=m.wave_amplitude+(amplitude_adjacent or 0)*256
                draw(11,left,top,s.sprite,0,0,0,0,80-m.wave_amplitude,amplitude,s.angle)
                draw(11,left+48,top,s.sprite+1,0,0,0,0,80-m.wave_amplitude,amplitude,s.angle);s.angle=(s.angle+4)%256
            elseif s.damage==0 then
                body(0)
                if m.bomb_invincibility~=0 and(m.bomb_invincibility>=32 or m.bomb_invincibility%2==1)then draw(0,x-15,top,136);draw(0,x+33,top,137)end
            else m.flash=(m.flash+1)%256;body(m.flash%2==1 and 0 or 1);s.damage=0 end
        elseif s.phase==254 then draw(10,left,top,s.sprite,0,0,0,3)end
    end
    s.draws={};C.prepare_explosions(s);for _,d in ipairs(s.draws)do draw(d.kind,d.left,d.top,d.pattern_or_radius,d.color)end
    local color=0
    for _,d in ipairs(L.draws(m.lasers))do
        if d.kind==1 then color=d.color;draw(5,0,0,0,color,0,0,d.mode)
        elseif d.kind==2 then draw(8,d.x,d.y,0,color,0,d.end_y)
        elseif d.kind==3 then draw(6,d.x,d.y,d.radius,color)
        elseif d.kind==4 then draw(7,d.x,d.y,0,color,d.end_x,d.end_y)
        else draw(9)end
    end
    if s.phase==5 and s.mode==1 and s.phase_frame>=32 and s.phase_frame<96 then
        color=frame%2==1 and 9 or 15;draw(5,0,0,0,color,0,0,192)
        for i=0,15 do draw(8,trunc(m.columns[i].x/16)+32,16,0,color,0,383)end
    end
    m.draws=out;return out
end
return G
