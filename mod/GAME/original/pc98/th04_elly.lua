-- TH04 port64/elly.cpp，N0zoM1z0 MIT：镰刀独立时钟与三面全部阶段。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local C=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local E={}
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
function E.new(previous)
    local s=previous and C.copy(previous)or C.snapshot()
    s.phase,s.mode,s.patterns_or_bonus,s.phase_frame,s.damage,s.vx,s.vy=0,0,0,0,0,0,0
    s.small[0].alive,s.small[1].alive,s.timed_out=0,0,1;s.x,s.y,s.px,s.py,s.sprite,s.hitbox_x,s.hitbox_y=3072,1024,3072,1024,134,384,384
    return{boss=s,scythe={mode=0,flag=0,x=0,y=0,px=0,py=0,vx=0,vy=0,frame=0,angle=0,speed=0,turn=0},orbit_frame=0,pattern_group=0,player_hit=0}
end
function E.initialize_scythe(m,px,py)
    local q,s=m.scythe,m.boss;q.speed,q.angle,q.mode,q.frame,q.flag,q.turn=8,V.angle(s.x,s.y,px,py),1,0,0,0
end
function E.update_orbit(m)
    local s,f=m.boss,m.orbit_frame
    if f<128 then s.px=V.wrap(s.px+8);s.angle=96
    elseif f<256 then s.angle=(s.angle-1)%256
    elseif f<384 then s.px=V.wrap(s.px-8)
    elseif f<512 then s.px=V.wrap(s.px+8);s.angle=32
    elseif f<640 then s.angle=(s.angle+1)%256
    elseif f<768 then s.px=V.wrap(s.px-8)
    else s.px=V.wrap(s.px+8);s.angle,m.orbit_frame=96,0 end
    local dx,dy=V.polar(s.angle,s.px);s.x,s.y=V.wrap(3072+dx),V.wrap(1536+dy)
end
function E.update_scythe(m,c,sink)
    local q,s=m.scythe,m.boss;local function sound(id)C.emit(sink,0,0,0,id)end
    if q.flag==2 then q.flag=0 end
    local handled=false
    if q.mode==1 then
        if q.frame<64 and q.frame%8==0 then s.sprite=(math.floor(q.frame/8)+134)%256 end
        if q.frame==0 then sound(8);q.frame=(q.frame+1)%65536;handled=true
        elseif q.frame==56 then sound(9);q.flag,q.x,q.y=1,s.x,s.y;q.frame=(q.frame+1)%65536;handled=true
        elseif q.frame<64 then q.frame=(q.frame+1)%65536;handled=true
        else s.sprite,q.mode=141,2 end
    end
    if not handled then
        if q.mode==2 then
            if q.frame<80 then
                local delta=(V.angle(q.x,q.y,c.bullets.player_x,c.bullets.player_y)-q.angle)%256
                if delta>=16 and delta<128 then q.turn,q.speed=1,(q.speed+c.frame%2)%256
                elseif delta>=128 and delta<=240 then q.turn,q.speed=-1,(q.speed+c.frame%2)%256
                else q.speed,q.turn=(q.speed+1)%256,0 end;q.angle=(q.angle+q.turn)%256
            else q.speed=(q.speed+c.frame%2)%256 end
            if q.x<=1024 then q.mode=3 elseif q.x>=5120 then q.mode=4 elseif q.y>=4864 then q.mode=5 elseif q.y<=512 then q.mode=6 end;q.frame=(q.frame+1)%65536
        elseif q.mode>=3 and q.mode<=6 then
            q.speed,q.angle=(q.speed-4)%256,(q.angle+q.turn)%256;if q.mode==4 then q.angle=(q.angle+(q.turn~=0 and q.turn or 1))%256 end
            if q.speed<=4 then q.mode=7 end
        elseif q.mode==7 then
            q.angle,q.speed=V.angle(q.x,q.y,s.x,s.y),(q.speed+8)%256
            if V.wrap(s.x-256)<q.x and V.wrap(s.x+256)>q.x and V.wrap(s.y-256)<q.y and V.wrap(s.y+256)>q.y then q.mode,q.flag,q.frame=8,2,0 end
        elseif q.mode==8 then
            if q.frame<32 and q.frame%8==0 then s.sprite=(math.floor((31-q.frame)/4)+134)%256 end
            if q.frame>=32 then s.sprite,q.mode=134,0 end;q.frame=(q.frame+1)%65536
        end
    end
    if q.flag~=1 then return end
    q.vx,q.vy=V.polar(q.angle,q.speed);C.emit(sink,1,q.x,q.y,512,512)
    local shot=c.scythe_hit or c.hit;local damage=shot and shot(q.x,q.y,512,512)%65536 or 0
    q.vy=V.wrap(q.vy-math.floor(damage/2));C.move(q)
    if V.wrap(q.x-384)<c.bullets.player_x and V.wrap(q.x+384)>c.bullets.player_x and V.wrap(q.y-384)<c.bullets.player_y and V.wrap(q.y+384)>c.bullets.player_y then m.player_hit=1 end
