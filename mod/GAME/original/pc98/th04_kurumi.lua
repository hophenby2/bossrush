-- TH04 port64/kurumi.cpp、kurumi_render.cpp，N0zoM1z0 MIT：六槽射线、二面完整攻击。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local C=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local K={}
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
function K.new(rank,previous)
    assert(rank>=0 and rank<=3,'Kurumi只属于普通四难度路线');local s=previous and C.copy(previous)or C.snapshot()
    s.phase,s.mode,s.patterns_or_bonus,s.phase_frame,s.damage,s.vx,s.vy=0,0,0,0,0,0,0
    s.small[0].alive,s.small[1].alive,s.timed_out=0,0,1;s.x,s.y,s.px,s.py,s.sprite,s.hitbox_x,s.hitbox_y=3072,1296,3072,1296,0,384,384
    s.additional[0]=({255,128,32,8})[rank+1]
    local m={boss=s,rays={},turn_toggle=0,unknown_state=0}
    for i=0,5 do local r={flag=0,unused=0,x=0,y=0,ox=0,oy=0,vx=0,vy=0,padding={}};for j=0,11 do r.padding[j]=0 end;m.rays[i]=r end
    return m
end
function K.update(m,c,bullets,gathers,sparks,random,sink)
    local s,t,g=m.boss,bullets.scratch,gathers.scratch
    local function emit(kind,x,y,value,count)C.emit(sink,kind,x,y,value,count)end
    local function sound(id)emit(0,0,0,id)end
    local function increment()s.phase_frame=V.wrap(s.phase_frame+1)end
    local function hit(se)
        emit(1,s.x,s.y,s.hitbox_x,s.hitbox_y);local damage=c.hit and c.hit(s.x,s.y,s.hitbox_x,s.hitbox_y)%65536 or 0
        if damage~=0 then sound(se)end;return damage
    end
    local function invulnerable()increment();hit(10)end
    local function hit_phase()increment();s.damage=hit(4)%256;s.hp=V.wrap(s.hp-s.damage);return s.hp<=s.end_hp end
    local function tune()B.tune(t,c.bullets.rank,c.bullets.performance)end
    local function fire(special,fixed)B.add(bullets,t,c.bullets,random,special,fixed,function(kind,x,y,value,count,saved)if kind=='gather'then F.gather.request(gathers,kind,saved)end end)end
    local function circle(x,y,growing)emit(2,x,y,0,growing and 1 or 0)end
    local function small(kind)C.start_explosion(s.small[s.small[0].alive~=0 and 1 or 0],s.x,s.y,kind);sound(15)end
    local function bonus(units)
        s.point_times_two=0;s.score_delta=(s.score_delta+(units*1280)%65536)%4294967296;local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024)
        for i=1,units do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048);emit(3,math.max(0,math.min(x,6144)),y,1280)end;s.timed_out=0
    end
    local function next_phase(kind,end_hp)
        if kind>=0 then
            small(kind)
            if s.timed_out==0 then
                B.clear(bullets);local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024)
                for i=0,4 do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048);emit(4,x,y,c.power>=128 and 1 or(c.power<=123 and i==2 and 3 or 0))end
            end
        end
        s.timed_out,s.phase,s.phase_frame,s.mode,s.patterns_or_bonus=1,(s.phase+1)%256,0,0,0;s.hp,s.end_hp=s.end_hp,end_hp
    end
    local function orbit(reverse)
        local dx=V.polar(s.angle,1024);local _,dy=V.polar(s.angle,320);s.x,s.y=V.wrap(3072+dx),V.wrap(1456+dy);s.angle=(s.angle+(reverse and -1 or 1))%256
    end
    local function seek_center()
        if s.x<3056 then s.vx=24 elseif s.x>3088 then s.vx=-24 end
        if s.y<1264 then s.vy=12 elseif s.y>1296 then s.vy=-12 end;C.move(s)
    end
    local function add_ray(offset,angle)
        for i=0,5 do local r=m.rays[i];if r.flag==0 then
            r.flag,r.x,r.y,r.ox,r.oy=1,V.wrap(s.x+offset),V.wrap(s.y-160),V.wrap(s.x+offset),V.wrap(s.y-160)
            r.vx,r.vy=V.polar(angle%256,256);sound(5);break
        end end
    end
    local function inside(x,y)return x>0 and x<6144 and y>0 and y<5888 end
    local function update_rays()
        local free=0;for i=0,5 do local r=m.rays[i]
            if r.flag==0 then free=free+1 end
            if r.flag==1 then
                if inside(r.x,r.y)then r.x,r.y=V.wrap(r.x+r.vx),V.wrap(r.y+r.vy)
                else
                    t.x,t.y,t.special_motion,bullets.special_parameter,t.speed=V.wrap(r.x-r.vx),V.wrap(r.y-r.vy),130,1,32
                    for j=1,3 do fire(false,true);t.speed=(t.speed+6)%256 end
                    r.flag=(r.flag+1)%256;sound(6);s.circle_color=9;circle(t.x,t.y,true)
                end
            elseif r.flag==2 then
                if inside(r.ox,r.oy)then r.ox,r.oy=V.wrap(r.ox+r.vx),V.wrap(r.oy+r.vy)else r.flag=0 end
            end
        end;return free==6
    end
    local function rays_pattern(side,late)
        local left,dual=side==1,side==3
        if s.phase_frame==16 then s.sprite=dual and 10 or(left and 8 or 9);return end
        if s.phase_frame==48 then
            if dual then circle(V.wrap(s.x+(late and -192 or 192)),V.wrap(s.y-160));circle(V.wrap(s.x+(late and 192 or -192)),V.wrap(s.y-160))
            else circle(V.wrap(s.x+(left and -192 or 192)),V.wrap(s.y-160))end;s.circle_color=15;sound(8);return
        end
        if s.phase_frame==64 then
            s.sprite=0
            if late then if left or dual then add_ray(-192,24)end;if not left or dual then add_ray(192,104)end
            elseif dual then local angle=random:next16()%16+104;add_ray(192,angle);add_ray(-192,128-angle)
            elseif left then add_ray(-192,24-random:next16()%16)else add_ray(192,random:next16()%16+104)end;return
        end
        if s.phase_frame<=64 then return end
        if late and(s.phase_frame==80 or s.phase_frame==96)then
            local angle=s.phase_frame==80 and 16 or 8;if left or dual then add_ray(-192,angle)end;if not left or dual then add_ray(192,128-angle)end
        end
        t.spawn_type,t.pattern,t.angle,t.group,t.count=2,55,0,44,late and(dual and 6 or 12)or(dual and 8 or 16);tune()
        if update_rays()then s.phase_frame,s.mode=0,0 end
    end
    local function turning()
        orbit(true);s.sprite=s.angle>128 and 4 or 6;if c.frame%57~=0 then return end
        t.spawn_type,t.pattern,t.x,t.y,t.group,t.count,t.special_motion,t.speed=2,55,s.x,s.y,44,16,129,48
        t.angle=random:next16()%256;bullets.special_parameter,bullets.special_angle=1,m.turn_toggle%2==1 and 64 or 192
        tune();fire(true);bullets.special_angle=(bullets.special_angle+128)%256;t.speed,t.angle=32,random:next16()%256;fire(true);m.turn_toggle=(m.turn_toggle+1)%256
    end
    local function stacks()
        if s.phase_frame<16 then return end
        local function reset_angles()s.additional[15],s.additional[14],s.additional[13]=(-32-random:next16()%16)%256,(random:next16()%16+160)%256,0 end
        if s.phase_frame==16 then reset_angles();t.pattern=76 end
        if s.phase_frame%8==0 then
            t.speed=16;s.additional[15],s.additional[14]=(s.additional[15]+16)%256,(s.additional[14]-16)%256;s.additional[13]=(s.additional[13]+1)%256
            if s.additional[13]>10 then reset_angles()end;sound(15)
        end
        t.spawn_type,t.group,t.x,t.y,t.angle=4,0,V.wrap(s.x+192),V.wrap(s.y-160),s.additional[15];fire(false,true)
        t.x,t.angle=V.wrap(t.x-384),s.additional[14];fire(false,true);t.speed=(t.speed+10)%256
        assert(s.additional[0]~=0,'Kurumi堆叠弹周期除数为零');if s.phase_frame%s.additional[0]~=0 then return end
        t.group,t.count,t.delta,t.angle,t.spawn_type,t.speed,t.special_motion=46,5,9,0,1,random:next16()%16+32,255;tune();fire(true)
    end
    if s.phase==0 then
        if s.phase_frame==0 then
            s.hp,s.end_hp,s.palette_zero,s.palette_changed=4800,4800,{96,0,0},1;for i=0,5 do m.rays[i].flag=0 end
            g.x,g.y,g.ring_points,g.radius,g.angle_delta,g.color=s.x,s.y,32,5120,253,15
        elseif s.phase_frame>=288 then
            if s.phase_frame==296 then g.color=9 end;if s.phase_frame%8==0 then F.gather.add(gathers,g,t,true)end
            if s.phase_frame>=320 then s.phase,s.phase_frame=(s.phase+1)%256,0;sound(13);m.unknown_state=0;s.background,s.tile_column=1,0 end
        elseif s.phase_frame==128 then sound(8)end;invulnerable()
    elseif s.phase==1 then invulnerable();if s.phase_frame>=32 then next_phase(-1,3300);s.mode,s.angle=3,192;sound(6)end
    elseif s.phase==2 or s.phase==4 then
        local timeout,late=false,s.phase==4
        if s.mode==0 then
            orbit()
            if s.phase_frame>=96 then
                s.phase_frame=0;s.mode=(late and random:next16()%3 or random:next16()%4)+1;s.patterns_or_bonus=(s.patterns_or_bonus+1)%256;timeout=s.patterns_or_bonus>10
                if not timeout then
                    t.spawn_type,t.x,t.y,t.pattern,t.group,t.count,t.angle=1,s.x,s.y,55,38,22,random:next16()%256;tune();t.speed=16
                    for i=1,math.min(s.patterns_or_bonus,5)do fire(false,true);t.speed,t.angle=(t.speed+8)%256,(t.angle+(late and 3 or -3))%256 end
                end
            end
        elseif s.mode<=3 or(not late and s.mode==4)then rays_pattern(s.mode>=3 and 3 or s.mode,late)end
        if not timeout then if not hit_phase()then s.homing_x,s.homing_y=s.x,s.y;emit(5,0,0,s.hp,4800);return end;bonus(10)end
        next_phase(late and 3 or 1,late and 0 or 2050);if not late then bullets.special_angle=64 end
    elseif s.phase==3 then
        update_rays();if s.mode==0 then if s.phase_frame>=128 then s.phase_frame,s.mode=0,1 end elseif s.mode==1 then turning()end
        if s.phase_frame<=2000 then if not hit_phase()then s.homing_x,s.homing_y=s.x,s.y;emit(5,0,0,s.hp,4800);return end;bonus(10)end;next_phase(2,550)
    elseif s.phase==5 then
        update_rays()
        if s.mode==0 then
            if s.phase_frame==144 then circle(s.x,s.y);s.circle_color=15 end
            if s.phase_frame>64 then s.phase_frame,s.mode,s.sprite,s.angle=0,1,12,128 end;seek_center()
        elseif s.mode==1 then stacks()end
        if not hit_phase()and s.phase_frame<700 then s.homing_x,s.homing_y=s.x,s.y;emit(5,0,0,s.hp,4800);return end
        s.phase=(s.phase+1)%256;F.spark.add_circle(sparks,s.x,s.y,128,48);small(4);s.patterns_or_bonus=s.phase_frame<600 and 1 or 0;s.phase_frame=0
    elseif s.phase==6 then
        update_rays();seek_center();increment();if s.phase_frame==16 then small(4)end
        if s.phase_frame==32 then
            C.start_explosion(s.big,s.x,s.y,0);sound(15);s.phase=254;bullets.zap_frame=s.patterns_or_bonus;if s.patterns_or_bonus~=0 then bonus(20)end
            s.sprite,s.phase_frame=4,0;sound(12);s.palette_zero[1],s.palette_changed,s.invincibility=0,1,255
        end
    else C.update_defeat(s,c,sink);return end
    s.homing_x,s.homing_y=s.x,s.y;emit(5,0,0,s.hp,4800)
