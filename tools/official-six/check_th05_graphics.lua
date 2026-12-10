local G=dofile('mod/GAME/original/pc98/th05_graphics.lua');local P=dofile('mod/GAME/original/pc98/th05_polygon.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local ffi=require('ffi');local bit=require('bit')
local function w(...)local v={...};local a=ffi.new('uint16_t[?]',#v);for i,n in ipairs(v)do a[i-1]=n%65536 end;return ffi.string(a,#v*2)end
local c={left=32,right=415,top=16,bottom=383}
for i=0,8191 do
    local plane=ffi.new('uint8_t[32768]');local function put(x,y)assert(x>=0 and x<640 and y>=0 and y<400,'原图元输出越界');local at=y*80+math.floor(x/8);plane[at]=bit.bor(plane[at],bit.rshift(128,x%8))end
    local kind=i%4;local input
    if kind==0 then
        local x,y=i*97%640-128,i*73%640-128;local a,r=i*19%256,i%560+16;local dx,dy=M.polar(a,r);local sx,sy=M.polar(a+64,i%32+1)
        local points=P.clip({{x=x+sx,y=y+sy},{x=x-sx,y=y-sy},{x=x+dx-sx,y=y+dy-sy},{x=x+dx+sx,y=y+dy+sy}},c);local words={kind,#points};for _,p in ipairs(points)do words[#words+1]=p.x;words[#words+1]=p.y end;input=w(unpack(words));G.polygon(points,c,put)
    elseif kind==1 then local q={x1=i*97%800-80,y1=i*73%560-80,x2=i*131%800-80,y2=i*191%560-80};input=w(kind,q.x1,q.y1,q.x2,q.y2);G.line(q,c,put)
    else local q={x=i*97%800-80,y=i*73%560-80,radius=i%384};input=w(kind,q.x,q.y,q.radius);G[kind==2 and'circle'or'circlefill'](q,c,put)end
    io.write(w(#input),input,ffi.string(plane,32768))
end