end
function E.update(m,c,bullets,gathers,sparks,random,sink)
    local s,q,t,g=m.boss,m.scythe,bullets.scratch,gathers.scratch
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
    local function fire(fixed)B.add(bullets,t,c.bullets,random,false,fixed)end
    local function circle()emit(2,s.x,s.y)end
    local function small(kind)C.start_explosion(s.small[s.small[0].alive~=0 and 1 or 0],s.x,s.y,kind);sound(15)end
    local function bonus(units)
        s.point_times_two=0;s.score_delta=(s.score_delta+(units*1280)%65536)%4294967296;local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024)
        for i=1,units do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048);emit(3,math.max(0,math.min(x,6144)),y,1280)end;s.timed_out=0
    end
    local function drop()
        local left,top=V.wrap(s.x-1024),V.wrap(s.y-1024)
        for i=0,4 do local x,y=V.wrap(left+random:next16()%2048),V.wrap(top+random:next16()%2048);emit(4,x,y,c.power>=128 and 1 or(c.power<=123 and i==2 and 3 or 0))end
    end
    local function orbit(times)for i=1,times or 1 do E.update_orbit(m);m.orbit_frame=V.wrap(m.orbit_frame+1)end end
    local function gather()
        if s.phase_frame>32 then return 0 end
        if s.phase_frame==1 then g.x,g.y,g.ring_points,g.radius,g.color=s.x,s.y,8,3072,15
        elseif s.phase_frame==8 then g.color=7
        elseif s.phase_frame==16 then circle();s.circle_color,g.color=15,7
        elseif s.phase_frame==32 then return 2 else return 1 end
        g.angle_delta=254;F.gather.add(gathers,g,t,true);g.angle_delta=2;F.gather.add(gathers,g,t,true);return 1
    end
    local function burst()s.mode,s.phase_frame,t.angle,t.spawn_type,t.pattern,t.speed,t.group,t.count=255,0,0,5,57,32,44,48;tune();fire(true)end
    local function end_scythe()if q.mode==0 then s.mode,s.phase_frame=255,0 end end
    E.update_scythe(m,c,sink)
    if s.phase==0 then q.flag,q.mode=0,0;s.phase,s.mode=(s.phase+1)%256,0;s.palette_zero[3],s.palette_changed,s.hp,s.end_hp=128,1,6000,6000
    elseif s.phase==1 then
        C.move(s)
        if s.mode==0 then if s.phase_frame==32 then E.initialize_scythe(m,c.bullets.player_x,c.bullets.player_y)end;if s.phase_frame>32 then end_scythe()end
        elseif s.mode==255 then
            if s.phase_frame<=64 then if s.patterns_or_bonus==0 or s.patterns_or_bonus==3 then s.vx=-16 elseif s.patterns_or_bonus==1 or s.patterns_or_bonus==2 then s.vx=16 end
            else s.patterns_or_bonus=s.patterns_or_bonus<3 and(s.patterns_or_bonus+1)%256 or 0;s.mode,s.phase_frame,s.vx=0,0,0 end
        end
        increment();invulnerable()
        if c.frame>=9240 then s.phase,s.phase_frame=(s.phase+1)%256,0;sound(13);s.vy,s.background,s.tile_column=8,3,0 end
    elseif s.phase==2 then
        C.move(s);s.vx=s.x<3072 and 32 or(s.x>=3088 and -32 or 0);invulnerable()
        if s.phase_frame>=32 then
            s.vx,s.palette_zero[3],s.palette_changed,m.orbit_frame=0,0,1,0;s.x,s.y,s.px=3072,1536,0
            s.timed_out,s.phase,s.phase_frame,s.mode,s.patterns_or_bonus=1,(s.phase+1)%256,0,0,0;s.hp,s.end_hp,m.pattern_group=s.end_hp,0,0
        end
    elseif s.phase==3 then
        local timed_completion=false;t.x,t.y=s.x,s.y;local mode=s.mode
        if mode==0 or mode==2 or mode==4 or mode==6 or mode==8 then
            orbit(mode>=4 and 2 or 1)
            if s.phase_frame==16 then
                E.initialize_scythe(m,c.bullets.player_x,c.bullets.player_y)
                if mode==0 then t.angle=192
                elseif mode==4 then t.angle,t.spawn_type,t.speed,t.group,t.pattern=64,4,64,1,55;tune()
                elseif mode==6 then t.angle,t.spawn_type,t.speed,t.group,t.count=0,1,32,44,16;tune()end
            end
            if s.phase_frame>16 then
                if mode==0 and c.frame%16==0 then t.spawn_type,t.pattern,t.speed,t.group,t.count,t.delta=2,92,48,45,5,16;tune();fire();t.angle=(t.angle-16)%256
                elseif mode==2 and s.phase_frame%16==0 then t.angle,t.spawn_type,t.speed,t.group,t.count=0,1,32,44,8;fire()
                elseif mode==4 and c.frame%8==0 then fire();t.angle=(-t.angle)%256;fire();t.angle=(-t.angle-3)%256;sound(3)
                elseif mode==6 and s.phase_frame%16==0 then fire();sound(3)
                elseif mode==8 then
                    if s.phase_frame%16==0 then t.spawn_type,t.pattern,t.speed,t.group,t.count,t.angle=2,76,56,44,16,0;tune();fire();sound(3)end
                    if s.hp<=200 then t.spawn_type,t.speed,t.group,t.count=1,32,27,2;tune();fire()end
                end;end_scythe()
            end
        elseif mode==1 or mode==3 or mode==5 or mode==7 then
            local gathered=gather()
            if gathered~=1 then
                local skip=false
                if gathered==2 then
                    if mode~=7 then t.angle=(V.angle(s.x,s.y,c.bullets.player_x,c.bullets.player_y)+(mode==5 and 64 or -64))%256;skip=true
                    else
                        t.spawn_type,t.speed,t.group,t.count=1,32,38,16;t.angle=random:next16()%256;t.x=V.wrap(t.x-512);tune();fire()
                        t.angle=random:next16()%256;t.x=V.wrap(t.x+1024);fire();t.angle=random:next16()%256;t.x,t.y=V.wrap(t.x-512),V.wrap(t.y-512);fire()
                        t.angle=random:next16()%256;t.y=V.wrap(t.y+1024);fire();sound(9)
                    end
                end
                if not skip then
                    if mode==7 then if s.phase_frame>=80 then burst()end
                    else
                        if s.phase_frame%4==0 then sound(9)end
                        if mode==1 then
                            if s.phase_frame<72 then if s.phase_frame%2==0 then t.spawn_type,t.speed,t.group,t.count,t.delta=1,64,45,2,12;tune();fire();t.angle=(t.angle+4)%256 end
                            elseif s.phase_frame==72 then t.angle=(t.angle+64)%256
                            elseif s.phase_frame<144 then if s.phase_frame%2==0 then t.spawn_type,t.speed,t.group,t.count,t.delta=1,64,45,2,12;tune();fire();t.angle=(t.angle-2)%256 end
                            else burst()end
                        elseif s.phase_frame<80 then
                            if s.phase_frame%4==0 then t.spawn_type,t.speed,t.group,t.count,t.delta,t.pattern=4,(trunc(s.phase_frame/8)+44)%256,45,4,12,52;tune();fire();t.angle=(t.angle+(mode==3 and 11 or -11))%256 end
                        elseif mode==5 and s.phase_frame==80 then t.angle=(t.angle+64)%256 else burst()end
                    end
                end
            end
        elseif mode==255 then
            if s.phase_frame<32 then orbit()
            else
                s.patterns_or_bonus=(s.patterns_or_bonus+1)%256
                if m.pattern_group<4 then
                    s.mode=(s.patterns_or_bonus%(m.pattern_group==0 and 2 or 4)+(m.pattern_group>=2 and(m.pattern_group-1)*2 or 0))%256
                    if s.patterns_or_bonus>=({8,16,24,32})[m.pattern_group+1]then small(m.pattern_group);s.mode=255;m.pattern_group=(m.pattern_group+1)%256;s.hp=V.wrap(6000-m.pattern_group*1500)end
                elseif m.pattern_group==4 then
                    s.mode=(s.patterns_or_bonus%4+5)%256
                    if s.patterns_or_bonus>=40 then s.patterns_or_bonus=0;timed_completion=true;s.phase=(s.phase+1)%256;F.spark.add_circle(sparks,s.x,s.y,128,48);small(4);s.phase_frame=0 end
                end;s.phase_frame=0
            end
        end
        if not timed_completion and hit_phase()then s.patterns_or_bonus=1;s.phase=(s.phase+1)%256;F.spark.add_circle(sparks,s.x,s.y,128,48);small(4);s.phase_frame=0 end
        if m.pattern_group<4 and s.hp<=({4700,3300,2100,700})[m.pattern_group+1]then drop();B.clear(bullets);bonus(10);small(m.pattern_group);s.mode,s.phase_frame=255,0;m.pattern_group=(m.pattern_group+1)%256 end
    elseif s.phase==4 then
        increment();if s.phase_frame==16 then small(4)end
        if s.phase_frame==32 then
            C.start_explosion(s.big,s.x,s.y,3);sound(15);s.phase=254;bullets.zap_frame=s.patterns_or_bonus;if s.patterns_or_bonus~=0 then bonus(40)end
            s.sprite,s.phase_frame=4,0;sound(12);s.invincibility,q.mode,q.flag=255,0,0
        end
    else C.update_defeat(s,c,sink);return end
    s.homing_x,s.homing_y=s.x,s.y;emit(5,0,0,s.hp,6000)
