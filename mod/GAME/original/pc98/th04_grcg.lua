-- TH04 port64/grcg_raster.cpp及yuuka5_render.cpp：WORD范围裁剪与实心圆，N0zoM1z0 MIT。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local G={}
function G.point(x,y)return x>=32 and x<=415 and y>=16 and y<=383 end
function G.hline(left,right,y)
    if(y-16)%65536>367 then return end;local lower,upper=V.wrap(left-32),V.wrap(right-32)
    if lower<0 and upper<0 then return end;if lower>upper then lower,upper=upper,lower end
    lower,upper=math.max(0,lower),math.min(383,upper);if V.wrap(upper-lower)<0 then return end;return lower+32,upper+32,y
end
function G.circlefill(x,y,radius,sink)
    radius=radius%65536;if radius==0 then sink(0,x,x,y);return end
    local px,py,error=radius,0,V.wrap(radius)
    local function span(half,offset)sink(1,V.wrap(x-half),V.wrap(x+half),V.wrap(y+offset))end
    repeat
        span(px,-py);span(px,py);error=V.wrap(error-(py*2+1))
        if error<0 then span(py,-px);span(py,px);px=(px-1)%65536;error=V.wrap(error+px*2)end
        py=(py+1)%65536
    until px<py
end
function G.disc(x,y,radius,put)
    G.circlefill(x,y,radius,function(kind,left,right,top)
        if kind==0 then if G.point(left,top)then put(left,top)end
        else local a,b=G.hline(left,right,top);if a then for col=a,b do put(col,top)end end end
    end)
end
function G.range(first,last,origin,length)
    if first>last then first,last=last,first end;local lower,upper=V.wrap(first-origin),V.wrap(last-origin)
    if upper<0 then return end;if lower<0 then lower=0 end;upper=math.min(length,upper);if V.wrap(upper-lower)<0 then return end;return lower+origin,upper+origin
end
function G.rectangle(x,y,ex,ey,put)
    local left,right=G.range(x,ex,32,383);if not left then return end;local top,bottom=G.range(y,ey,16,367);if not top then return end
    for row=top,bottom do for col=left,right do put(col,row)end end
end
function G.vertical(x,first,last,put)
    if x<32 or x>415 then return end;local top,bottom=G.range(first,last,16,367);if not top then return end;for row=top,bottom do put(x,row)end
end
return G
