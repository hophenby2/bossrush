-- TH12 的128个自机持续伤害区；SecondaryDamageAreas/436F9E/ComputeSecondaryDamage。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local Motion=dofile('mod/GAME/original/12/actor_motion.lua')
local C=dofile('mod/GAME/original/12/player_shots.lua')
local f=V.f32
local A={}
function A.new()return{slots={}}end
function A.circle(pool,position,radius,scalar,frames,damage)
    local index=1
    while pool.slots[index]and bit.band(pool.slots[index].flags,1)~=0 do index=index+1;if index>128 then return end end
    local m=Motion.new();m.position={unpack(position)}
    local time={};C.reset_timer(time,frames)
    local a={flags=3,radius=f(radius),scalar=f(scalar),angle=0,angular_speed=0,width=0,height=0,motion=m,
        time=time,damage=damage,accumulated=0,limit=999999,period=4};pool.slots[index]=a;return a
end
function A.update(pool,scale)
    for _,a in ipairs(pool.slots)do if bit.band(a.flags,1)~=0 then
        Motion.advance(a.motion);Motion.compose(a.motion)
        a.radius=f(a.radius+a.scalar);a.angle=f(a.angle+a.angular_speed)
        C.tick_timer(a.time,f(scale or 1),-1)
        if a.time.current<=0 then a.flags=bit.band(a.flags,bit.bnot(1))end
    end end
end
function A.sample(pool,x,y,width,height)
    local damage=0
    for _,a in ipairs(pool.slots)do
        if bit.band(a.flags,1)~=0 and not(a.time.current~=a.time.previous and a.time.current%a.period==0)then
            local px,py=a.motion.position[1],a.motion.position[2];local inside
            if bit.band(a.flags,2)~=0 then inside=f((px-x)^2+(py-y)^2)<=a.radius*a.radius
            elseif a.angle==0 then inside=not(f(x+width*.5)<px-a.width*.5 or f(x-width*.5)>px+a.width*.5 or f(y+height*.5)<py-a.height*.5 or f(y-height*.5)>py+a.height*.5)
            else
                local dx,dy=f(x-px),f(y-py);local si,co=f(math.sin(-a.angle)),f(math.cos(-a.angle))
                local qx,qy=f(dx*co-dy*si),f(dy*co+dx*si)
                inside=not(qx+width*.5 < -a.width*.5 or qx-width*.5>a.width*.5 or qy+height*.5 < -a.height*.5 or qy-height*.5>a.height*.5)
            end
            if inside then
                damage=bit.tobit(damage+a.damage);a.accumulated=bit.tobit(a.accumulated+a.damage)
                if a.accumulated>=a.limit then a.damage=0 end
            end
        end
    end
    return damage
end
return A
