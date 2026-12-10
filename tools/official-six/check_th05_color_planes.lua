local R=dofile('mod/GAME/original/pc98/th05_raster.lua');local P=dofile('mod/GAME/original/pc98/th05_polygon.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local ffi,bit=require('ffi'),require('bit')
local function w(...)local v={...};local a=ffi.new('uint16_t[?]',#v);for i,n in ipairs(v)do a[i-1]=n%65536 end;return ffi.string(a,#v*2)end
local r=R.new({options={},assets={}});r.access=0;local world={draw_foreground=true};local clip=r.clip
for i=0,1023 do
 for byte=0,32767 do for x=0,7 do local color=0;for p=0,3 do if bit.band((byte*29+p*37+i*11)%256,bit.rshift(128,x))~=0 then color=color+2^p end end;r.pages[0][byte*8+x]=color end end
 r.mode=192+math.floor(i/4)%16;for p=0,3 do r.tiles[p]=(i*13+p*53)%256 end
 local kind=i%4;local input
 if kind==0 then
  local x,y=i*97%640-128,i*73%640-128;local a,rad=i*19%256,i%560+16;local dx,dy=M.polar(a,rad);local sx,sy=M.polar(a+64,i%32+1)
  local points=P.clip({{x=x+sx,y=y+sy},{x=x-sx,y=y-sy},{x=x+dx-sx,y=y+dy-sy},{x=x+dx+sx,y=y+dy+sy}},clip);local words={kind,#points};for _,p in ipairs(points)do words[#words+1]=p.x;words[#words+1]=p.y end;input=w(unpack(words));R.request(r,world,'laser_polygon',points)
 elseif kind==1 then local q={x1=i*97%800-80,y1=i*73%560-80,x2=i*131%800-80,y2=i*191%560-80};input=w(kind,q.x1,q.y1,q.x2,q.y2);R.request(r,world,'line',q)
 else local q={x=i*97%800-80,y=i*73%560-80,radius=i%384};input=w(kind,q.x,q.y,q.radius);R.request(r,world,kind==2 and'circle'or'circlefill',q)end
 local planes=ffi.new('uint8_t[?]',32768*4)
 for byte=0,32767 do for x=0,7 do local color=tonumber(r.pages[0][byte*8+x]);for p=0,3 do if bit.band(color,2^p)~=0 then local at=p*32768+byte;planes[at]=bit.bor(planes[at],bit.rshift(128,x))end end end end
 io.write(w(#input),input,ffi.string(planes,32768*4))
end
