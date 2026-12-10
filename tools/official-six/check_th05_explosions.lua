local X=dofile('mod/GAME/original/pc98/th05_explosions.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local function pack(e)return string.char(e.alive,e.age)..w(e.x,e.y,e.rx,e.ry,e.dx,e.dy)..string.char(e.unused,e.angle)end
for series=0,7 do
    local m=X.new();local c={palette_tone=83,palette_changed=0};m.frame=series*19
    for i=0,2 do local e=i<2 and m.small[i]or m.big;e.alive,e.age,e.x,e.y,e.rx,e.ry,e.dx,e.dy,e.unused,e.angle=i%2,i*13,i*601,i*811,i*1234,i*1529,i*71-100,i*83-90,i*31,i*47 end
    for frame=0,1023 do
        local events={};local function out(kind,v)if kind=='mode_rmw'then events[#events+1]='M'elseif kind=='outport'then events[#events+1]='X'..w(v.port,v.value)elseif kind=='sound'then events[#events+1]='e'..w(v)else events[#events+1]=(kind=='tiny16'and't'or's')..w(v.left,v.top,v.pattern)end end
        local b={x=(frame*41+series*113)%6400-128,y=(frame*43+series*197)%6144-128};local b2={x=frame*59%6400-128,y=frame*61%6144-128}
        if frame%128==127 then X.reset(m)end;if frame%7==0 then X.small(m,frame%2==0 and b or b2,math.floor(frame/7)%7-1,out)end;if frame%47==0 then X.big(m,frame%2==0 and b or b2,out)end
        X.render_small(m,c,out);X.render_big(m,c,out)
        local data=pack(m.small[0])..pack(m.small[1])..pack(m.big)..w(m.frame,c.palette_tone)..string.char(c.palette_changed)..w(b.x,b.y,b2.x,b2.y)..table.concat(events);io.write(u32(#data),data)
    end
end
