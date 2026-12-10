-- TH16 PlayerBullet 444E10/4456D0及当前九份SHT实际使用的创建、更新、命中回调。
local ffi=require('ffi')
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local P=dofile('mod/GAME/original/16/position.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local E=dofile('mod/GAME/original/16/enemy_manager.lua')
local D=dofile('mod/GAME/original/16/player_damage.lua')
local S=dofile('mod/GAME/original/16/player_shooting.lua')
local G=dofile('mod/GAME/original/16/collision_geometry.lua')
local f=V.f32;local C={shooting=S};local pi,tau=f(math.pi),f(2*math.pi)
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function service(p,name,...)return assert(p.shot_services[name],'TH16射击服务未提供：'..name)(...)end
local function live(p,b)return b.vm and A.get(p.animations,b.vm.manager_id)~=nil end
local function area(p,b)return D.get(p.areas,assert(b.area~=0 and b.area,'TH16自机子弹缺少伤害源'))end
local function active_count(p)assert(p.shot_count>0);p.shot_count=p.shot_count-1 end
local function option(p,row)
    local index=row.option-1;if index>=100 then return assert(p.season_options[index-99])end
    return assert(p.main_options[index+1])
end
local function beam_index(row,ref)local index=row.option-1;if index>=100 then index=index-100 end;return index+(bit.band(ref,0xf0000)~=0 and 8 or 0)end
local function diff(a,b)
    if f(a-b)>pi then return f(a-f(b+tau))elseif f(b-a)>pi then return f(a-f(b-tau))end;return f(a-b)
end
local function animation(p,archive,id,pos,angle)return A.create(p.animations,archive,id,pos,angle,-1,false)end
function C.init(p,host)
    p.shot_services=assert(host);p.shots={};p.option_lasers={};p.shot_count=0
    for i=0,15 do p.option_lasers[i]=0 end
    for i=0,255 do p.shots[i]={index=i,state=0,flags=0,motion=P.new(),age=T.new(),phase_time=T.new(),target_id=0,laser_hitting=0,laser_hit_anim=0}end
    p.areas=D.new({bomb_damage=function(...)return service(p,'bomb_damage',...)end,
      score=function(n)return service(p,'score',n)end,hit=function(a,...)return C.hit_source(p,a,...)end})
    S.init(p,{shoot=function(ref,time,row)return C.create(p,ref,time,row)end,stop_sound=function(id)return service(p,'stop_sound',id)end})
end
function C.create(p,ref,time,row)
    if row.kind==2 and p.option_lasers[beam_index(row,ref)]~=0 then return 0 end
    local b;for i=0,255 do if p.shots[i].state==0 then b=p.shots[i];break end end;if not b then return 0 end
    b.state,b.ref,b.row,b.damage,b.width,b.height=1,ref,row,row.damage,row.hitbox[1],row.hitbox[2]
    T.reset(b.age);b.flags=bit.bor(bit.band(b.flags,bit.bnot(2)),p.focused and 2 or 0);ffi.fill(b.motion,ffi.sizeof(P.Type),0)
    local m=b.motion
    if row.option==0 then m.pos.x,m.pos.y,m.pos.z=p.pos.x,p.pos.y,p.pos.z
    else local o=option(p,row);m.pos.x,m.pos.y,m.pos.z=f(o.current.x/128),f(o.current.y/128),0 end
    if row.kind==2 then p.option_lasers[beam_index(row,ref)]=math.floor(p.power/p.power_unit)end
    m.speed=row.speed
    if row.angle>=1000 and row.option~=0 then
        m.angle=V.normalize(f(f(f(R.signed(p.animations.host.safe_random)*pi)/12)+option(p,row).angle))
        m.speed=f(f(R.signed(p.animations.host.safe_random)*2)+row.speed)
    elseif row.angle>=995 and row.option~=0 then m.angle=V.normalize(option(p,row).angle)
    else m.angle=V.normalize(row.angle)end
    P.secondary(m,service(p,'scale'));m.pos.x,m.pos.y=f(m.pos.x+f(row.position[1]-m.velocity.x)),f(m.pos.y+f(row.position[2]-m.velocity.y))
    local season=bit.band(ref,0xf0000)~=0;local archive=season and p.season_archive or p.archive
    b.vm=animation(p,archive,row.animation+(season and 0 or 5),nil,0)
    if bit.band(b.vm.flags_hi,128)~=0 then b.vm.rotation[3]=row.angle;b.vm.flags_lo=bit.bor(b.vm.flags_lo,4)end
    b.area=D.rectangle(p.areas,m.pos,b.width,b.height,m.angle,9999999,b.damage)
    local a=area(p,b);a.callback,a.limit,a.bullet_index=1,10000000,b.index;b.flags=bit.bor(b.flags,1)
    local init=row.callbacks[1]
    if init==1 then b.target_id=0
    elseif init==2 then b.width=0;service(p,'sound',20,p.pos.x);a.period,a.width=1,0;b.flags=bit.band(b.flags,bit.bnot(1))
    elseif init==4 then a.callback=2
    elseif init~=0 then error('TH16当前SHT创建回调未覆盖：'..init)end
    assert(row.callbacks[3]==0,'TH16当前SHT其他回调未覆盖')
    if row.sound>=0 then service(p,'sound',row.sound,m.pos.x)end
    b.vm.entity_pos={tonumber(m.pos.x),tonumber(m.pos.y),tonumber(m.pos.z)};p.shot_count=p.shot_count+1;return 0
end
local function closest(manager,pos)
    local a,selected,limit=manager.first,nil,65536
    while a do
        if bit.band(a.flags_low,0xc000021)==0 then
            local x,y=f(pos.x-a.final_pos.pos.x),f(pos.y-a.final_pos.pos.y);local square=f(f(x*x)+f(y*y))
            if square<limit then limit,selected=square,a end
        end;a=a.next
    end;return selected
end
local function homing(p,b)
    if b.state==2 then return end
    local manager=service(p,'enemy_manager');local target
    if not manager then b.target_id=0
    elseif b.target_id==0 then target=closest(manager,b.motion.pos);b.target_id=target and target.id or 0 end
    local m=b.motion
    if b.target_id~=0 then
        if E.alive(manager,b.target_id)==0 then b.target_id=0
        else
            target=E.find(manager,b.target_id)
            if bit.band(target.flags_low,0xc000021)==0 then
                local angle=f(math.atan2(f(target.final_pos.pos.y-m.pos.y),f(target.final_pos.pos.x-m.pos.x)))
                local delta=diff(angle,tonumber(m.angle));local speed=tonumber(m.speed)
                if b.age.current<60 then
                    if math.abs(delta)>=f(pi/4)then speed=math.max(4,f(speed-f(.2)))
                    elseif math.abs(delta)<f(pi/12)then speed=math.min(16,f(speed+f(.2)))end
                    m.angle=V.normalize(f(m.angle+f(delta*f(.08))));m.speed=speed
                else m.speed=f(speed+f(.2))end;return
            end
        end
    end;m.speed=math.min(16,f(m.speed+f(.1)))
end
local function laser(p,b)
    local row,m=b.row,b.motion;local o=option(p,row);m.pos.x,m.pos.y,m.pos.z=f(o.current.x/128),f(o.current.y/128),0
    local target=V.normalize(p.focused and f(-pi/2)or row.angle);local current=tonumber(m.angle)
    if math.abs(V.normalize(diff(current,target)))<f(.001)then m.angle=V.normalize(V.normalize(f(current+V.normalize(f(V.normalize(diff(target,current))*f(.1))))))
    else m.angle=V.normalize(target)end
    if b.state==2 then return end
    service(p,'pan',20,trunc(f(f(p.pos.x*1000)/192)))
    if b.width<512 then b.width=f(b.width+18);area(p,b).width=b.width end
    local dx,dy=f(math.cos(m.angle)*f(b.width*.5)),f(math.sin(m.angle)*f(b.width*.5))
    area(p,b).motion.pos.x,area(p,b).motion.pos.y,area(p,b).motion.pos.z=f(dx+f(o.current.x/128)),f(dy+f(o.current.y/128)),0
    if live(p,b)then b.vm.sprite_size[1]=b.width;b.vm.flags_lo=bit.bor(b.vm.flags_lo,8);b.vm.uv_scale[1]=f(b.width/512);b.vm.flags_lo=bit.bor(b.vm.flags_lo,16)end
    if(b.laser_hitting or 0)==0 and b.state==1 and b.laser_hit_anim==1 then A.interrupt_tree(b.vm,3);b.laser_hit_anim=0 end
    local count=bit.band(b.ref,0xf0000)==0 and p.num_main_options or p.num_season_options
    local index=row.option-1;if index>=100 then index=index-100 end
    if b.state==1 and(p.short_time.current<0 or index>=count or p.state==2 or p.state==4
      or p.option_lasers[beam_index(row,b.ref)]~=math.floor(p.power/p.power_unit)or service(p,'dialogue')or not service(p,'enemy_manager'))then
        area(p,b).flags=bit.band(area(p,b).flags,bit.bnot(1));b.state=2;A.interrupt_tree(b.vm,1);p.option_lasers[beam_index(row,b.ref)]=0;service(p,'stop_sound',20)
    end;b.laser_hitting=0
end
function C.update(p,scale)
    for i=0,255 do local b=p.shots[i]
        if b.state~=0 then
            local callback=b.row.callbacks[2]
            if callback==1 then homing(p,b)elseif callback==2 then laser(p,b)
            elseif callback==5 then if b.state==1 then b.motion.speed=f(b.motion.speed+.5)end
            elseif callback~=0 then error('TH16当前SHT更新回调未覆盖：'..callback)end
            P.secondary(b.motion,scale);P.step(b.motion,scale)
            local remove=not live(p,b)
            if not remove and b.row.kind~=2 and b.age.current>=15 then
                local inside=false;for _,q in ipairs(service(p,'corners',b.vm))do if q[1]>32 and q[1]<416 and q[2]>16 and q[2]<464 then inside=true;break end end
                if not inside then A.delete_tree(b.vm);remove=true end
            end
            if remove then
                b.state=0;b.vm=nil;if b.area~=0 then area(p,b).flags=bit.band(area(p,b).flags,bit.bnot(1))end;active_count(p)
            else
                local m=b.motion
                if b.area~=0 and bit.band(b.flags,1)~=0 then local a=area(p,b);a.motion.pos.x,a.motion.pos.y,a.motion.pos.z=m.pos.x,m.pos.y,m.pos.z;a.angle,a.width,a.height,a.damage=m.angle,b.width,b.height,b.damage end
                b.vm.entity_pos={tonumber(m.pos.x),tonumber(m.pos.y),tonumber(m.pos.z)}
                if bit.band(b.vm.flags_hi,128)~=0 then b.vm.rotation[3]=tonumber(m.angle);b.vm.flags_lo=bit.bor(b.vm.flags_lo,4)end
                T.tick(b.age,scale)
            end
        end
    end
end
local function hit(p,b)
    local m=b.motion;m.pos.z=f(.1);VM.signal(b.vm,1);m.speed=f(m.speed*.125);b.state=2;b.vm.entity_pos={tonumber(m.pos.x),tonumber(m.pos.y),tonumber(m.pos.z)}
    area(p,b).flags=bit.band(area(p,b).flags,bit.bnot(1));local damage=b.damage;b.area=0;return damage
end
local function laser_hit(p,b,pos,size,rotation,radius)
    b.laser_hitting=1;if(b.laser_hit_anim or 0)==0 then A.interrupt_tree(b.vm,2);b.laser_hit_anim=1 end
    local m,a=b.motion,area(p,b)
    if not size then
        local reach=f(f(a.height*.5)+radius);local dx,dy=f(pos.x-m.pos.x),f(pos.y-m.pos.y);local s,c=f(math.sin(-m.angle)),f(math.cos(-m.angle))
        local x,y=f(f(dx*c)-f(dy*s)),f(f(dy*c)+f(dx*s));local length=x
        if not(math.abs(y)>reach or -reach>x or 0>x and f(f(x*x)+f(y*y))>f(reach*reach))then local t=f(y/reach);length=f(x-f(f(math.sqrt(f(1-f(t*t))))*reach))end
        b.width=math.max(0,f(length+8));a.width=b.width
    else
        local first,_,ok=G.line_rect(m.pos,tonumber(m.angle),pos.x,pos.y,f(a.height+size.x),f(size.y+a.height),rotation)
        if ok~=0 then
            local dx,dy=f(first.x-m.pos.x),f(first.y-m.pos.y);local angle=f(math.atan2(dy,dx))
            b.width=math.abs(diff(angle,tonumber(m.angle)))<f(pi/2)and f(f(math.sqrt(f(f(dx*dx)+f(dy*dy))))+8)or 8;b.width=math.max(0,b.width);a.width=b.width
        else local dx,dy=f(pos.x-m.pos.x),f(pos.y-m.pos.y);b.width=math.max(0,f(f(math.sqrt(f(f(dx*dx)+f(dy*dy))))-24));a.width=f(b.width+16)end
    end
    if b.age.current~=b.age.previous and b.age.current%2==0 then
        local endpoint={f(m.pos.x+f(math.cos(m.angle)*b.width)),f(m.pos.y+f(math.sin(m.angle)*b.width)),0};local velocity={f(math.cos(m.angle)*64),f(math.sin(m.angle)*64),0}
        local season=bit.band(b.ref,0xf0000)~=0;local v=animation(p,season and p.season_archive or p.archive,season and 2 or 8,endpoint,0)
        service(p,'track',v);v.rotation[3]=tonumber(m.angle);v.flags_lo=bit.bor(v.flags_lo,4);VM.interpolate(v,'pos_i',20,4,{0,0,0},velocity,true)
    end
    return b.age.current~=b.age.previous and b.age.current%4==0 and tonumber(a.damage)or 0
end
function C.hit_source(p,a,pos,size,rotation,radius)
    local b=assert(p.shots[tonumber(a.bullet_index)])
    if a.callback==2 then local damage=b.damage;b.damage=1;return damage end
    local callback=b.row.callbacks[4]
    if callback==2 then return laser_hit(p,b,pos,size,rotation,radius)
    elseif callback==5 then
        local angle=V.normalize(f(b.motion.angle+f(R.signed(p.animations.host.unsafe_random)*f(.34906584))))
        animation(p,'effect',152,{tonumber(b.motion.pos.x),tonumber(b.motion.pos.y),tonumber(b.motion.pos.z)},angle)
    elseif callback~=0 then error('TH16当前SHT命中回调未覆盖：'..callback)end
    return hit(p,b)
end
function C.stop(p)
    for i=0,255 do local b=p.shots[i];if b.vm then A.delete_tree(b.vm)end;b.state,b.vm=0,nil end
    p.shot_count=0;for i=0,15 do p.option_lasers[i]=0 end;D.stop(p.areas)
end
return C
