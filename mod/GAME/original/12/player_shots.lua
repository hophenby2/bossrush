-- TH12 256 槽射击、原始回调与伤害；439630/4399D0/439A40/439B10/439ED0。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local Motion=dofile('mod/GAME/original/12/actor_motion.lua')
local constants=dofile('mod/GAME/original/12/player_constants.lua')
local f=V.f32
local C={}
local function trunc(v)return v<0 and math.ceil(v)or math.floor(v)end
local function event(p,name,...)return assert(p.shot_host.event,'TH12 射击事件未接入：'..name)(name,p,...)end
local function create(p,b,id)return assert(p.shot_host.animation,'TH12 射击动画未接入')(p,b,id)end
local function release(p,vm)if vm then assert(p.shot_host.release)(vm)end end
local function signal(p,vm,id)if vm then assert(p.shot_host.signal)(vm,id)end end
local function alive(vm)return vm and not vm.native_deleted and not(vm.finished and not vm.visible)end
local function reset(t,n)t.previous,t.current,t.fraction=n-1,n,f(n)end
local function tick(t,scale,amount)
    t.previous=t.current;local delta=scale>f(.99)and scale<f(1.01)and amount or f(amount*scale)
    t.fraction=f(t.fraction+delta);t.current=trunc(t.fraction)
end
local function angle(n)return V.normalize(V.normalize(f(n)))end
local function difference(target,current)
    if target-current>f(math.pi)then return f(target-(current+f(2*math.pi)))end
    if current-target>f(math.pi)then return f(target-(current-f(2*math.pi)))end
    return f(target-current)
end
local function scene(p)return assert(p.shot_host.scene,'TH12 射击追踪场景未接入')()end
local function target(p,x,y,radius)
    local s=scene(p);if not s then return end
    local chosen,limit=nil,f(radius*radius);local node=s.head
    while node do
        local a=node.actor
        if not a.done and bit.band(a.flags,0x6000021)==0 then
            local dx,dy=x-a.world.position[1],y-a.world.position[2];local d=f(dx*dx+dy*dy)
            if d<limit then chosen,limit=a,d end
        end
        node=node.next
    end
    return chosen
end
local function valid(p,b)
    if not b.target or not b.target_serial or b.target_serial==0 then return false end
    local s=scene(p);local node=s and s.head
    while node do if node.actor.id==b.target_serial then return true end;node=node.next end
    return false
end
function C.init(p,host)
    p.shot_host=assert(host);p.shots={};p.beam_active={};p.shot_count=0;p.shoot_timer={};reset(p.shoot_timer,-1)
end
function C.spawn(p,row,position,argument)
    if row.kind==2 and p.beam_active[row.option]then return false end
    local index=1
    while p.shots[index]and p.shots[index].state~=0 do index=index+1;if index>256 then return false end end
    local b=p.shots[index]or{motion=Motion.new(),time={previous=-1,current=0,fraction=0},hit=0,signaled=0,acceleration=0}
    p.shots[index]=b;b.state,b.row,b.damage,b.width,b.height=1,row,row.damage,row.hitbox[1],row.hitbox[2];reset(b.time,0)
    local m=b.motion;local emitter=row.option~=0 and assert(p.options[row.option],'TH12 射击子机槽越界')or nil
    if emitter then m.position={f(emitter.x/128),f(emitter.y/128),0}
    else m.position=position and{unpack(position)}or{p.x,p.y,0}end
    if row.kind==2 then p.beam_active[row.option]=true end
    m.speed=row.speed
    if row.angle>=1000 and emitter then
        local unit=f(assert(p.shot_host.random32)()/2147483648-1)
        m.angle=angle(f(emitter.angle+unit*f(math.pi)/12));unit=f(p.shot_host.random32()/2147483648-1)
        m.speed=f(unit+unit+row.speed)
    else m.angle=angle(row.angle>=995 and emitter and emitter.angle or row.angle)end
    Motion.advance(m)
    m.position[1],m.position[2]=f(row.position[1]-m.velocity[1]+m.position[1]),f(row.position[2]-m.velocity[2]+m.position[2])
    b.vm=create(p,b,row.animation+5)
    if b.vm.follow then b.vm.rotation[3]=row.angle end
    b.auxiliary=row.kind==2 and create(p,b,8)or nil
    local callback=row.callbacks[1]
    if callback==1 or callback==3 then b.target,b.target_serial=nil,0
    elseif callback==2 then b.height=0;event(p,'loop_sound_start',21,p.x)
    elseif callback==4 then -- 43A940 的原始空回调。
    elseif callback==5 then
        local vm=assert(assert(p.options[row.option]).vm,'TH12 子机角度回调缺少动画')
        m.angle=angle(vm.vars[10004]or 0)
    elseif callback==6 then
        local unit=f(assert(p.shot_host.random32)()/2147483648-1)
        b.acceleration=f(unit*constants.arc.acceleration)
    elseif callback~=0 then error('TH12 射击创建回调未接入：'..callback)end
    assert(row.callbacks[3]==0,'TH12 射击其他回调未接入')
    if row.sound>=0 then event(p,'sound',row.sound,m.position[1])end
    b.vm.native_origin={unpack(m.position)};p.shot_count=p.shot_count+1;return b
