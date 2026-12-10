-- TH12 SecondaryActorContactHooks 与 StateUpdate 的伤害修正及接触分支。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local H={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function H.sample_points(a)
    local hook=a.damage_hook or 0;local p=a.world.position
    if hook==0 then return{{p[1],p[2],a.extent[1],a.extent[2]}}end
    assert(hook==1,'TH12 对象伤害回调未接入：'..hook)
    local vm=assert(a.animations[0],'TH12 环形伤害回调缺少动画')
    local arc=f(a.life*5.890486240386963/a.total_life+.39269909262657166)
    local theta=V.normalize(f(vm.rotation[3]-arc*.5+arc*.015625));local points={}
    for _=1,31 do
        local x,y=f(math.cos(theta)*vm.scale[2]),f(math.sin(theta)*vm.scale[2])
        points[#points+1]={f(p[1]+x),f(p[2]+y),16,16}
        theta=V.normalize(f(f(arc*.03125)+theta))
    end
    return points,arc
end
function H.damage(a,sample)
    local points,arc=H.sample_points(a)
    if not arc then return sample(unpack(points[1]))end
    a.animations[0].rotation[1]=arc
    local damage=0
    for _,point in ipairs(points)do damage=bit.tobit(damage+sample(unpack(point)))end
    if damage>=30 then
        damage=bit.tobit(trunc(bit.tobit(damage*3-90)/5)+30)
        if damage>=70 then damage=bit.tobit(trunc(bit.tobit(damage-50)/5)+50);if damage>=80 then damage=80 end end
    end
    return damage
end
function H.adjust(a,damage,c,distortion)
    if c.player.state==2 or c.player.state==0 then damage=trunc(damage/5)end
    if c.dialogue then damage=0 end
    local active=bit.band(distortion.flags,1)~=0;local frame=distortion.frame;local special=c.special_active
    local bypass=bit.band(c.flags,4)~=0
    if active and frame>=93 and frame<=99 and(special or c.grace.current~=0 or bit.band(c.flags,2)~=0)and not bypass then damage=trunc(damage/5)end
    if active and frame>=103 and frame<=112 and special and bit.band(a.flags,0x400000)~=0 and not bypass then return 0 end
    if active and bit.band(distortion.flags,0x20)~=0 then damage=trunc(damage/30)end
    return damage
end
function H.contact(a,circle,rotated,graze)
    local function classified(n)if bit.band(a.flags,0x200)~=0 and n==2 and a.frame%3==0 then graze()end end
    local hook=a.contact_hook or 0;local p=a.world.position
    if hook==0 then classified(circle(p,f(a.extent[3]*.5)))
    elseif hook==1 then
        local vm=assert(a.animations[0],'TH12 定向接触回调缺少动画');local theta=vm.rotation[3]
        classified(circle({f(p[1]+f(math.cos(theta)*24)),f(p[2]+f(math.sin(theta)*24)),p[3]},40))
        classified(rotated(p,theta,tonumber(a.reals[0]),tonumber(a.reals[1])))
    else error('TH12 对象接触回调未接入：'..hook)end
end
return H
