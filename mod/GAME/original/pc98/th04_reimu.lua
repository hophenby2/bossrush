-- TH04 port64/reimu.cpp、reimu_render.cpp，N0zoM1z0 MIT：四面灵梦与32槽阴阳玉。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local C=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local R={}
local function signed(n)n=n%256;return n<128 and n or n-256 end
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
local function orb()return{flag=0,angle=0,x=0,y=0,ox=0,oy=0,vx=0,vy=0,spin_time=0,distance=0,unknown=0,padding={[0]=0,0,0,0},move_speed=0,angle_speed=0}end
function R.new(rank,previous)
    local s=previous and C.copy(previous)or C.snapshot();s.phase,s.mode,s.patterns_or_bonus,s.phase_frame,s.damage,s.vx,s.vy=0,0,0,0,0,0,0
    s.small[0].alive,s.small[1].alive,s.timed_out=0,0,1;s.x,s.y,s.px,s.py,s.sprite,s.hitbox_x,s.hitbox_y=3072,1024,3072,1024,128,384,384
    local params=({{4,16,1,23,8,18,6},{6,12,2,23,9,16,8},{8,8,3,24,9,14,9},{12,6,4,24,10,10,10}})[(rank<4 and rank or 1)+1]
    for i=0,6 do s.additional[i]=params[i+1]end
    local m={boss=s,scratch=orb(),orbs={},angle_delta=0,pulse_direction=0,orb_pattern=0,trail_visible=0,pattern8_angle=0,player_hit=0}
    for i=0,31 do m.orbs[i]=orb()end;return m
end
function R.add_moving(m)
    local t=m.scratch;for i=0,31 do local q=m.orbs[i];if q.flag==0 then
        q.flag,q.x,q.y,q.ox,q.oy,q.unknown,q.move_speed,q.angle,q.distance=2,t.x,t.y,t.ox,t.oy,t.unknown,t.move_speed,t.angle,0
        q.vx,q.vy=V.polar(t.angle,t.move_speed);return
    end end
end
function R.add_spinning(m,offset,count)
    local t,spawned=m.scratch,0;for i=0,31 do local q=m.orbs[i];if q.flag==0 then
        q.flag,q.spin_time,q.x,q.y,q.ox,q.oy,q.unknown,q.move_speed=1,t.spin_time,t.x,t.y,t.ox,t.oy,t.unknown,t.move_speed
        assert(count~=0,'灵梦旋转阴阳玉除数为零');q.angle=(trunc(spawned*256/count)+offset)%256;q.distance,q.angle_speed=0,t.angle_speed
        spawned=spawned+1;if spawned>=count then return end
    end end
end
function R.update_orbs(m,c,sink)
    for i=0,31 do local q=m.orbs[i];if q.flag~=0 then
        if q.flag==1 then
            local dx,dy=V.polar(q.angle,q.distance);q.x,q.y=V.wrap(q.ox+dx),V.wrap(q.oy+dy)
            if q.distance<1024 then q.distance=V.wrap(q.distance+64)end
            q.spin_time,q.angle=(q.spin_time-1)%65536,(q.angle+q.angle_speed)%256
            if q.spin_time==0 then q.angle=(q.angle+(q.angle_speed>=0 and 64 or -64))%256;q.vx,q.vy=V.polar(q.angle,q.move_speed);q.flag=(q.flag+1)%256 end
        elseif q.flag==2 then
            q.spin_time=(q.spin_time+1)%65536;q.x=V.wrap(q.x+q.vx);if q.x<0 or q.x>6144 then q.vx=V.wrap(-q.vx)end
            q.y=V.wrap(q.y+q.vy);if q.y>=5888 then q.flag=0 end;q.vy=V.wrap(q.vy+1)
        end
        C.emit(sink,1,q.x,q.y,192,192);if c.orb_hit then c.orb_hit(q.x,q.y,192,192)end
        local left,top=V.wrap(q.x-192),V.wrap(q.y-192)
        if(c.bullets.player_x-left)%65536<384 and(c.bullets.player_y-top)%65536<384 then m.player_hit=1 end
    end end