end
function C.fire(p,shoot,scale)
    scale=f(scale or 1);local timer=p.shoot_timer
    if p.state~=1 then p.tracked,p.tracking_locked=nil,false;return end
    if timer.current<0 then
        if (p.fire_count or 0)>=99 or not shoot then return end
        reset(timer,0)
    end
    if timer.current~=timer.previous then
        local level=math.floor(p.power/p.power_unit)+(p.focused and p.data.power_levels+1 or 0)
        local group=assert(p.data.groups[level+1],'TH12 射击组越界')
        for _,row in ipairs(group.shots)do if timer.current%row.interval==row.phase then C.spawn(p,row,nil,timer.current)end end
    end
    if timer.current>=14 then if shoot then tick(timer,scale,-14)else reset(timer,-1)end
    else tick(timer,scale,1)end
end
local function update(p,b)
    local id=b.row.callbacks[2];local m=b.motion
    if id==0 then return end
    if id==1 then
        if b.state==2 then return end
        local s=scene(p)
        if not s then b.target=nil elseif not b.target then b.target=target(p,m.position[1],m.position[2],constants.homing.range);if b.target then b.target_serial=b.target.id end end
        if b.target and not valid(p,b)then b.target,b.target_serial=nil,0 end
        local a=b.target
        if a and bit.band(a.flags,0x6000021)~=0 then b.target=nil;a=nil end
        local h=constants.homing
        if not a then m.speed=math.min(h.max_speed,f(m.speed+h.acceleration));return end
        local d=angle(difference(f(math.atan2(f(a.world.position[2]-m.position[2]),f(a.world.position[1]-m.position[1]))),m.angle))
        if b.time.current>=60 then m.speed=f(m.speed+h.speed_step);return end
        if math.abs(d)>=h.wide_turn then m.speed=math.max(h.min_speed,f(m.speed-h.speed_step))
        elseif math.abs(d)<h.narrow_turn then m.speed=math.min(h.max_speed,f(m.speed+h.speed_step))end
        m.angle=V.normalize(f(m.angle+f(d*h.turn_scale)))
    elseif id==2 then
        local o=assert(p.options[b.row.option]);m.position={f(o.x/128),f(o.y/128),0}
        if b.state==2 then return end
        event(p,'loop_sound_pan',21,p.x)
        if b.height<448 then b.height=f(b.height+28)end
        if b.state==1 and(p.shoot_timer.current<0 or b.row.option-1>=p.option_count or not p.controls_enabled or not scene(p))then
            b.state=2;signal(p,b.vm,1);signal(p,b.auxiliary,1);p.beam_active[b.row.option]=nil;event(p,'loop_sound_stop',21)
        end
        if b.hit==0 and b.state==1 and b.signaled==1 then signal(p,b.vm,3);b.signaled=0 end
    elseif id==3 then
        if b.state==2 then return end
        local s=scene(p);if not s then b.target=nil end
        if b.time.current>=5 and b.time.current<1000 then
            if s then b.target=target(p,m.position[1],m.position[2],constants.arc.range);if b.target then b.target_serial=b.target.id end end
            if not valid(p,b)then b.target,b.target_serial=nil,0 end
            local a=b.target
            if a and a.world.position[2]>=m.position[2]-16 and a.world.position[2]<=m.position[2]+32 then
                m.speed=0;m.velocity[1],m.velocity[2]=0,0;signal(p,b.vm,2);reset(b.time,1000)
                b.acceleration=m.position[1]>a.world.position[1]and constants.arc.turn_angle or 0
            end
        end
        if b.time.current==1004 then m.speed=constants.arc.speed;m.angle=angle(b.acceleration)end
    elseif id==4 then
        if b.state==2 then return end
        if m.speed>0 then m.speed=f(m.speed-constants.homing.acceleration)
        else b.state=2;signal(p,b.vm,2);event(p,'circular_damage',m.position,12,f(1.4),15,4)end
    elseif id==5 then
        if b.state==2 then return end
        m.velocity[2]=f(m.velocity[2]-f(assert(p.shot_host.special_active)()and .6 or .38))
        m.velocity[1]=f(m.velocity[1]+b.acceleration)
        m.angle=angle(f(math.atan2(m.velocity[2],m.velocity[1])));m.speed=f(math.sqrt(f(f(m.velocity[1]^2)+f(m.velocity[2]^2))))
    else error('TH12 射击更新回调未接入：'..id)end
