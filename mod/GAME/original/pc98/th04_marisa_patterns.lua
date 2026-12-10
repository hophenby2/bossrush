-- TH04 port64/marisa.cpp pattern()，N0zoM1z0 MIT；原作mode逐分支保留。
return function(M,V,B,F,C,trunc,signed)
return function(m,c,bullets,gathers,random,sink)
    local s,t,g=m.boss,bullets.scratch,gathers.scratch
    local function sound(id)C.emit(sink,0,0,0,id)end
    local function entry()return M.phase_entry(m,gathers,t,sink)end
    local function tune()B.tune(t,c.bullets.rank,c.bullets.performance)end
    local function fire(special,fixed)B.add(bullets,t,c.bullets,random,special,fixed)end
    local function bits()M.fire_bits(m,c,bullets,random)end
    local function fly_without_bits()
        local duration=160-s.additional[15];if c.repair_flystep_zero_divisor and(duration==12 or duration==13)then duration=14 end;return M.flystep(m,duration)
    end
    local function finish()s.phase_frame,s.mode,s.sprite=0,255,129 end
    local function reverse(step)for i=0,3,step do m.bits[i].angle_speed=signed(-m.bits[i].angle_speed)end end
    local function stack(aimed)t.spawn_type,t.pattern,t.group,t.count,t.delta,t.speed=4,57,aimed and 48 or 47,16,5,16;tune();fire(false,true)end
    local mode,stage=s.mode,entry()
    if mode==7 then
        if stage==2 then s.additional[14],s.additional[15]=32,random:next16()%2 end;if entry()~=1 then return end
    elseif mode==0 then
        if s.phase_frame==32 then g.x,g.y,g.ring_points,g.angle_delta,g.color,g.radius=s.x,s.y,32,254,9,4096;F.gather.add(gathers,g,t,true)
        elseif s.phase_frame==34 then g.color=8;F.gather.add(gathers,g,t,true)
        elseif s.phase_frame==36 then F.gather.add(gathers,g,t,true)
        elseif s.phase_frame==64 then M.initialize_bits(m,random);m.angle_speed=(-m.angle_speed)%256
        elseif s.phase_frame==96 then finish()end;return
    elseif stage==2 then
        if mode==1 then t.spawn_type,t.speed,t.group,t.count,t.delta=1,56,45,3,8;tune();m.fire,s.additional[15]=0x3494,s.phase_frame%256
        elseif mode==2 then
            t.spawn_type,t.speed,t.group=1,16,0;tune();m.fire=0x35d1;for i=0,3 do m.bits[i].angle_speed=signed(m.bits[i].angle_speed*2)end;s.additional[15]=s.phase_frame%256
        elseif mode==3 then t.spawn_type,m.fire,s.additional[15]=1,0x3494,0
        elseif mode==4 then t.spawn_type,t.pattern,t.speed,t.group,t.angle=5,57,50,44,0;tune();m.fire=0x35d1
        elseif mode==5 then t.spawn_type,t.pattern,t.speed,t.group,t.special_motion=2,56,92,0,131;tune();m.fire,s.additional[15]=0x35d1,0
        elseif mode==6 then t.spawn_type,t.pattern,t.group,t.special_motion,t.angle,t.speed,m.fire,s.additional[15]=2,56,0,255,192,96,0x35d1,0
        elseif mode==10 then t.spawn_type,t.pattern,t.group,t.angle,t.delta=4,57,45,128,8;tune()
        elseif mode==11 then t.spawn_type,t.count,t.group,t.speed=1,32,38,56;tune();s.additional[15]=random:next16()%2~=0 and 255 or 1 end;return
    elseif stage~=1 then return end
    if mode==1 then
        if s.phase_frame%4==0 then
            if m.alive~=0 then bits();s.additional[15]=s.phase_frame%256
            else fly_without_bits();t.spawn_type,t.pattern,t.speed,t.group,t.count,t.delta,t.angle=2,76,52,45,3,6,(t.angle+6)%256;tune();for i=0,3 do fire();if i<3 then t.angle=(t.angle+64)%256 end end end;sound(9)
        end;if s.phase_frame>=160 then reverse(1);finish()end
    elseif mode==2 then
        if s.phase_frame%4==0 then
            t.angle=V.angle(s.x,s.y,c.bullets.player_x,c.bullets.player_y)
            if m.alive~=0 then bits();s.additional[15]=s.phase_frame%256
            else fly_without_bits();t.spawn_type,t.pattern,t.group,t.count,t.delta,t.angle=2,56,46,3,12,0;tune();fire()end;t.speed=(t.speed+4)%256;sound(9)
        end;if s.phase_frame>=160 then for i=0,3 do m.bits[i].angle_speed=trunc(m.bits[i].angle_speed/2)end;finish()end
    elseif mode==3 then
        if m.alive~=0 then
            if s.phase_frame<=192 then for i=0,3 do m.bits[i].distance=V.wrap(m.bits[i].distance+24)end
            elseif s.phase_frame<=256 then
                if s.phase_frame%4~=0 then return end;if s.phase_frame%32==0 then t.speed,t.group,t.count=32,44,16;tune();fire()end
                t.group,t.count,t.delta=45,3,6;tune();t.speed=64;sound(9);bits()
            elseif s.phase_frame<=384 then for i=0,3 do m.bits[i].distance=V.wrap(m.bits[i].distance-24)end
            else reverse(2);finish()end;return
        end
        M.flystep(m,96)
        if s.additional[15]==0 then s.additional[15],t.spawn_type,t.pattern,t.group,t.angle,t.delta=1,4,57,45,128,8;sound(15)end
        if s.phase_frame%2~=0 then return end
        t.count,t.speed,t.angle,t.x=random:next16()%4+1,random:next16()%32+16,(t.angle+(s.additional[15]%2==1 and -8 or 8))%256,V.wrap(t.x-96);fire()
        t.count,t.speed,t.x=random:next16()%4+1,random:next16()%32+16,V.wrap(t.x+192);fire()
        if t.angle~=0 and t.angle<128 then return end;s.additional[15]=(s.additional[15]+1)%256;if s.additional[15]<4 then sound(15)else finish()end
    elseif mode==4 then
        if m.alive~=0 then
            if s.phase_frame%32==0 then t.count=(24-2*m.alive)%256;if m.variant==2 then t.count=28 end;bits();sound(9)end
            if s.phase_frame>=160 then reverse(2);finish()end;return
        end
        if M.flystep(m,64)then finish();return end;if s.phase_frame%16~=0 then return end
        t.spawn_type,t.pattern,t.group,t.special_motion=4,61,1,255;tune()
        for i=1,32 do
            t.x,t.y=V.wrap(s.x-832+random:next16()%1024),V.wrap(s.y-640+random:next16()%1024)
            local speed=random:next16()%96+16;t.speed=speed%256
            if speed>=64 then t.angle=0 else speed=64-speed;t.angle=(random:next16()%speed-math.floor(speed/2))%256 end;fire(true)
        end;sound(15)
    elseif mode==5 then
        if m.alive~=0 then
            if s.phase_frame<=224 and s.phase_frame%4==0 then
                if s.phase_frame<=128 and s.phase_frame>96 then for i=0,3 do bullets.special_angle=i%2==1 and 80 or 48;t.angle=(144+32*i)%256;fire(true,true)end
                else bullets.special_angle=s.phase_frame<=96 and 64 or(s.phase_frame<=160 and 112 or(s.phase_frame<=192 and 16 or 64));t.angle=16;for i=1,4 do fire(true,true);t.angle=(t.angle+32)%256 end end;sound(3)
            end
        else
            M.flystep(m,128);if s.additional[15]==0 then t.angle,s.additional[15]=(128-random:next16()%32)%256,1 end
            if s.phase_frame%8==0 then stack(false);t.angle=(t.angle-8)%256;sound(15)end
            if t.angle>128 and t.angle<=224 then finish();return end
        end;if s.phase_frame>=256 then finish()end
    elseif mode==6 then
        if m.alive~=0 then
            if s.phase_frame<=128 then if c.frame%4==0 then bits();sound(9)end
            elseif s.phase_frame<=192 then
                if c.frame%4~=0 then return end
                t.x,t.y,t.speed,t.angle=0,random:next16()%3072,random:next16()%32+16,(48-random:next16()%32)%256;fire(true)
                t.x,t.y,t.speed,t.angle=6144,random:next16()%3072,random:next16()%32+16,(random:next16()%32+80)%256;fire(true)
                t.x,t.y,t.speed,t.angle=random:next16()%6144,0,random:next16()%32+16,(random:next16()%32+48)%256;fire(true)
            elseif s.phase_frame>=256 then finish()end
        else
            M.flystep(m,160);if s.additional[15]==0 then t.angle,s.additional[15]=random:next16()%32,1 end
            if s.phase_frame%8==0 then stack(false);t.angle=(t.angle+8)%256;sound(15)end;if s.phase_frame>=192 then finish()end
        end
    elseif mode==7 then
        if m.alive~=0 then
            if s.phase_frame%4==0 then
                m.fire,t.spawn_type,t.speed,t.group,t.angle=0x35d1,1,32,0,c.frame*8%256;if s.additional[15]~=0 then t.angle=(-t.angle)%256 end;tune();bits()
                if s.phase_frame%8==0 then m.fire,t.spawn_type,t.pattern,t.speed=0x3494,4,57,s.additional[14];s.additional[14]=(s.additional[14]+2)%256;t.group,t.angle=0,0;tune();bits()end;sound(9)
            end;if s.phase_frame>=160 then reverse(1);finish()end
        else if M.flystep(m,72)then finish();return end;if s.phase_frame%8==0 then t.angle=0;stack(true);sound(15)end end
    elseif mode==10 then
        if s.phase_frame%2==0 then
            t.count,t.speed,t.angle,t.x=random:next16()%4+1,random:next16()%32+32,(t.angle-8)%256,V.wrap(t.x-96);fire()
            t.count,t.speed,t.x=random:next16()%4+1,random:next16()%32+32,V.wrap(t.x+192);fire()
        end;if t.angle==0 then finish()end
    elseif mode==11 then
        if s.phase_frame%8==0 then fire();t.angle=(t.angle+s.additional[15])%256;sound(9)end;if s.phase_frame>=128 then finish()end
    end
end
end
