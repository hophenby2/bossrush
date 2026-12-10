-- TH16 403EC0/404220：有限线段和无限直线交点，保留平行/共线门及失败时的原输出。
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local pi,tau=f(math.pi),f(2*math.pi)
local C={}
local function angle_diff(a,b)
    if f(a-b)>pi then return V.normalize(f(a-f(b+tau)))end
    if f(b-a)>pi then return V.normalize(f(a-f(b-tau)))end;return V.normalize(f(a-b))
end
local function solve(x1,y1,s1,b1,v1,x2,y2,s2,b2,v2,old)
    if not v1 then
        if not v2 then local delta,denom=f(b2-b1),f(s1-s2);return{x=f(delta/denom),y=f(f(f(delta*s1)/denom)+b1)},1 end
        return{x=x2,y=f(f(s1*x2)+b1)},1
    end
    if v2 then if math.abs(f(x1-x2))<f(.001)then return{x=x1,y=y1},1 end;return{x=old.x,y=old.y},0 end
    return{x=x1,y=f(f(s2*x1)+b2)},1
end
local function crosses(x1,y1,x2,y2,x3,y3,x4,y4)
    local c1=f(f(f(y3-y1)*f(x1-x2))+f(f(x1-x3)*f(y1-y2)))
    local c2=f(f(f(y4-y1)*f(x1-x2))+f(f(x1-x4)*f(y1-y2)))
    if f(c2*c1)>0 then return false end
    if c1==0 and c2==0 then
        if x1>x2 then x1,x2,y1,y2=x2,x1,y2,y1 end;if x3>x4 then x3,x4,y3,y4=x4,x3,y4,y3 end
        return x4>=x1 and y4>=y1 and x2>=x3 and y2>=y3
    end
    local c3=f(f(f(x3-x1)*f(y3-y4))+f(f(y1-y3)*f(x3-x4)))
    local c4=f(f(f(x3-x2)*f(y3-y4))+f(f(y2-y3)*f(x3-x4)))
    return not(f(c3*c4)>0)
end
function C.segment(x1,y1,x2,y2,x3,y3,x4,y4,old)
    old=assert(old,'TH16线段交点必须提供失败时保留的坐标')
    if not crosses(x1,y1,x2,y2,x3,y3,x4,y4)then return{x=tonumber(old.x),y=tonumber(old.y)},0 end
    local dx1,dx2=f(x2-x1),f(x4-x3);local v1,v2=math.abs(dx1)<f(.01),math.abs(dx2)<f(.01)
    local s1,b1,s2,b2=0,x1,0,x3
    if not v1 then s1=f(f(y2-y1)/dx1);b1=f(y1-f(f(f(y2-y1)*x1)/dx1))end
    if not v2 then s2=f(f(y4-y3)/dx2);b2=f(y3-f(f(f(y4-y3)*x3)/dx2))end
    return solve(x1,y1,s1,b1,v1,x3,y3,s2,b2,v2,old)
end
function C.line(x1,y1,angle1,pos2,angle2)
    local x2,y2=pos2.x,pos2.y;local d=angle_diff(V.normalize(angle1),V.normalize(angle2))
    if math.abs(d)<f(.001)or math.abs(angle_diff(d,pi))<f(.001)then return{x=x1,y=y1},0 end
    -- 原4054D0同样以x87 sincosmul完成乘法，然后写回float。
    local dx1,dy1=f(math.cos(angle1)*10),f(math.sin(angle1)*10)
    local dx2,dy2=f(math.cos(angle2)*10),f(math.sin(angle2)*10)
    local v1,v2=math.abs(dx1)<f(.01),math.abs(dx2)<f(.01);local s1,b1,s2,b2=0,x1,0,x2
    if not v1 then s1=f(dy1/dx1);b1=f(y1-f(s1*x1))end
    if not v2 then s2=f(dy2/dx2);b2=f(y2-f(s2*x2))end
    return solve(x1,y1,s1,b1,v1,x2,y2,s2,b2,v2,{x=x1,y=y1})
