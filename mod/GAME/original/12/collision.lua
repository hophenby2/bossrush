-- TH12 437810/437980/437A80：矩形、圆形及有方向的激光判定。
-- 命中分类与真正进入中弹状态分开；原作圆/方形在无敌中仍返回1，旋转判定返回0。
local bit=require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local K={}
local function blocked(c)
    local state=c.player.state
    return c.dialogue or state==2 or state==3 or state==4 or bit.band(c.flags,2)~=0
end
local function enter(c)return assert(c.host.contact,'TH12 中弹状态入口未接入')(c)end
function K.circle(c,x,y,radius)
    local p=c.player;local dx,dy=p.x-x,p.y-y;local squared=f(dx*dx+dy*dy)
    local own=p.half_size*2
    if squared>=own*own+radius*radius then
        local margin=math.max(40,f(radius/2.5));local near=own+margin
        return squared>=near*near+radius*radius and 0 or 2
    end
    if blocked(c)then return 0 end
    if c.grace.current<=0 then enter(c)end
    return 1
end
function K.rectangle(c,x,y,width,height)
    local p=c.player;local r=p.half_size
    local function overlaps(left,top,right,bottom)
        return right>f(p.x-r)and bottom>f(p.y-r)and left<f(p.x+r)and top<f(p.y+r)
    end
    if overlaps(f(x-width*.5),f(y-height*.5),f(x+width*.5),f(y+height*.5))then
        if blocked(c)then return 0 end
        if c.grace.current<=0 then enter(c)end
        return 1
    end
    return overlaps(f(x-24),f(y-24),f(x+24),f(y+24))and 2 or 0
end
function K.rotated(c,x,y,theta,width,length)
    local p=c.player;local dx,dy=f(p.x-x),f(p.y-y)
    local sine,cosine=f(math.sin(-theta)),f(math.cos(-theta))
    local lx,ly=f(dx*cosine-sine*dy),f(dx*sine+dy*cosine)
    local radius=p.half_size;local margin=f(radius*16)
    if length<f(lx-margin)or f(ly-margin)>width*.5 or f(lx+margin)<0 or f(ly+margin)<-width*.5 then return 0 end
    if f(lx-radius)>length or f(ly-radius)>width*.5 or f(lx+radius)<0 or f(ly+radius)<-width*.5 then return 2 end
    if blocked(c)or c.grace.current>0 then return 0 end
    enter(c);return 1
end
function K.bullet(c,b)
    if b.collision_round then return K.circle(c,b.x,b.y,b.collision_size)end
    return K.rectangle(c,b.x,b.y,b.collision_size,b.collision_size)
end
return K
