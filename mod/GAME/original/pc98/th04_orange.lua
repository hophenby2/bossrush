-- TH04 port64/orange.cpp、orange_render.cpp，N0zoM1z0 MIT：一面Orange完整状态机。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local C=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local O={}
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
function O.new()return C.snapshot(3072,640)end
function O.update(s,c,bullets,gathers,sparks,random,sink)
    local t,g=bullets.scratch,gathers.scratch
    local function emit(kind,x,y,value,count)C.emit(sink,kind,x,y,value,count)end
    local function sound(id)emit(0,0,0,id)end
    local function gather_only()F.gather.add(gathers,g,t,true)end
    local function circle(x,y)emit(2,x,y);s.circle_color=15 end
    local function fire(special,fixed)
        B.add(bullets,t,c.bullets,random,special,fixed,function(kind,x,y,value,count,saved)
            if kind=='gather'then F.gather.request(gathers,kind,saved)end
        end)
    end
    local function tune()B.tune(t,c.bullets.rank,c.bullets.performance)end
    local function small(kind)C.start_explosion(s.small[s.small[0].alive~=0 and 1 or 0],s.x,s.y,kind);sound(15)end
    local function hit(rx,ry,se)
        emit(1,s.x,s.y,rx,ry);local damage=c.hit and c.hit(s.x,s.y,rx,ry)or 0;if damage~=0 then sound(se)end;return damage%65536
    end
    local function increment()s.phase_frame=V.wrap(s.phase_frame+1)end
    local function hit_phase()increment();s.damage=hit(s.hitbox_x,s.hitbox_y,4)%256;s.hp=V.wrap(s.hp-s.damage);return s.hp<=s.end_hp end
    local function bonus(units)
        s.point_times_two=0;s.score_delta=(s.score_delta+(units*1280)%65536)%4294967296
        local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024)
        for i=1,units do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048);emit(3,math.max(0,math.min(x,6144)),y,1280)end
        s.timed_out=0
    end
    local function next_phase(end_hp)
        small(1)
        if s.timed_out==0 then
            B.clear(bullets);local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024)
            for i=0,4 do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048)
                emit(4,x,y,c.power>=128 and 1 or(c.power<=123 and i==2 and 3 or 0))
            end
        end
        s.timed_out,s.phase,s.phase_frame,s.mode,s.patterns_or_bonus=1,(s.phase+1)%256,0,0,0;s.hp,s.end_hp=s.end_hp,end_hp
    end
    local function seek_center()
        if s.x<3056 then s.vx=24 elseif s.x>3088 then s.vx=-24 end
        if s.y<1264 then s.vy=12 elseif s.y>1296 then s.vy=-12 end;C.move(s)
    end
    local function phase_entry()
        local relative=V.wrap(s.phase_frame-70)
        if relative==0 then g.color=7;gather_only()elseif relative==2 then g.color=6;gather_only()elseif relative==4 then gather_only()end
        if s.phase_frame<16 then return 1 end
        if s.phase_frame==16 then
            local x,y=random:next16()%5120+512,random:next16()%1536+1024
            s.vx,s.vy=trunc(V.wrap(x-s.x)/64),trunc(V.wrap(y-s.y)/64);g.radius,g.ring_points=1536,8
        end
        if s.phase_frame<70 then C.move(s);return 0 end
        if s.phase_frame==70 then circle(s.x,s.y);return 0 end;return s.phase_frame<86 and 1 or 2
    end
    g.x,g.y=s.x,s.y
    if s.phase==0 then
        if s.phase_frame==0 then s.hp,s.end_hp=3050,1950;s.palette_zero={0,0,96};s.palette_changed=1 end
        increment()
        if s.phase_frame==192 then
            s.sprite=(s.sprite+2)%256;sound(8);g.x,g.y=V.wrap(s.x+128),V.wrap(s.y-640)
            g.radius,g.ring_points,g.angle_delta,g.color=5120,32,3,7
        elseif s.phase_frame>320 then
            if s.phase_frame==336 then g.color=6 end;if s.phase_frame%8==0 then gather_only()end
            if s.phase_frame>=352 then
                s.phase,s.phase_frame=(s.phase+1)%256,0;sound(13);s.additional[15],s.additional[14]=0,255;s.background,s.tile_column=1,0
            end
        end;hit(256,256,10)
    elseif s.phase==1 then
        increment()
        if s.phase_frame>=32 then
            g.radius,g.angle_delta,g.ring_points=1024,2,8;s.phase,s.phase_frame,s.mode,s.sprite=2,0,0,(s.sprite+2)%256
            t.spawn_type,t.x,t.y,t.group,t.count,t.speed,t.angle=1,s.x,s.y,38,16,64,0;tune()
            for i=1,3 do fire();t.speed=(t.speed-16)%256 end;sound(6)
        end;hit(256,256,10)
    elseif s.phase==2 then
        local timed_out=false
        if s.mode==0 then
            s.phase_frame=0;repeat s.mode=random:next16()%4+1 until s.additional[14]~=s.mode
            s.additional[14]=s.mode;s.additional[15]=(s.additional[15]+1)%256;timed_out=s.additional[15]>=16
        elseif s.mode<=4 and phase_entry()==2 then
            if s.mode==1 then
                if s.phase_frame==86 then local reverse=random:next16()%2~=0;s.angle,s.patterns_or_bonus=reverse and 128 or 0,reverse and 245 or 11 end
                if c.frame%2==0 then
                    t.spawn_type,t.x,t.y,t.group,t.count,t.angle,t.speed=1,s.x,s.y,38,2,s.angle,30;fire()
                    t.angle,t.speed=(t.angle+5)%256,20;fire();s.angle=(s.angle+s.patterns_or_bonus)%256;sound(9)
                end
            elseif s.mode==2 then
                if s.phase_frame==86 then s.angle=V.angle(s.x,s.y,c.bullets.player_x,c.bullets.player_y);t.speed=16 end
                if c.frame%4==0 then
                    t.spawn_type,t.pattern,t.x,t.y,t.group,t.count,t.delta,t.special_motion=4,52,s.x,s.y,45,3,12,255
                    t.angle=(s.angle-32)%256;tune();fire(true);t.angle=(t.angle+64)%256;fire(true);sound(3);t.speed=(t.speed+6)%256
                end
            elseif s.mode==3 then
                if c.frame%8==0 then t.spawn_type,t.pattern,t.x,t.y,t.group,t.count,t.speed,t.angle=2,52,s.x,s.y,44,16,32,0;tune();fire();sound(9)end
            elseif c.frame%8==0 then
                t.spawn_type,t.x,t.y,t.group,t.count,t.speed,t.angle=1,V.wrap(s.x-512),s.y,38,8,30,(t.angle+8)%256
                tune();fire();t.x=V.wrap(t.x+1024);fire();sound(9)
            end
            if s.phase_frame>=118 then s.mode=0 end
        end
        if not timed_out then if not hit_phase()then s.homing_x,s.homing_y=s.x,s.y;emit(5,0,0,s.hp,3050);return end;bonus(5)end
        next_phase(450);s.palette_zero[1],s.palette_zero[3],s.palette_changed=112,112,1
    elseif s.phase==3 then
        if s.mode==0 then if s.phase_frame>128 then s.phase_frame,s.mode=0,1 end
        elseif s.mode==1 then
            if s.phase_frame==1 then s.vx=s.x<3072 and 16 or -16;s.angle=0 end
            local _,vy=V.polar(s.angle,16);s.vy=vy
            if s.y>=1536 then s.vy=-16 end;if s.y<=768 then s.vy=16 end
            s.angle=(s.angle+2)%256;C.move(s);if s.x<=512 or s.x>=5632 then s.vx=V.wrap(-s.vx)end
            if c.frame%4==0 and not(c.bullets.rank==0 and c.frame%8==0)then
                t.pattern,t.x,t.y,t.group,t.count,t.speed=52,V.wrap(s.x-512),s.y,27,s.hp<=700 and(c.bullets.rank<3 and 2 or 4)or 1,32
                t.spawn_type=random:next16()%2==0 and 1 or 4;t.angle=random:next16()%256;tune();fire();t.x=V.wrap(t.x+1024)
                t.spawn_type=random:next16()%2==0 and 1 or 4;t.angle=random:next16()%256;fire()
            end
        end
        if s.phase_frame<=1500 then if not hit_phase()then s.homing_x,s.homing_y=s.x,s.y;emit(5,0,0,s.hp,3050);return end;bonus(5)end
        next_phase(0);s.sprite=(s.sprite+4)%256;s.palette_zero[1],s.palette_zero[3],s.palette_changed=144,32,1;g.color=9
    elseif s.phase==4 then
        t.x,t.y=V.wrap(s.x+128),V.wrap(s.y-256)
        if s.mode==0 then
            if s.phase_frame==96 then g.x,g.y=t.x,t.y;gather_only()end;if s.phase_frame==112 then circle(t.x,t.y)end
            if s.phase_frame>128 then s.phase_frame,s.mode=0,1 end;seek_center()
        elseif s.mode==1 then
            local frame=s.phase_frame
            if frame==96 or frame==160 or frame==224 or frame==288 then g.x,g.y=t.x,t.y;gather_only()end
            if frame==112 or frame==160 or frame==240 or frame==304 then circle(t.x,t.y)end
            if c.frame%4==0 then
                t.spawn_type,t.group=1,0;s.angle=(s.angle-7)%256;t.speed,t.angle=32,s.angle;tune();fire(false,true)
                local extra=frame<128 and 0 or frame<192 and 1 or frame<256 and 2 or 3
                for i=1,extra do t.angle=(t.angle+64)%256;fire(false,true)end
                if frame>=320 then t.speed,t.spawn_type,t.pattern,t.angle=(t.speed+16)%256,2,52,(-t.angle-32)%256;fire(false,true);t.angle=(t.angle+128)%256;fire(false,true)end
            end
        end
        if s.phase_frame<=600 and not hit_phase()then s.homing_x,s.homing_y=s.x,s.y;emit(5,0,0,s.hp,3050);return end
        s.patterns_or_bonus=s.phase_frame<=600 and 1 or 0;small(3);s.phase,s.phase_frame,s.mode=(s.phase+1)%256,0,0;F.spark.add_circle(sparks,s.x,s.y,128,48)
    elseif s.phase==5 then
        seek_center();increment();if s.phase_frame==16 then small(4)end
        if s.phase_frame==32 then
            C.start_explosion(s.big,s.x,s.y,0);sound(15);s.phase=254;bullets.zap_frame=s.patterns_or_bonus
            if s.patterns_or_bonus~=0 then bonus(10)end
            s.sprite,s.phase_frame=4,0;sound(12);s.palette_zero[1],s.palette_zero[3],s.palette_changed,s.invincibility=0,0,1,255
        end
    else C.update_defeat(s,c,sink);return end
    s.homing_x,s.homing_y=s.x,s.y;emit(5,0,0,s.hp,3050)
end
function O.prepare_render(s,frame)
    s.draws={};local x,y=math.floor(s.x/16),math.floor(s.y/16)
    if s.phase<2 then
        C.draw(s,0,x+16,y-8,s.sprite+math.floor(frame%8/4))
        if s.phase==0 and s.phase_frame>=192 then local radius=V.wrap((352-s.phase_frame)*2)
            C.draw(s,4,x+40,y,radius,15);C.draw(s,4,x+40,y,V.wrap(radius+6),9);C.draw(s,4,x+40,y,V.wrap(radius+12),9)
        end
    elseif s.phase<254 then C.draw(s,s.damage~=0 and 1 or 0,x,y-24,s.sprite+math.floor(frame%16/4))
    elseif s.phase==254 then C.draw(s,2,x,y-16,s.sprite)end;C.prepare_explosions(s)
end
return O
