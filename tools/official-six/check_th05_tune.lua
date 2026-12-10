-- 直接处理与原MAIN相同的输入模板，每项完整返回14字节。
local T=dofile('mod/GAME/original/pc98/th05_tune.lua');local ffi=require('ffi')
local values={0,1,2,3,6,127,254,255};local performances={0,16,24,25,31,32,37,38,48,58,64,255}
for rank=0,4 do for _,perf in ipairs(performances)do for group=0,255 do for v=0,7 do
    local b={spawn_type=values[v+1],pattern=31,x=-123,y=321,group=group,special_motion=255,spread=values[v+1],spread_delta=values[(v+2)%8+1],stack=values[(v+4)%8+1],stack_delta=values[(v+6)%8+1],angle=253,speed=42}
    T.apply(b,rank,perf)
    io.write(string.char(b.spawn_type,b.pattern),ffi.string(ffi.new('int16_t[2]',{b.x,b.y}),4),string.char(b.group,b.special_motion,b.spread,b.spread_delta,b.stack,b.stack_delta,b.angle,b.speed))
end end end end