end
function R.pulse(m)
    local s=m.boss;if m.pulse_direction==0 then s.palette_zero[1]=(s.palette_zero[1]+1)%256;if s.palette_zero[1]>=240 then m.pulse_direction=1 end
    else s.palette_zero[1]=(s.palette_zero[1]-1)%256;if s.palette_zero[1]<=64 then m.pulse_direction=0 end end;s.palette_changed=1
end
function R.update(m,c,bullets,gathers,sparks,random,sink)
    local s,t,g,o=m.boss,bullets.scratch,gathers.scratch,m.scratch
    local function emit(kind,x,y,value,count)C.emit(sink,kind,x,y,value,count)end
    local function sound(id)emit(0,0,0,id)end
    local function increment()s.phase_frame=V.wrap(s.phase_frame+1)end
    local function hit(se)emit(1,s.x,s.y,s.hitbox_x,s.hitbox_y);local damage=c.hit and c.hit(s.x,s.y,s.hitbox_x,s.hitbox_y)%65536 or 0;if damage~=0 then sound(se)end;return damage end
    local function invulnerable()increment();hit(10)end
    local function hit_phase()increment();s.damage=hit(4)%256;s.hp=V.wrap(s.hp-s.damage);return s.hp<=s.end_hp end
    local function tune()B.tune(t,c.bullets.rank,c.bullets.performance)end
    local function fire(special,fixed)B.add(bullets,t,c.bullets,random,special,fixed)end
    local function small(kind)C.start_explosion(s.small[s.small[0].alive~=0 and 1 or 0],s.x,s.y,kind);sound(15)end
    local function bonus(units)
        s.point_times_two=0;s.score_delta=(s.score_delta+(units*1280)%65536)%4294967296;local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024)
        for i=1,units do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048);emit(3,math.max(0,math.min(x,6144)),y,1280)end;s.timed_out=0
    end
    local function phase_next(kind,next_hp)
        if kind~=-1 then
            small(kind);if s.timed_out==0 then
                B.clear(bullets);local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024)
                for i=0,4 do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048);emit(4,x,y,c.power>=128 and 1 or(c.power<=123 and i==2 and 3 or 0))end
            end
        end
        s.timed_out,s.phase,s.phase_frame,s.mode,s.patterns_or_bonus=1,(s.phase+1)%256,0,0,0;s.hp,s.end_hp=s.end_hp,V.wrap(next_hp)
    end
    local function gather()
        local frame=s.phase_frame
        if frame==14 then
            g.x,g.y,g.ring_points,g.radius,g.color=V.wrap(s.x+64),V.wrap(s.y-448),16,4096,9;F.gather.add(gathers,g,t,true);s.sprite=129;sound(8);s.circle_color=15
        elseif frame==16 then g.color=8;F.gather.add(gathers,g,t,true)
        elseif frame==18 then F.gather.add(gathers,g,t,true)
        elseif frame==22 then s.sprite=130 elseif frame==26 then s.sprite=131
        elseif frame==30 then s.sprite=132;emit(2,g.x,g.y)
        elseif frame==34 then s.sprite=133 elseif frame==38 then s.sprite=134 elseif frame==42 then s.sprite=135
        elseif frame==46 then s.sprite=129;sound(3);return 2 end;return frame<46 and 0 or 1
    end
    local function end_pattern()s.sprite,s.phase_frame,s.mode=128,0,255 end
    local function random_origin()t.x,t.y=V.wrap(s.x-512+random:next16()%1024),V.wrap(s.y-512+random:next16()%1024)end
    local function move(reverse)
        local pattern=s.patterns_or_bonus%3
        if s.phase_frame==1 then
            m.trail_visible=1;s.vx,s.vy=pattern==1 and 64 or -64,pattern==0 and 16 or(pattern==1 and 0 or -16)
            if reverse then s.vx,s.vy=V.wrap(-s.vx),V.wrap(-s.vy)end
        end;C.move(s)
        if s.phase_frame==(pattern==1 and 64 or 32)then s.patterns_or_bonus=(s.patterns_or_bonus+1)%256;s.mode,s.phase_frame,m.trail_visible=s.patterns_or_bonus%2,0,0 end
    end
    local function pellet_cloud()
        if gather()~=1 then return end
        if s.phase_frame%4==0 then
            t.spawn_type,t.speed,t.angle,t.group,t.count,t.delta=1,128,(random:next16()%8-68)%256,45,s.additional[3],s.additional[4];fire(false,true)
            if s.phase_frame%16==0 then random_origin();t.group,t.count,t.delta,t.spawn_type,t.speed,t.angle,t.pattern=48,(c.bullets.rank+3)%256,16,4,32,0,61;fire();sound(3)end
        end;if s.phase_frame>=192 then end_pattern()end
    end
    local function toward_center()s.vx,s.vy=s.x<3072 and 32 or(s.x>3072 and -32 or 0),s.y<1536 and 16 or(s.y>1536 and -16 or 0);C.move(s)end
    local function finish()s.homing_x,s.homing_y=s.x,s.y;R.update_orbs(m,c,sink);emit(5,0,0,s.hp,9100)end
    t.x,t.y=V.wrap(s.x+64),V.wrap(s.y-448)
    if s.phase==0 then
        if s.phase_frame==0 then m.trail_visible=0 end;invulnerable()
        if s.phase_frame>96 then s.phase,s.palette_zero,s.palette_changed,s.phase_frame=(s.phase+1)%256,{128,0,224},1,0;sound(13);s.background,s.tile_column=4,15 end
    elseif s.phase==1 then R.pulse(m);increment();invulnerable();if s.phase_frame>=128 then s.vx,s.end_hp=0,9100;phase_next(-1,7900)end
    elseif s.phase==2 then
        if s.mode==0 then
            local state=gather()
            if state==2 then
                t.spawn_type,t.pattern,t.speed,s.angle,t.group,t.count,t.delta=2,92,96,V.angle(s.x,s.y,c.bullets.player_x,c.bullets.player_y),45,6,s.additional[5];tune();m.angle_delta=c.bullets.player_x<3072 and -2 or 2
            end
            if state==1 then if s.phase_frame%4==0 then t.angle=s.angle;fire();sound(3);if s.phase_frame>=64 then s.angle=(s.angle+m.angle_delta)%256 end end;if s.phase_frame>=112 then end_pattern()end end
        elseif s.mode==1 then
            local state=gather()
            if state==2 then t.spawn_type,t.pattern,t.speed,t.angle,t.special_motion,bullets.special_parameter,t.group,t.count,t.delta=4,57,85,0,128,s.additional[2],46,9,6;tune();fire(true,true)end
            if state==1 and s.phase_frame>=128 then end_pattern()end
        elseif s.mode==255 then move(false)end;R.pulse(m)
        if s.patterns_or_bonus<9 then if not hit_phase()then finish();return end;bonus(10)end;phase_next(0,6300);s.sprite,m.trail_visible=129,0
    elseif s.phase==3 or s.phase==7 or s.phase==10 then
        local phase=s.phase;toward_center()
        if phase==10 then s.palette_zero[1],s.palette_zero[3],s.palette_changed=(s.palette_zero[1]+3)%256,(s.palette_zero[3]-2)%256,1 else R.pulse(m)end;hit_phase()
        if s.phase_frame>=64 then
            s.phase,s.phase_frame,s.patterns_or_bonus,s.mode,s.sprite,o.angle_speed=(s.phase+1)%256,0,0,0,129,phase==7 and 18 or 4
            if phase==3 then m.orb_pattern,s.additional[10]=140,0 elseif phase==7 then m.orb_pattern=144 end
        end
    elseif s.phase==4 then
        if s.mode<=2 then
            if s.phase_frame==32 then s.sprite,o.spin_time,o.move_speed,o.ox,o.oy=136,64,56,s.x,s.y;R.add_spinning(m,random:next16()%256,s.additional[0]);sound(8)end
            if s.phase_frame>=96 then s.phase_frame,s.mode,o.angle_speed=0,255,signed(-o.angle_speed)end
        elseif s.mode==3 then
            if gather()==1 then
                if s.phase_frame%32==0 then
                    random_origin();t.angle=random:next16()%256;t.spawn_type,t.pattern,t.speed,t.angle,t.special_motion,bullets.special_parameter,t.group,t.count=5,57,16,0,130,1,38,16;tune();fire(true,true);sound(3)
                end
                if s.phase_frame%32==16 then
                    random_origin();t.angle=random:next16()%256;t.spawn_type,t.speed,t.group,t.count,t.delta=1,24,47,4,8;tune();t.angle=random:next16()%256
                    for i=1,12 do fire();t.angle=(t.angle+21)%256 end;sound(3)
                end;if s.phase_frame>=288 then end_pattern()end
            end
        elseif s.mode==255 then
            s.patterns_or_bonus=(s.patterns_or_bonus+1)%256;s.additional[10]=s.additional[10]<=2 and(random:next16()%2~=0 and(s.additional[10]+1)%256 or 3)or 0;s.mode,s.phase_frame=s.additional[10],0
        end;R.pulse(m)
        if s.patterns_or_bonus<18 then if not hit_phase()then finish();return end;bonus(10)end;phase_next(1,4500);s.vx=0
    elseif s.phase==5 then
        s.vy=s.y<2048 and 16 or(s.y>2048 and -16 or 0);C.move(s);R.pulse(m);hit_phase()
        if s.phase_frame>=64 then s.phase,s.phase_frame,s.patterns_or_bonus,s.mode,s.sprite,o.angle_speed=(s.phase+1)%256,0,0,0,129,4 end
    elseif s.phase==6 then
        if s.mode==0 then pellet_cloud()
        elseif s.mode==1 then
            local state=gather()
            if state==2 then t.spawn_type,t.speed,t.angle,t.group,t.count=1,54,V.angle(s.x,s.y,c.bullets.player_x,c.bullets.player_y),28,3;tune()end
            if state==1 then
                if s.phase_frame<96 then if s.phase_frame%2==0 then fire();sound(3)end
                elseif s.phase_frame<=128 then if s.phase_frame%16==0 then t.spawn_type,t.pattern,t.group,t.count,t.angle,t.speed,t.special_motion,bullets.special_parameter=5,57,38,32,random:next16()%256,48,130,1;tune();fire(true);sound(15)end
                else end_pattern()end
            end
        elseif s.mode==255 then move(true)end;R.pulse(m)
        if s.patterns_or_bonus<11 then if not hit_phase()then finish();return end;bonus(10)end;phase_next(2,2700);s.sprite,m.trail_visible=129,0
    elseif s.phase==8 then
        if s.mode==0 then
            if s.phase_frame==32 then s.sprite,o.angle,o.move_speed,o.x,o.y=136,0,56,s.x,s.y;sound(8)end
            if s.phase_frame>=32 then assert(s.additional[1]~=0,'灵梦阴阳玉流周期除数为零');if s.phase_frame%s.additional[1]==0 then o.angle=(o.angle-o.angle_speed)%256;R.add_moving(m)end end
            if s.phase_frame>=180 then s.phase_frame,s.mode,o.angle_speed=0,255,signed(-o.angle_speed)end
        elseif s.mode==1 then
            local state=gather()
            if state==2 then t.spawn_type,t.pattern,t.angle,t.special_motion,t.delta,m.pattern8_angle=4,57,192,255,8,m.pattern8_angle~=120 and 120 or 136 end
            if state==1 then
                if s.phase_frame%4==0 then
                    t.speed,t.group,t.count=random:next16()%32+16,45,random:next16()%4+2;tune();random_origin();t.angle=(t.angle+m.pattern8_angle)%256;fire(true);t.angle=(t.angle+128)%256;fire(true);sound(3)
                end;if s.phase_frame>=224 then end_pattern()end
            end
        elseif s.mode==255 then s.patterns_or_bonus=(s.patterns_or_bonus+1)%256;s.mode,s.phase_frame=s.patterns_or_bonus%2,0 end;R.pulse(m)
        if s.patterns_or_bonus<10 then if not hit_phase()then finish();return end;bonus(10)end;phase_next(3,900);s.vx,o.angle_speed=0,3
    elseif s.phase==9 then
        if s.mode==0 then pellet_cloud()
        elseif s.mode==1 then
            local state=gather()
            if state==2 then t.spawn_type,t.group,t.count,t.delta,t.special_motion,t.angle,t.pattern=4,48,s.additional[6],12,255,0,57 end
            if state==1 then
                if s.phase_frame%32==16 then t.angle=32;for i=1,5 do fire(true,true);t.angle=(t.angle-16)%256 end;sound(15)end
                if s.phase_frame>=128 then end_pattern()end
            end
        elseif s.mode==255 then move(false)end;R.pulse(m)
        if s.patterns_or_bonus<12 then if not hit_phase()then finish();return end;bonus(10)end;phase_next(4,0);s.vx,o.angle_speed,s.palette_zero[1]=0,3,60
    elseif s.phase==11 then
        t.x,t.y=s.x,s.y
        if s.phase_frame==32 then s.sprite,s.angle,t.spawn_type,t.pattern,t.angle,t.special_motion,t.delta=136,0,4,57,192,255,8 end
        if s.phase_frame>=32 and s.phase_frame%16==0 then
            random_origin();t.angle=random:next16()%256;t.spawn_type,t.speed,t.group,t.count,t.delta=1,24,47,4,10;tune();t.angle=random:next16()%256
            for i=1,8 do fire();t.angle=(t.angle+32)%256 end;sound(3)
        end
        if hit_phase()or s.phase_frame>=1000 then small(3);s.phase=(s.phase+1)%256;s.patterns_or_bonus=s.phase_frame<1000 and 1 or 0;s.phase_frame=0 end
    elseif s.phase==12 then
        increment();if s.phase_frame==16 then small(4)end
        if s.phase_frame==32 then
            C.start_explosion(s.big,s.x,s.y,2);sound(15);s.phase=254;bullets.zap_frame=s.patterns_or_bonus;if s.patterns_or_bonus~=0 then bonus(40)end
            s.sprite,s.phase_frame=4,0;sound(12);s.palette_zero[1],s.palette_zero[3],s.palette_changed,s.invincibility=0,0,1,255
        end
    else C.update_defeat(s,c,sink);return end;finish()
end
function R.prepare_render(m,frame)
    local s=m.boss;s.draws={};local left,top=math.floor(s.x/16),math.floor(s.y/16)-16
    if s.phase<254 then
        if m.trail_visible~=0 then C.draw(s,6,math.floor(s.px/16),math.floor(s.py/16)-16,s.sprite,9)end
        C.draw(s,s.damage~=0 and 1 or 0,left,top,s.sprite==136 and 136+math.floor(frame%16/4)or s.sprite);if s.damage~=0 then s.damage=0 end
        for i=0,31 do local q=m.orbs[i];if q.flag~=0 and q.y> -256 then C.draw(s,7,math.floor(q.x/16)+16,math.floor(q.y/16),m.orb_pattern+math.floor((frame+i)%8/2))end end
    elseif s.phase==254 then C.draw(s,2,left,top,s.sprite)end;C.prepare_explosions(s)
end
function R.backdrop(phase,clock)
    if phase==0 then return clock>2 and 1 or 0,0
    elseif phase==1 then local cel=trunc(clock/8)%256;return cel<8 and 2 or 3,cel
    elseif phase<254 then return 4,0 elseif phase==255 and clock>2 then return 1,0 end;return 0,0
end
return R
