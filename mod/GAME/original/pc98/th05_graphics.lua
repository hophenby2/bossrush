-- master.lib grcg_line、grcg_polygon_cx与make_linework/draw_trapezoidx；仅整数图元。
local M=dofile('mod/GAME/original/pc98/th05_math.lua');local bit=require('bit');local G={}
local Circles=dofile('mod/GAME/original/pc98/th04_circles.lua');local Fill=dofile('mod/GAME/original/pc98/th04_grcg.lua')
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function G.line(q,c,put)
    local ax,ay,bx,by=q.x1,q.y1,q.x2,q.y2
    local function code(x,y)return(x<c.left and 1 or(x>c.right and 2 or 0))+(y<c.top and 8 or(y>c.bottom and 4 or 0))end
    local first,last=code(ax,ay),code(bx,by);if bit.band(first,last)~=0 then return end
    local function cut(x,y,ex,ey,cc)
        if cc==0 then return x,y,cc end;local border
        if bit.band(cc,3)~=0 then border=bit.band(cc,1)~=0 and c.left or c.right;if x==ex then return x,y,cc end
            y,x=M.word(trunc((border-ex)*(y-ey)/(x-ex))+ey),border;if y>=c.top and y<=c.bottom then return x,y,0 end;border=y<c.top and c.top or c.bottom
        else border=bit.band(cc,4)~=0 and c.bottom or c.top end
        if y==ey then return x,y,cc end;x,y=M.word(trunc((border-ey)*(x-ex)/(y-ey))+ex),border;return x,y,x<c.left and 1 or(x>c.right and 2 or 0)
    end
    if bit.bor(first,last)~=0 then ax,ay,first=cut(ax,ay,bx,by,first);if bit.bor(first,last)~=0 then bx,by,last=cut(bx,by,ax,ay,last)end;if bit.bor(first,last)~=0 then return end end
    if ax>bx then ax,bx,ay,by=bx,ax,by,ay end
    local dx,dy,step=bx-ax,math.abs(by-ay),by>=ay and 1 or -1;local steep=dy>dx;local major,minor=steep and dy or dx,steep and dx or dy
    local delta=major~=0 and math.floor(minor*65536/major)or 0;local err=32768
    for i=0,major do put(ax,ay);err=err+delta;local carry=err>=65536;err=err%65536
        if steep then ay=ay+step;if carry then ax=ax+1 end else ax=ax+1;if carry then ay=ay+step end end
    end
end
function G.polygon(points,c,put)
    local n=#points;if n==0 then return end;if n<=2 then return G.line({x1=points[n].x,y1=points[n].y,x2=points[1].x,y2=points[1].y},c,put)end
    local top,bottom,nl,nr=points[n].y,points[n].y,n,n
    for i=n-1,1,-1 do local y=points[i].y;if y==top then nl=i elseif y<top then nl,nr,top=i,i,y elseif y>bottom then bottom=y end end
    if nl==1 and nr==n then nl,nr=n,1 end
    local function edge(index,direction)
        local next=(index-1+direction+n)%n+1;local first,last=points[index],points[next];local dy=last.y-first.y;if dy<1 then dy=dy+1 end
        assert(dy~=0,'TH05原凸多边形边除零');return{index=next,x=first.x*65536+32768,step=trunc(M.word(last.x-first.x)*65536/dy),finish=last.y}
    end
    local left,right=edge(nl,-1),edge(nr,1);local y=top;local budget=0
    while true do
        local finish=math.min(left.finish,right.finish);local final=bottom<=finish;if final then finish=bottom end
        local rows=math.max(1,(final and finish or finish-1)-y+1)
        for i=1,rows do
            local a,b=math.floor(left.x/65536),math.floor(right.x/65536);if a>b then a,b=b,a end
            for x=a,b do put(x,y)end;left.x,right.x=left.x+left.step,right.x+right.step;y=y+1
        end
        if final then return end;y=finish
        if y==left.finish then left=edge(left.index,-1)end;if y==right.finish then right=edge(right.index,1)end
        budget=budget+1;assert(budget<=n*2,'TH05原凸多边形边未返回')
    end
end
function G.circle(q,c,put)return Circles.raster(q.x,q.y,q.radius,c,put)end
function G.circlefill(q,c,put)
    Fill.circlefill(q.x,q.y,q.radius,function(kind,left,right,top)
        if top<c.top or top>c.bottom then return end;left,right=math.max(c.left,left),math.min(c.right,right);for x=left,right do put(x,top)end
    end)
end
return G
