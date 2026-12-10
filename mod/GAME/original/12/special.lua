-- TH12 六机体 Bomb；406BF0/406CE0 与各自启动、更新、消弹和伤害入口。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local P=dofile('mod/GAME/original/12/player.lua')
local Shots=dofile('mod/GAME/original/12/player_shots.lua')
local Motion=dofile('mod/GAME/original/12/actor_motion.lua')
local Mesh=dofile('mod/GAME/original/12/mesh.lua')
local Effects=dofile('mod/GAME/original/12/effects.lua')
local constants=dofile('mod/GAME/original/12/player_constants.lua')
local f=V.f32
local B={}
local pi,halfpi=f(math.pi),f(math.pi/2)
local function copy(p)return{p[1],p[2],p[3]}end
local function timer(n)local t={};Shots.reset_timer(t,n);return t end
local function event(b,name,...)return assert(b.host.event,'TH12 Bomb 事件未接入：'..name)(name,...)end
local function signal(vm)if vm and not vm.native_deleted then OriginalANM.signal(vm,1)end end
local function alive(vm)return vm and not vm.native_deleted and not vm.finished end
local function position(b)local p=b.controller.player;return{p.x,p.y,0}end
local function items(b)return bit.band(assert(b.host.distortion)().flags,1)==0 and 1 or 0 end
local function rectangle(b,p,w,h)
    event(b,'record_rectangle',p,{w,h,0},items(b));event(b,'laser_rectangle',p,{w,h,0},items(b))
end
local function circle(b,p,r,laserflags)
    local emit=items(b);event(b,'record_circle',p,r,emit,1);event(b,'laser_circle',p,r,bit.bor(emit,laserflags or 0),1)
end
local function sound(b,id,x)event(b,'sound',id,x)end
local function shake(b,kind,duration,a,c,d)event(b,'transition',kind,duration,a,c,d,70)end
local function grace(b,n)Shots.reset_timer(b.controller.grace,n)end
local function animation(b,id,archive,p)return P.effect(b.controller.player,id,archive,p,23)end
local function reset_distortion(b)
    local d=assert(b.host.distortion)()
    if bit.band(d.flags,1)~=0 then
        if d.time.current>=60 then d.raw_score=0;d.value80=0;d.flags=bit.band(d.flags,bit.bnot(0x22))
        elseif b.gate~=0 then d.flags=bit.bor(d.flags,0x20)end
    end
end
local function mesh(b)
    return Mesh.new(4,17,false,{random=assert(b.host.animation_random),
        animation_context=assert(b.host.mesh_animation_context)(),release_animation=assert(b.host.release_animation)})
end
function B.new(controller,host)
    local b={controller=assert(controller),host=assert(host),gate=0,time=timer(0),secondary=timer(0),position={0,0,0},extent=32,value=10}
    b.effects=Effects.new(controller.player,{event=function(...)return event(b,...)end,random32=assert(host.random32),polyline=host.polyline})
    return b
end
function B.start(b)
    if b.gate~=0 then return false end
    local p=b.controller.player;local id=p.selection
    b.gate=1;b.controller.special_active=true;Shots.reset_timer(b.time,0)
    local d=assert(b.host.distortion)();b.keep_snapshot=bit.band(d.flags,1)~=0 and d.time.current>=60
    sound(b,46,p.x);b.position=position(b);b.extent,b.value=32,10
    if id==0 then
        b.main=Effects.create(b.effects,4,b.position)
        if b.mesh then Mesh.release(b.mesh)end;b.mesh=mesh(b);Mesh.reset(b.mesh,f(p.x-95),0,190,448)
        -- 46A6F2：中间两列使用 FF000080，末行例外。
        for row=0,16 do local color=row>=16 and 0xffffffff or 0xff000080
            b.mesh.vertices[17+row+1][6]=color;b.mesh.vertices[34+row+1][6]=color
        end
        reset_distortion(b);grace(b,200);event(b,'bomb_count');reset_distortion(b);event(b,'bomb_count')
        sound(b,51,p.x);shake(b,8,2,60,240,30)
    else
        sound(b,id==5 and 31 or 51)
        if id~=1 then b.main=animation(b,({[2]=16,[3]=24,[4]=19,[5]=21})[id],nil,(id==2 or id==5)and b.position or nil)end
        reset_distortion(b);event(b,'bomb_count')
        if id==1 then b.orbs={}
        elseif id==2 then grace(b,120);shake(b,8,3,60,240,30)
        elseif id==3 then shake(b,8,2,60,120,30)
        elseif id==4 then shake(b,8,2,180,60,1)end
    end
    b.auxiliary=animation(b,1,'front',b.position)
    if id==2 then
        b.auxiliary.alpha[1]=224
        if b.auxiliary.interps.alpha then b.auxiliary.interps.alpha.from[1]=224 end
    end
    return true
