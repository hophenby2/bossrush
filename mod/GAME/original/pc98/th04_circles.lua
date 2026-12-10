-- TH04 port64/circles.cpp，N0zoM1z0 MIT：16槽圆环与原GRCG中点光栅。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local C={}
local function trunc(n)local x=n<0 and math.ceil(n)or math.floor(n);return x==0 and 0 or x end
function C.new()
    local s={entities={},color=0}
    for i=0,15 do s.entities[i]={flag=0,age=0,x=0,y=0,radius=0,delta=0}end
    return s
end
function C.add(s,x,y,growing)
    for i=0,15 do local e=s.entities[i]
        if e.flag==0 then
            e.flag,e.age=1,0;e.x,e.y=V.wrap(trunc(x/16)+32),V.wrap(trunc(y/16)+16)
            e.radius,e.delta=growing and 4 or 132,growing and 8 or -8;return true
        end
    end
    return false
end
function C.update(s)
    for i=0,15 do local e=s.entities[i]
        if e.flag==2 then e.flag=0 end
        if e.flag==1 then e.radius=V.wrap(e.radius+e.delta);e.age=(e.age+1)%256;if e.age>16 then e.flag=2 end end
    end
end
function C.raster(cx,yc,radius,clip,put)
    clip=clip or{left=0,top=0,right=639,bottom=399}
    if radius%65536==0 then return end
    local x,y=V.wrap(radius),0;local error=x
    local cy,height=V.wrap(yc-clip.top),V.wrap(clip.bottom-clip.top)
    local sub,add=function(a,b)return V.wrap(a-b)end,function(a,b)return V.wrap(a+b)end
    if sub(cy,x)>height or add(cy,x)<0 or sub(cx,x)>clip.right or add(cx,x)<clip.left then return end
    local inside=sub(cy,x)>=0 and add(cy,x)<=height and sub(cx,x)>=clip.left and add(cx,x)<=clip.right
    local function pixel(px,py)
        if px>=clip.left and px<=clip.right and py>=0 and py<=height then put(px,V.wrap(py+clip.top))end
    end
    local function four(dx,dy)
        local top,bottom=sub(cy,dy),add(cy,dy)
        if inside or dy~=0 then pixel(sub(cx,dx),top);pixel(add(cx,dx),top)end
        if inside or bottom<height then pixel(sub(cx,dx),bottom);pixel(add(cx,dx),bottom)end
    end
    repeat
        four(x,y);if x~=y or inside then four(y,x)end
        error=V.wrap(error-y-1);error=V.wrap(error-y)
        if error<0 then x=V.wrap(x-1);error=V.wrap(error+x);error=V.wrap(error+x)end
        y=V.wrap(y+1)
    until x<y
end
return C
