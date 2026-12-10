local N=dofile('mod/GAME/original/pc98/th05_pointnums.lua');local C=dofile('mod/GAME/original/pc98/th05_circles.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
for series=0,3 do
    local n=N.new();local c=C.new();N.initialize(n)
    for i=0,279 do local e=n.entities[i];e.flag,e.age,e.x,e.y,e.previous_y,e.width,e.padding=i%4,i*13%256,i*37%6144,i*43%5888-128,i*31,(i%5+2)*8,i*7%256;e.digits={i%10,(i+1)%10,(i+2)%10,(i+3)%10,(i+4)%10}end
    for i=0,7 do local e=c.entities[i];e.flag,e.age,e.x,e.y,e.radius,e.delta=i%4,i*53%256,i*41,i*47,i*71-128,i%2==0 and 8 or -8 end
    for frame=0,511 do
        local events={};local ctx={scroll_active=math.floor(frame/19)%2,scroll_line=frame%400}
        local function out(kind,v)
            if kind=='grcg_tiles'then for _,b in ipairs(v)do events[#events+1]='o'..w(0x7e,b)end
            elseif kind=='pointnum_digit'then events[#events+1]='p'..w(v.top,v.left,v.digit)
            elseif kind=='grcg_color'then events[#events+1]='c'..string.char(v)
            else events[#events+1]='r'..w(v.x,v.y,v.radius)end
        end
        for j=0,(frame<16 and 19 or 1)do N.add(n,frame*71%6400-128,frame*89%6144-128,(frame*1021+j*139+series)%65536,(j+frame)%2~=0)end
        if frame%3==0 then C.add(c,frame*79%8192-1024,frame*97%8192-1024,frame%2~=0)end
        N.update(n);C.update(c)
        if frame%4==0 then N.render(n,ctx,out);c.color=(frame+series)%16;C.render(c,out)end
        local width,height=N.invalidate(n,91,function(v)events[#events+1]='t'..w(v.x,v.y,v.width,v.height)end)
        local body={}
        for i=0,279 do local e=n.entities[i];body[#body+1]=string.char(e.flag,e.age)..w(e.x,e.y,e.previous_y,e.width)..string.char(unpack(e.digits))..string.char(e.padding)end
        for i=0,7 do local e=c.entities[i];body[#body+1]=string.char(e.flag,e.age)..w(e.x,e.y,e.radius,e.delta)end
        body[#body+1]=string.char(n.white,n.yellow)..w(n.first_yellow and 0x9f04+n.first_yellow*16 or 0,width,height)
        for _,i in ipairs(n.alive)do body[#body+1]=w(0x9f04+i*16)end;body[#body+1]=w(0);body[#body+1]=table.concat(events)
        local data=table.concat(body);io.write(u32(#data),data)
    end
end
