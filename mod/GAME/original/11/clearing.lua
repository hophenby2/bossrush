-- TH11 SecondaryClearing/SecondaryActorHorizontalBand/StageAuxiliaryRadiusActors。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local A=dofile('mod/GAME/original/11/actor.lua')
local B=dofile('mod/GAME/original/11/bullets.lua')
local L=dofile('mod/GAME/original/11/lasers.lua')
local f=V.f32
local Q={}
local function reduced(s,radius)
    return s.spell_active and s.spell_phase>=0x9e and s.spell_phase<=0xa1 and f(radius/3)or radius
end
local function visible(p)return not(p[1]+2<=-192 or p[1]-2>=192 or p[2]+2<=0 or p[2]-2>=448)end
local function actor_effect(s,a,effects,retaliation)
    local p=a.world.position
    if visible(p)then
        if retaliation then retaliation(p,V.normalize(f(a.world.angle+f(math.pi))))end
        if effects then assert(s.host.event('actor_clear_drop',a,8)==true,'TH11敌机消弹掉落未接入')end
    end
end
function Q.all(s,effects,filter)
    if not(s.spell_active and s.spell_phase>=0x9e and s.spell_phase<=0xa1)then B.clear(s.bullets,nil,nil,nil,filter,false)end
    L.clear(s.lasers,effects,filter)
end
function Q.radius(s,position,radius,effects,filter,protect,retaliation)
    local rr=reduced(s,radius)
    if not retaliation then B.clear(s.bullets,rr,position,nil,filter,effects)
    else
        for i=1,2000 do local b=s.bullets.slots[i]
            if b and b.state~=0 and b.state~=3 and b.group==0 then
                local dx,dy=f(b.x-position[1]),f(b.y-position[2]);local expanded=f((b.collision_size or b.definition.collision_size)*.5+rr)
                if not(f(dx*dx+dy*dy)>f(expanded*expanded))then
                    B.clear_one(s.bullets,b);local p={b.x,b.y,b.z}
                    if visible(p)then
                        retaliation(p,V.normalize(f(b.angle+f(math.pi))))
                        if effects then assert(s.bullets.host.event('drop',b,8)==true)end
                    end
                end
            end
        end
    end
    local node=s.head
    while node do
        local a=node.actor;local p=a.world.position
        if bit.band(a.flags,0x800)~=0 then
            local dx,dy=f(p[1]-position[1]),f(p[2]-position[2]);local expanded=f(rr+16)
            if f(dx*dx+dy*dy)<=f(expanded*expanded)then A.subtract_life(a,99999);actor_effect(s,a,effects,retaliation)end
        end
        node=node.next
    end
    L.clear_radius(s.lasers,position,radius,(effects and 1 or 0)+(retaliation and 2 or 0),protect)
end
function Q.band(s,position,halfWidth,effects)
    halfWidth=reduced(s,halfWidth)
    for i=1,2000 do local b=s.bullets.slots[i]
        if b and b.state~=0 and b.state~=3 and b.group==0 and b.x>=position[1]-halfWidth and b.x<=position[1]+halfWidth and b.y<=position[2]then
            B.clear_one(s.bullets,b)
            if effects and visible({b.x,b.y})then assert(s.bullets.host.event('drop',b,8)==true)end
        end
    end
    local node=s.head
    while node do
        local a=node.actor;local p=a.world.position
        if bit.band(a.flags,0x800)~=0 and p[1]>position[1]-halfWidth and p[1]<position[1]+halfWidth and p[2]<position[2]then
            A.subtract_life(a,99999);actor_effect(s,a,effects)
        end
        node=node.next
    end
end
return Q
