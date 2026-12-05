-- THMHJ/Barrage.cs 的 VolumeJudge。坐标、旋转、整数矩形及边缘推挤均使用原作口径。
local M={}
local abs,sqrt=math.abs,math.sqrt
local function trunc(x) return x<0 and math.ceil(x) or math.floor(x) end
local function contains(x,y,left,top,w,h)
    return x>=left and x<left+w and y>=top and y<top+h
end
local function intersect(px,py,dx,dy,x,y,w,h)
    local cross=dx*h-dy*w
    if cross*cross>.0001*(dx*dx+dy*dy)*(w*w+h*h) then
        local t=((x-px)*h-(y-py)*w)/cross
        if t>=0 and t<=1 then return px+t*dx,py+t*dy end
    end
end
function M.judge(profile,s,bpx,bpy,px,py,degree)
    local ca,sa=cos(degree),sin(degree)
    local dx,dy=px-s.fx,py-s.fy
    local x,y=dx*ca+dy*sa,dy*ca-dx*sa
    dx,dy=bpx-s.fx,bpy-s.fy
    local bx,by=dx*ca+dy*sa,dy*ca-dx*sa
    local ws,hs=s.wscale,s.hscale
    local w,h=trunc(profile[13]*abs(ws)),trunc(profile[14]*abs(hs))
    local left=trunc((profile[11]+(ws>0 and 0 or profile[13])-profile[5])*ws)
    local top=trunc((profile[12]+(hs>0 and 0 or profile[14])-profile[6])*hs)
    if not contains(x,y,left,top,w,h) then return false,px,py end
    local percent=profile[15]/100
    local cx,cy=left+math.floor(w/2),top+math.floor(h/2)
    if contains(x,y,trunc((left-cx)*percent+cx),trunc((top-cy)*percent+cy),trunc(w*percent),trunc(h*percent)) then
        return true,px,py
    end
    local oldx,oldy=s.previousX or s.fx,s.previousY or s.fy
    dx,dy=oldx-s.fx,oldy-s.fy
    local vx,vy=-(dx*ca+dy*sa),-(dy*ca-dx*sa)
    local mx,my=vx+x-bx,vy+y-by
    local length=sqrt(mx*mx+my*my)
    if length>0 and length<=10 then mx,my=mx/length*10,my/length*10 end
    local speed=sqrt(vx*vx+vy*vy)
    local nx,ny=bpx,bpy
    local function edge(ex,ey,ew,eh,ox,oy)
        local ix,iy=intersect(bx,by,mx,my,ex,ey,ew,eh)
        if ix then
            ix,iy=ix+speed*ox,iy+speed*oy
            nx,ny=ix*ca-iy*sa+s.fx,iy*ca+ix*sa+s.fy
        end
    end
    edge(left-4,top,w+4,0,0,-1)
    edge(left-4,top+h,w+4,0,0,1)
    edge(left,top-4,0,h+4,-1,0)
    edge(left+w,top-4,0,h+4,1,0)
    return false,nx,ny
end
return M