end
function E.prepare_render(m,frame)
    local s,q=m.boss,m.scythe;s.draws={};local left,top=math.floor(s.x/16),math.floor(s.y/16)-16
    if s.phase<254 then C.draw(s,s.damage~=0 and 1 or 0,left,top,s.sprite)elseif s.phase==254 then C.draw(s,2,left,top,s.sprite)end
    if q.flag==1 and q.x>=0 and q.x<6144 and q.y>=0 and q.y<5888 then C.draw(s,0,math.floor(q.x/16),math.floor(q.y/16)-16,142+math.floor(frame%8/2))end;C.prepare_explosions(s)
end
function E.backdrop(m)
    local s=m.boss;local kind,cel,invalidations=0,0,{}
    if s.phase<=1 then
        if s.phase_frame<=2 then return kind,cel,invalidations end
        kind=1;invalidations[#invalidations+1]={x=s.px,y=s.py};if m.scythe.flag~=0 then invalidations[#invalidations+1]={x=m.scythe.px,y=m.scythe.py}end
    elseif s.phase==2 then kind,cel=3,V.wrap(math.floor(s.phase_frame/2))
    elseif s.phase<254 then kind=2 elseif s.phase==255 and s.phase_frame>2 then kind=1 end
    return kind,cel,invalidations
end
return E