end
local function nearest(b,p)
    local s=assert(b.host.scene)();local node=s and s.head;local chosen,limit=nil,f(512*512)
    while node do local a=node.actor
        if not a.done and bit.band(a.flags,0x6000021)==0 then
            local q=a.world.position;local dx,dy=f(p[1]-q[1]),f(p[2]-q[2]);local distance=f(dx*dx+dy*dy)
            if distance<limit then chosen,limit=a,distance end
        end
        node=node.next
    end
    return chosen
end
local function difference(a,b)
    if a-b>pi then return f(a-(b+f(2*math.pi)))end
    if b-a>pi then return f(a-(b-f(2*math.pi)))end
    return f(a-b)
end
local function destroy_orb(b,o)
    if o.vm then sound(b,28,o.motion.position[1]);circle(b,o.motion.position,128,2)
        P.circular_damage(b.controller.player,o.motion.position,64,8,11,60)
    end
    signal(o.vm);o.vm=nil;o.active=false
    if o.area then o.area.flags=bit.band(o.area.flags,bit.bnot(1));o.area=nil end
end
local function reimu_b(b,scale)
    local t=b.time
    if t.current>=200 then
        for _,o in ipairs(b.orbs)do destroy_orb(b,o)end
        signal(b.auxiliary);b.orbs=nil;shake(b,1,8,6,6,0);return true
    end
    if t.current~=t.previous and t.current==0 then
        local theta=V.normalize(0)
        for i=0,7 do
            local m=Motion.new();m.velocity=position(b);m.flags=1;m.angle=V.normalize(V.normalize(theta));m.radial_velocity=f(.04908738657832146)
            local o={motion=m,time=timer(0),index=i,active=true,delta={0,0,0}}
            o.vm=animation(b,24,nil,m.position);o.area=P.circular_damage(b.controller.player,m.position,56,0,9999,10)
            assert(o.area,'TH12 八方追踪弹伤害区分配失败');o.area.limit=300
            b.orbs[i+1]=o;theta=V.normalize(f(theta+f(math.pi/4)))
        end
    end
    for _,o in ipairs(b.orbs)do if o.active then
        local m=o.motion;local count=o.time.current
        if count~=o.time.previous then
            if count<90 then m.velocity=position(b);m.radius=f(m.radius+1);m.angle=V.normalize(f(m.angle+f(.10471975803375244)))
            elseif count<(o.index+9)*10 then m.velocity=position(b);m.angle=V.normalize(f(m.angle+f(.10471975803375244)))
            elseif count==(o.index+9)*10 then
                m.flags=bit.band(m.flags,bit.bnot(3));m.angle=V.normalize(V.normalize(f(math.atan2(o.delta[2],o.delta[1]))))
                m.speed=f(math.sqrt(f(o.delta[1]^2+o.delta[2]^2)))
            else
                local target=nearest(b,m.position)
                if target then
                    local q=target.world.position;local delta=difference(f(math.atan2(f(q[2]-m.position[2]),f(q[1]-m.position[1]))),m.angle)
                    if math.abs(delta)>=f(math.pi/4)then m.speed=math.max(1,f(m.speed-f(.699999988079071)))
                    elseif delta<f(.2617993950843811)then m.speed=math.min(8,f(m.speed+f(.20000000298023224)))end
                    m.angle=V.normalize(V.normalize(f(m.angle+f(delta*f(.10000000149011612)))))
                elseif m.position[1]<-160 or m.position[1]>160 or m.position[2]<32 or m.position[2]>416 then m.speed=f(m.speed*f(.8999999761581421))end
            end
        end
        local previous=copy(m.position);Motion.advance(m);Motion.compose(m)
        if o.vm then o.vm.native_origin=copy(m.position)end
        for n=1,3 do o.delta[n]=f(m.position[n]-previous[n])end
        Shots.tick_timer(o.time,scale,1)
        if o.area.accumulated>=300 then destroy_orb(b,o);sound(b,28,m.position[1]);shake(b,1,8,6,6,0)
        else o.area.motion.position=copy(m.position)end
    end end
    for _,o in ipairs(b.orbs)do if o.active then circle(b,o.motion.position,64,2)end end
