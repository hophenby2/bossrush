local L=dofile('mod/GAME/original/pc98/th05_lasers.lua');local M=dofile('mod/GAME/original/pc98/th05_math.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
local function u32(n)return ffi.string(ffi.new('uint32_t[1]',n),4)end
local function record(l)return string.char(l.flag,l.color)..w(l.x,l.y,l.start,l.finish)..string.char(l.angle,l.width)..w(l.speed,l.age,l.active_age,l.shrink_age)..string.char(l.target_width,unpack(l.padding))end
local function polygon(p)local a={'p',w(#p)};for _,v in ipairs(p)do a[#a+1]=w(v.x,v.y)end;return table.concat(a)end
if arg[1]=='--rays'then
    for test=0,4095 do
        local l=L.entity();l.x,l.y,l.start,l.finish,l.angle,l.width=M.word(test*337-32768),M.word(test*419-32768),({-256,0,256,8800})[math.floor(test/8)%4+1],({-128,32,256,8800,13000})[math.floor(test/32)%5+1],test%256,({0,1,2,3,6,8,31,255})[test%8+1]
        local events={};local off=L.ray(l,nil,function(_,p)events[#events+1]=polygon(p)end);local data=string.char(off and 1 or 0)..table.concat(events);io.write(u32(#data),data)
    end;return
end
local m=L.new()
for test=0,2047 do
    local events={};local c={clip=test%2==0 and{left=32,right=415,top=16,bottom=383}or{left=0,right=639,top=0,bottom=399}}
    local function out(kind,v)
        if kind=='grcg_color'then events[#events+1]='c'..string.char(v)
        elseif kind=='laser_circle'then events[#events+1]='f'..w(v.x,v.y,v.radius)
        elseif kind=='laser_line'then events[#events+1]='l'..w(v.x1,v.y1,v.x2,v.y2)
        else events[#events+1]=polygon(v)end
    end
    for i=0,31 do local l=m.entities[i];l.flag,l.color=(test+i)%8,i%16;l.x,l.y=M.word(test*137+i*719-1024),M.word(test*173+i*997-1024);l.start,l.finish=({-256,0,256,8800})[(test+i)%4+1],({-128,32,256,8800,13000})[(math.floor(test/7)+i)%5+1];l.angle,l.width=(test*13+i*31)%256,({0,1,2,3,4,5,6,8,15,27,255})[(test+i)%11+1];l.speed,l.age,l.active_age,l.shrink_age,l.target_width=i*7,i*17,i*23,i*29,i*11%256;l.padding={i*3%256,i*5%256,i*7%256}end
    L.render(m,c,out);local body={};for i=0,31 do body[#body+1]=record(m.entities[i])end;body[#body+1]=w(m.draw_x,m.draw_y,m.endpoint_x,m.endpoint_y)..table.concat(events);local data=table.concat(body);io.write(u32(#data),data)
end
