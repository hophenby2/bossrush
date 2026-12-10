-- 原小玉/大玉/聚集16槽全部失效请求与最后共享矩形。
local B=dofile('mod/GAME/original/pc98/th05_bullets.lua');local G=dofile('mod/GAME/original/pc98/th05_gather.lua');local ffi=require('ffi')
local function w(...)local a={...};local p=ffi.new('uint16_t[?]',#a);for i,n in ipairs(a)do p[i-1]=n%65536 end;return ffi.string(p,#a*2)end
for test=0,2047 do
    local b,g=B.new(),G.new();b.clear_time=test%3==0 and 20 or 0;b.zap_frame=test%7==0 and 1 or 0
    for i=0,399 do local e=b.entities[i];e.flag=(test+i)%4;e.phase=(test*3+i)%21;e.px=B.math.word(i*919+test*137);e.py=B.math.word(i*727-test*127)end
    for i=0,15 do local e=g.entities[i];e.flag=(test+i)%4;e.radius=B.math.word(test*887+i*1281);e.px=B.math.word(i*1231+test*23);e.py=B.math.word(i*1711-test*31)end
    local events={};local width,height=B.invalidate(b,g,function(x,y,width,height)events[#events+1]=w(x,y,width,height)end)
    local body=w(width,height,#events)..table.concat(events);io.write(ffi.string(ffi.new('uint32_t[1]',#body),4),body)
end