end
function C.circle_rect(rx,ry,width,height,angle,cx,cy,radius)
    local dx,dy=f(cx-rx),f(cy-ry);local s,c=f(math.sin(-angle)),f(math.cos(-angle))
    local x,y=f(f(dx*c)-f(dy*s)),f(f(dx*s)+f(dy*c));local hw,hh=f(width*.5),f(height*.5)
    if f(hw+radius)>=math.abs(x)and math.abs(y)<=hh or hw>=math.abs(x)and math.abs(y)<=f(hh+radius)then return 1 end
    local square=f(radius*radius)
    for _,q in ipairs({{f(x-hw),f(y-hh)},{f(x+hw),f(y-hh)},{f(x-hw),f(y+hh)},{f(x+hw),f(y+hh)}})do
        if square>f(f(q[1]*q[1])+f(q[2]*q[2]))then return 1 end
    end;return 0
end
local function rotate(x,y,angle)
    local s,c=f(math.sin(angle)),f(math.cos(angle))
    return f(f(x*c)-f(y*s)),f(f(y*c)+f(x*s))
end
local function corners(x,y,w,h,angle)
    local hw,hh=f(w*.5),f(h*.5);local out={{-hw,-hh},{-hw,hh},{hw,hh},{hw,-hh}}
    for _,p in ipairs(out)do if angle~=0 then p[1],p[2]=rotate(p[1],p[2],angle)end;p[1],p[2]=f(p[1]+x),f(p[2]+y)end;return out
end
function C.points_in_rect(x,y,w,h,angle,points)
    local hw,hh=f(w*.5),f(h*.5)
    for _,p in ipairs(points)do
        local dx,dy=f(p[1]-x),f(p[2]-y);if angle~=0 then dx,dy=rotate(dx,dy,-angle)end
        if hw>=math.abs(dx)and math.abs(dy)<=hh then return 1 end
    end;return 0
end
function C.rect_rect(x1,y1,w1,h1,a1,x2,y2,w2,h2,a2)
    local dx,dy=f(x1-x2),f(y1-y2);local hw1,hh1,hw2,hh2=f(w1*.5),f(h1*.5),f(w2*.5),f(h2*.5)
    local distance=f(math.sqrt(f(f(dx*dx)+f(dy*dy))))
    if distance>=f(f(math.sqrt(f(f(hh1*hh1)+f(hw1*hw1))))+f(math.sqrt(f(f(hw2*hw2)+f(hh2*hh2)))))then return 0 end
    local p,q=corners(x1,y1,w1,h1,a1),corners(x2,y2,w2,h2,a2)
    if C.points_in_rect(x1,y1,w1,h1,a1,q)==1 or C.points_in_rect(x2,y2,w2,h2,a2,p)==1 then return 1 end
    for i=1,4 do for j=1,4 do
        local r,s=p[i%4+1],q[j%4+1]
        if crosses(p[i][1],p[i][2],r[1],r[2],q[j][1],q[j][2],s[1],s[2])then return 1 end
    end end;return 0
end
function C.line_rect(pos,line_angle,x,y,w,h,rect_angle)
    -- 原404600测试直线角是否为零，再决定是否按矩形角旋转四角。
    local points=corners(x,y,w,h,line_angle~=0 and rect_angle or 0)
    local s,c=f(math.sin(line_angle)),f(math.cos(line_angle));local dx,dy=f(f(1000*c)-f(0*s)),f(f(0*c)+f(1000*s))
    local x1,y1,x2,y2=f(pos.x-dx),f(pos.y-dy),f(pos.x+dx),f(pos.y+dy);local hits={}
    for i=1,4 do
        local a,b=points[i],points[i%4+1];local hit,result=C.segment(x1,y1,x2,y2,a[1],a[2],b[1],b[2],{x=0,y=0})
        if result~=0 then hits[#hits+1]=hit;if #hits==2 then break end end
    end
    if #hits==0 then return nil,nil,0 end
    if #hits==1 then return hits[1],{x=hits[1].x,y=hits[1].y},1 end
    local function distance(hit)local x,y=f(x1-hit.x),f(y1-hit.y);return f(f(x*x)+f(y*y))end
    if distance(hits[1])<distance(hits[2])then return hits[1],hits[2],1 end;return hits[2],hits[1],1
end
return C
