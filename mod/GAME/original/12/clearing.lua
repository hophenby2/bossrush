-- TH12 40CAA0/40CD00/40D230及414F40/4151F0；保留原始过滤和矩形符号分支。
local bit=require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local B=dofile('mod/GAME/original/12/bullets.lua')
local C={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function subtract(a)
    if bit.band(a.counter_flags,1)~=0 then
        a.scaled_life=bit.tobit(a.scaled_life-99999)
        a.life=bit.tobit(trunc(bit.tobit(a.scaled_life-bit.tobit(a.baseline*7))/7)+a.baseline)
    else a.life=bit.tobit(a.life-99999)end
end
local function item(s,p,emit,spawn)
    if emit and p[1]+2>-192 and p[1]-2<192 and p[2]+2>0 and p[2]-2<448 then spawn(9,p,-1.5707963705062866,.6000000238418579)end
end
function C.actor_circle(s,center,radius,emit,spawn)
    for a in pairs(s.actors)do if bit.band(a.flags,0x800)~=0 then
        local p=a.world.position;local x,y=f(p[1]-center[1]),f(p[2]-center[2]);local reach=f(radius+16)
        if f(x*x+y*y)<=reach*reach then subtract(a);item(s,p,emit,spawn)end
    end end
end
function C.actor_rectangle(s,center,size,emit,spawn)
    local left,right=center[1]-size[1]*.5,center[1]+size[1]*.5
    local top,bottom=center[2]-size[2]*.5,center[2]+size[2]*.5
    for a in pairs(s.actors)do if bit.band(a.flags,0x800)~=0 then
        local p=a.world.position
        -- 4151F0的四个JNE与40CD00的JE相反；正宽高不会进入此分支，负宽高严格取内部。
        if p[1]<left and p[1]>right and p[2]<top and p[2]>bottom then subtract(a);item(s,p,emit,spawn)end
    end end
end
function C.circle(s,p,r,emit,filter,distorted,spawn)
    B.clear(s.bullets,p,r,emit,filter,distorted)
    C.actor_circle(s,p,distorted and f(r/3)or r,emit,spawn)
end
function C.sweep(s,filter,distorted)
    if distorted then return end
    for _,b in pairs(s.bullets.slots)do if b.state~=0 and b.state~=3 and(not filter or b.filter==0)then B.clear_one(s.bullets,b)end end
end
function C.rectangle(s,p,size,emit,spawn)
    local left,right=p[1]-size[1]*.5,p[1]+size[1]*.5;local top,bottom=p[2]-size[2]*.5,p[2]+size[2]*.5
    for _,b in pairs(s.bullets.slots)do
        if b.state~=0 and b.state~=3 and b.filter==0 and b.x>=left and b.x<=right and b.y>=top and b.y<=bottom then
            B.clear_one(s.bullets,b);item(s,{b.x,b.y,b.z},emit,spawn)
        end
    end
    C.actor_rectangle(s,p,size,emit,spawn)
end
return C
