-- 原EXE 0x4A3D64的回调表；槽1..12由各原始函数实现。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local A=dofile('mod/GAME/original/11/actor.lua')
local B=dofile('mod/GAME/original/11/bullets.lua')
local L=dofile('mod/GAME/original/11/lasers.lua')
local types=dofile('mod/GAME/original/11/bullet_types.lua').types
local f=V.f32
local C={}
function C.update(s,a,id)
    if id==0 then return 0 end
    if id==1 then return L.adjust_aim(s.lasers,tonumber(a.reals[0]))end
    if id>=2 and id<=4 then
        local node=s.head
        while node do
            local next=node.next;local b=node.actor
            if bit.band(b.flags,0x400)~=0 then
                if id==2 then A.subtract_life(b,99999)
                elseif id==3 then b.integers[1]=1
                else b.flags=bit.bor(bit.band(b.flags,bit.bnot(0x400)),0x100)end
            end
            node=next
        end
        return 0
    end
    if id==5 then
        local speed,diameter=tonumber(a.reals[3]),tonumber(a.reals[0])
        if a.integers[0]==1 then
            local player=assert(s.host.player)();local x,y=f(a.world.position[1]-player[1]),f(a.world.position[2]-player[2])
            local norm=f(math.sqrt(f(x*x+y*y)));if norm~=0 then x,y=f(x/norm),f(y/norm)end
            assert(s.host.move_player,'TH11反转场的自机位移接口缺失')(s,f(player[1]+f(speed*x)),f(player[2]+f(speed*y)))
        end
        for i=1,2000 do
            local b=s.bullets.slots[i]
            if b and b.state==1 and b.definition.script==0x22 then
                b.speed=-speed;b.vx,b.vy=f(math.cos(b.angle)*b.speed),f(math.sin(b.angle)*b.speed)
                local dx,dy=f(a.world.position[1]-b.x),f(a.world.position[2]-b.y)
                if f(dx*dx+dy*dy)<diameter*diameter*.25 then B.clear_one(s.bullets,b)end
            end
        end
        return 0
    end
    if id==6 then
        for i=1,2000 do
            local b=s.bullets.slots[i]
            if b and b.state==1 and b.definition.script==0x40 then
                assert(s.host.spawn_bullet_actor,'TH11子弹转敌机脚本未绑定')(s,a,b)
            end
        end
        return 0
    end
    if id==7 then
        local angle,length=tonumber(a.reals[0]),tonumber(a.reals[1]);local p=a.world.position
        local function point(n)return f(p[1]+f(math.cos(angle)*n)),f(p[2]+f(math.sin(angle)*n))end
        local x,y=point(length)
        if x>=184 then length=f(184/f(math.cos(angle)))
        elseif x<=-184 then local mirror=f(angle>0 and f(math.pi)-angle or f(math.pi)+angle);length=f(184/f(math.cos(mirror)))
        elseif y<=32 then length=f(192/f(math.cos(f(angle+f(math.pi/2)))))
        elseif y>=432 then length=f(208/f(math.cos(f(angle-f(math.pi/2)))))end
        x,y=point(length);local r=a.guns.records[0];r.position.x,r.position.y,r.position.z=x,y,p[3]
        local player=assert(s.host.player)();local dx,dy=f(x-player[1]),f(y-player[2]);local period=tonumber(a.integers[1])
        assert(period~=0,'TH11光束场发弹周期为0');local remainder=a.frame%period
        if remainder==0 or f(dx*dx+dy*dy)<576 and(remainder==6 or remainder==3)then B.emit(s.bullets,r,a.bullet_cutoff)end
        local rotation=f(-(angle-f(math.pi)));local sine,cosine=f(math.sin(rotation)),f(math.cos(rotation))
        for i=1,2000 do
            local b=s.bullets.slots[i]
            if b and b.state==1 and b.color==a.integers[0]then
                dx,dy=f(p[1]-b.x),f(p[2]-b.y);local xx,yy=f(dx*cosine-sine*dy),f(dx*sine+dy*cosine)
                if xx<=295 and xx>=0 and yy<=8 and yy>=-8 then B.clear_one(s.bullets,b)end
            end
        end
        return 0
    end
    if id==8 then
        local period=tonumber(a.integers[1]);assert(period~=0,'TH11中继场周期为0')
        if a.frame%period==0 then
            for i=1,2000 do
                local b=s.bullets.slots[i]
                if b and b.state==1 and b.definition.script==0xbf then
                    local r,o=a.guns.records[0],a.guns.local_pos[1]
                    r.position.x,r.position.y,r.position.z=f(b.x+o.x),f(b.y+o.y),f(b.z+o.z)
                    B.emit(s.bullets,r,a.bullet_cutoff)
                end
            end
        end
        return 0
    end
    if id==9 or id==11 then
        -- RuntimeSurfaces::primaryVm与0x4C343C是同一存储，由text.anm脚本81合成。
        OriginalANM.interrupt(s.field_vm,id==9 and 3 or 2)
        if id==11 then OriginalANM.step(s.field_vm,s.scale)end
        return 0
    end
    if id==10 or id==12 then
        OriginalANM.step(s.field_vm,s.scale)
        for i=1,2000 do
            local b=s.bullets.slots[i]
            if b and b.state==1 then
                local inside,color,multiplier
                if id==10 then
                    local dx,dy=f(b.x-a.world.position[1]),f(b.y-a.world.position[2]);local radius=(a.mesh_progress or 0)-32
                    inside=f(dx*dx+dy*dy)<radius*radius;color=inside and(b.color==6 and 1 or b.color==13 and 3 or 0)or(b.color==1 and 6 or b.color==3 and 13 or 2);multiplier=f(1.2)
                else
                    -- 原函数会先写type，再按subtype选择角域；已转换弹也保留该次type写入。
                    local colored=b.color==6 or b.color==1;local reference=tonumber(a.reals[colored and 0 or 1]);local d=f(b.angle-reference)
                    if d>f(math.pi)then d=f(d-f(2*math.pi))elseif d< -f(math.pi)then d=f(d+f(2*math.pi))end
                    inside=math.abs(d)<=a.reals[2];color=inside and(colored and 1 or 0)or(colored and 6 or 2);multiplier=f(1.6)
                    b.kind=colored and 1 or 0;b.definition=types[b.kind]
                end
                if inside~=not not b.converted then
                    if inside then assert(s.host.event)('bullet_sound',24,b.x)end
                    b.converted=inside;B.change(s.bullets,b,inside and 28 or 1,color,true)
                    b.collision_size=inside and f(b.definition.collision_size*multiplier)or b.definition.collision_size
                end
            end
        end
        return 0
    end
    return assert(s.host.actor_callback,'TH11原作对象回调未实现：'..id)(s,a,id)
end
return C