end
function C.advance(p,scale)
    scale=f(scale or 1)
    for i=1,256 do local b=p.shots[i]
        if b and b.state~=0 then
            b.hit=0;update(p,b);Motion.advance(b.motion);Motion.compose(b.motion)
            if not alive(b.vm)then b.state=0;release(p,b.auxiliary);b.vm,b.auxiliary=nil,nil
            else
                if b.row.kind~=2 and b.time.current>=10 then
                    local inside=false
                    for _,q in ipairs(assert(p.shot_host.quad)(b.vm))do if q[1]>32 and q[1]<416 and q[2]>16 and q[2]<464 then inside=true;break end end
                    local position=b.motion.position
                    if not inside and not(b.row.kind==3 and position[1]>-224 and position[1]<224 and position[2]>-64)then
                        release(p,b.vm);b.vm=nil;b.state=0
                    end
                end
                if b.state~=0 then
                    b.vm.native_origin={unpack(b.motion.position)}
                    if alive(b.auxiliary)then b.auxiliary.native_origin={unpack(b.motion.position)}else b.auxiliary=nil end
                    if b.vm.follow then b.vm.rotation[3]=b.motion.angle end
                    tick(b.time,scale,1)
                end
            end
        end
    end
end
local function burst(p,b)
    local unit=f(assert(p.shot_host.random32)()/2147483648-1);local theta=V.normalize(f(unit*f(math.pi)))
    for _=1,6 do
        local row={};for k,v in pairs(constants.burst)do row[k]=v end;row.angle=theta
        local position=b.motion.position
        C.spawn(p,row,{f(position[1]+f(math.cos(theta)*12)),f(position[2]+f(math.sin(theta)*12)),position[3]},0)
        theta=V.normalize(f(theta+f(math.pi/3)))
    end
end
function C.sample_damage(p,x,y,width,height)
    if p.contact_timer.current==p.contact_timer.previous then return 0 end
    local damage=0;local left,top,right,bottom=f(x-width*.5),f(y-height*.5),f(x+width*.5),f(y+height*.5)
    for i=1,256 do local b=p.shots[i]
        if b and b.state~=0 and b.state~=2 then
            local m,r=b.motion,b.row;local px,py=m.position[1],m.position[2]
            local l,t,rr,bb=f(px-b.width*.5),f(py-b.height*.5),f(px+b.width*.5),f(py+b.height*.5)
            if r.kind==2 then t,bb=f(t-b.height*.5),f(bb-b.height*.5)end
            if t<=bottom and right>=l and top<=bb and left<=rr and bottom>=0 then
                if r.callbacks[4]==1 then burst(p,b)elseif r.callbacks[4]~=0 then error('TH12 命中回调未接入：'..r.callbacks[4])end
                b.hit=1
                if r.kind==2 and b.signaled==0 then signal(p,b.vm,2);b.signaled=1 end
                if(r.kind~=2 and r.kind~=4)or(b.time.current~=b.time.previous and b.time.current%4==0)then damage=bit.tobit(damage+b.damage)end
                if r.kind~=2 and r.kind~=4 then
                    local theta=b.vm.rotation[3];release(p,b.vm)
                    local active=r.kind==3 and assert(p.shot_host.special_active)()
                    b.vm=create(p,b,r.hit_script+(active and 6 or 5));b.vm.rotation[3]=theta
                    if active then damage=bit.tobit(damage+trunc(b.damage/3))end
                    m.position[3],b.state,m.speed=f(.1),2,f(m.speed*.125);b.vm.native_origin={unpack(m.position)}
                end
            end
        end
    end
    damage=bit.tobit(damage+assert(p.shot_host.extra_damage,'TH12 特殊与持续伤害区未接入')(x,y,width,height))
    if damage>=80 then damage=80 elseif damage==0 then return 0 end
    event(p,'damage_score',trunc((trunc(damage/10)+10)/10))
    return damage
end
C.reset_timer,C.tick_timer=reset,tick
return C