end
function K.prepare_render(m,frame)
    local s=m.boss;s.draws={};local left,top=math.floor(s.x/16),math.floor(s.y/16)-16
    if s.phase<2 then
        C.draw(s,0,left,top,146+s.sprite+math.floor(frame%16/4))
        if s.phase==0 and s.phase_frame>128 then local radius=V.wrap((320-s.phase_frame)*2)
            C.draw(s,4,left+32,top+24,radius,7);C.draw(s,4,left+32,top+24,V.wrap(radius+6),6);C.draw(s,4,left+32,top+24,V.wrap(radius+12),6)
        end
    elseif s.phase<254 then
        local pattern=146+s.sprite;if s.sprite==0 or s.sprite==12 then pattern=pattern+math.floor(frame%16/4)end
        if s.sprite==4 or s.sprite==6 then pattern=pattern+math.floor(frame%8/4)end;C.draw(s,s.damage~=0 and 1 or 0,left,top,pattern)
        for i=0,5 do local r=m.rays[i];if r.flag~=0 then C.draw(s,5,trunc(r.x/16)+32,trunc(r.y/16)+16,0,9,V.wrap(trunc(r.ox/16)+32),V.wrap(trunc(r.oy/16)+16))end end
    elseif s.phase==254 then C.draw(s,2,left,top,s.sprite)end;C.prepare_explosions(s)
end
function K.backdrop(s)
    if s.phase==0 or s.phase==254 or(s.phase>254 and s.phase_frame<=2)then return 0,0 end
    if s.phase==1 then return 3,V.wrap(math.floor(s.phase_frame/2))end
    return s.phase<254 and 2 or 1,0
end
function K.ray_pixels(x,y,end_x,end_y,put)
    assert(x>=0 and x<640 and y>=0 and y<400 and end_x>=0 and end_x<640 and end_y>=0 and end_y<400,'Kurumi射线超出默认裁剪')
    if x>end_x then x,end_x,y,end_y=end_x,x,end_y,y end
    local dx,dy,step_y=end_x-x,math.abs(end_y-y),end_y>=y and 1 or -1
    local steep=dy>dx;local major,minor=steep and dy or dx,steep and dx or dy
    local delta=major~=0 and math.floor(minor*65536/major)or 0;local error=0x8000
    for i=0,major do
        put(x,y);error=error+delta;local carry=error>=65536;error=error%65536
        if steep then y=y+step_y;if carry then x=x+1 end else x=x+1;if carry then y=y+step_y end end
    end
end
return K