end
local function sweep_threshold(t)return t.current<90 and f(448-(t.fraction-30)*448/60)or 0 end
local function update(b,scale)
    local p,id,t=b.controller.player,b.controller.player.selection,b.time
    grace(b,40)
    if id==1 then return reimu_b(b,scale)end
    if not alive(b.main)then
        b.main=nil
        if id==0 then if b.mesh then Mesh.release(b.mesh);b.mesh=nil end;p.multiplier=1;signal(b.auxiliary)
        elseif id==2 or id==5 then signal(b.auxiliary)end
        return true
    end
    if id==0 then
        p.multiplier=f(.5);b.position=position(b);Effects.offset(b.main,b.position)
        Mesh.reset(b.mesh,f(p.x-60),0,128,448)
        for row=0,16 do
            local left,right=b.mesh.vertices[17+row+1],b.mesh.vertices[34+row+1]
            left[6],right[6]=0xff7070a0,0xff7070a0
            local a=f(assert(b.host.random32)()/2147483648-1);left[1]=f(b.mesh.positions[17+row+1][1]-16+f(a*8))
            local c=f(b.host.random32()/2147483648-1);right[1]=f(b.mesh.positions[34+row+1][1]+16+f(c*8))
        end
        rectangle(b,{b.position[1],224,0},160,448)
    elseif id==2 then
        if t.current>300 then signal(b.main);signal(b.auxiliary);p.multiplier=1;return true end
        p.multiplier=constants.special.beam_movement;b.position=position(b);b.main.native_origin=copy(b.position)
        rectangle(b,{p.x,f(f(p.y+32)-240),0},32,480)
        rectangle(b,{p.x,f(p.y-224),0},128,448)
        rectangle(b,{p.x,f(f(p.y-32)-208),0},256,416)
    elseif id==3 or id==4 then
        if t.current>=(id==3 and 160 or 240)then
            signal(b.main);signal(b.auxiliary);b.main=nil;if id==4 then sound(b,46)end
        else
            if id==4 then rectangle(b,{0,224,0},384,448)
            elseif t.current>=30 then local threshold=sweep_threshold(t);rectangle(b,{0,f((448+threshold)*.5),0},384,f(448-threshold))end
            b.extent=b.main.scale[2]
        end
    elseif id==5 then
        if t.current==180 then sound(b,6);shake(b,8,4,1,60,10)end
        if t.current==0 then P.circular_damage(p,b.position,16,f(.35555556416511536),180,13)
        elseif t.current==180 then P.circular_damage(p,b.position,80,20,100,80)end
        if t.current>=30 then
            local point
            if t.current<250 then
                local radius=f(b.main.scale[1]*f(assert(b.host.random32)()/4294967296))
                local theta=f(f(b.host.random32()/2147483648-1)*pi)
                point={f(b.position[1]+f(math.cos(theta)*radius)),f(b.position[2]+f(math.sin(theta)*radius)),b.position[3]}
            else point={f(f(assert(b.host.random32)()/2147483648-1)*192),f(f(b.host.random32()/4294967296)*448),0}end
            Effects.create(b.effects,5,{f(point[1]+224),f(point[2]+16),point[3]})
        end
        if t.current>=400 then signal(b.main);signal(b.auxiliary);b.main=nil
        else
            local radius=t.current<180 and f(t.fraction*48/180+16)or t.current<200 and f((t.fraction-180)*416/20+64)or 480
            circle(b,b.position,radius);b.extent=b.main.scale[2]
        end
    else error('TH12 Bomb 机体越界：'..id)end
end
function B.update(b,scale)
    scale=f(scale or 1)
    if b.gate~=0 then
        if b.gate==1 and update(b,scale)then b.gate=0;b.controller.special_active=false;return end
        Shots.tick_timer(b.time,scale,1)
    end
end
local function overlap(x,y,w,h,l,t,r,b)
    return not(f(x+w*.5)<l or t>f(y+h*.5)or r<f(x-w*.5)or b<f(y-h*.5))
end
function B.damage(b,x,y,width,height)
    if b.gate==0 then return 0 end
    local id,t=b.controller.player.selection,b.time
    if id==2 then
        if t.current==t.previous or t.current%4~=0 then return 0 end
        local px,py=b.position[1],b.position[2];local damage=0
        if overlap(x,y,width,height,f(px-16),f(py-480),f(px+16),f(py+32))then damage=30 end
        if overlap(x,y,width,height,f(px-64),f(py-448),f(px+64),py)then damage=damage+20 end
        if overlap(x,y,width,height,f(px-128),f(py-416),f(px+128),f(py-32))then damage=damage+20 end
        return damage
    elseif id==3 then return t.current>=30 and y>=sweep_threshold(t)and 16 or 0
    elseif id==4 then return y>=0 and 14 or 0 end
    return 0
end
function B.stop(b)
    signal(b.main);signal(b.auxiliary)
    if b.orbs then for _,o in ipairs(b.orbs)do signal(o.vm);if o.area then o.area.flags=bit.band(o.area.flags,bit.bnot(1))end end end
    if b.mesh then Mesh.release(b.mesh);b.mesh=nil end
    b.controller.player.multiplier=1;b.controller.special_active=false;b.gate=0
end
B.draw_mesh=Mesh.draw
return B
