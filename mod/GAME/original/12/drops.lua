-- TH12 412140/EmitSecondaryDrops；每次分配即使没有计数也消耗首次角度随机数。
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local D={}
function D.distribute(effect,position,random,spawn)
    local angle=f(f(random:U32()/2147483648-1)*f(math.pi))
    for kind=1,18 do
        for _=1,effect.values[kind]or 0 do
            local x,y=f(math.cos(angle)*effect.width),f(math.sin(angle)*effect.height)
            local radius=f(.5+.5*f(random:U32()/4294967296))
            local p={f(position[1]+f(x*radius)),f(position[2]+f(y*radius)),position[3]}
            spawn(kind,p,-1.5707963705062866,2.200000047683716)
            local change=f(f(random:U32()/2147483648-1)*f(math.pi))
            angle=V.normalize(f(angle+f(math.pi/2)+change*.25))
        end
    end
    effect.values={}
end
function D.emit(actor,random,spawn)
    local effect,p=actor.effect,actor.world.position
    if effect.id~=0 then spawn(effect.id,p,-1.5707963705062866,2.200000047683716)end
    D.distribute(effect,p,random,spawn);effect.id=0
end
return D
