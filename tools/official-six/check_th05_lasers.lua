-- 正式TH05激光控制/更新与原离散命中函数；保留全32×24字节。
local L=dofile('mod/GAME/original/pc98/th05_lasers.lua');local ffi=require('ffi');local q=dofile(arg[1])
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function record(l)return string.char(l.flag,l.color)..w(l.x,l.y,l.start,l.finish)..string.char(l.angle,l.width)..w(l.speed,l.age,l.active_age,l.shrink_age)..string.char(l.target_width,unpack(l.padding))end
for series,request in ipairs(q)do
    local m=L.new();for i,row in ipairs(request)do for k,n in pairs(row)do m.entities[i-1][k]=n end end
    for frame=0,2047 do
        local events={};local function out(kind,n)assert(kind=='sound');events[#events+1]=w(n)end
        local c={playperf=({0,16,32,48,64,255})[math.floor(frame/37)%6+1],player_x=frame*29%6144,player_y=frame*37%5888,clear_time=frame%101<7 and 20 or 0,zap_frame=frame%173==172 and 1 or 0}
        m.player_hit=0;m.template={flag=0,color=frame%16,x=frame*17%6144,y=frame*23%5888,start=0,finish=0,angle=frame*11%256,width=(frame*7)%256,speed=frame*13%65536-32768,age=0,active_age=frame%97-1,shrink_age=frame%157-1,target_width=0,padding={0,0,0}}
        if frame%3==0 then L.shootout(m,c,out)end
        if frame%5==0 then L.fixed(m,math.floor(frame/5)%32,frame%2==0,out)end
        if frame%7==0 then L.grow(m,math.floor(frame/7)%32,out)end
        if frame%11==0 then L.stop(m,math.floor(frame/11)%32)end
        L.update(m,c,out)
        local body={};for i=0,31 do body[#body+1]=record(m.entities[i])end;body[#body+1]=record(m.template)..string.char(m.player_hit);body[#body+1]=table.concat(events);local data=table.concat(body);io.write(ffi.string(ffi.new('uint32_t[1]',#data),4),data)
    end
end
