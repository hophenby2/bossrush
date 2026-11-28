-- 读取锁定的 Sub 原实现作为参考；不加载游戏、不访问存档或设备。
local sourceRoot=assert(arg[1],'需要锁定的 Sub 源码目录')
local output=assert(arg[2],'需要本机报告目录')
local reference={ObjTable=function() return {} end}
local saved=package.loaded.lstg
package.loaded.lstg=reference
assert(loadfile(sourceRoot..'/engine/embedded-script/luastg/math.lua'))()
assert(loadfile(sourceRoot..'/engine/embedded-script/luastg/GameObject.lua'))()
package.loaded.lstg=saved
local api={}
assert(loadfile('android/lua/sub_math.lua'))()(function(k,v) api[k]=v end)
local function equal(a,b)
    assert(a==b or a~=a and b~=b,'Sub 数值结果不同：'..tostring(a)..' / '..tostring(b))
    if a==0 then assert(1/a==1/b,'零的符号改变') end
end
local angles={0,-0.,1,-1,30,45,90,180,270,360,-360,1e6,-1e6,1e9,-1e9,math.huge,-math.huge,0/0}
for _,x in ipairs(angles) do
    for _,name in ipairs({'sin','cos','tan','atan'}) do equal(api[name](x),reference[name](x)) end
    local s,c=api.sincos(x);equal(s,reference.sin(x));equal(c,reference.cos(x))
end
for _,x in ipairs({-1,-.9,-0.,0,.2,1,2,0/0}) do
    equal(api.asin(x),reference.asin(x));equal(api.acos(x),reference.acos(x))
end
for _,y in ipairs({-1,-0.,0,1,math.huge}) do for _,x in ipairs({-1,-0.,0,1,math.huge}) do
    equal(api.atan2(y,x),reference.atan2(y,x))
end end
local points={{{x=-2,y=9},{x=17,y=-3}},{{x=-2,y=9},17,-3},{-2,9,{x=17,y=-3}},{-2,9,17,-3},{{x=0,y=0},0,0}}
for _,p in ipairs(points) do
    equal(api.Dist(unpack(p)),reference.Dist(unpack(p)))
    equal(api.Angle(unpack(p)),reference.Angle(unpack(p)))
end
assert(api.SetV==nil and api.GetV==nil,'数学适配不应额外改写对象速度接口')
local util=require('jit.util')
local native=assert(package.loadlib(output..'/android_math_reference.dll','luaopen_android_math_reference'))()
assert(type(native)=='table','未取得本机 Lua C API')
assert(debug.getinfo(native.sin).what=='C' and not util.funcinfo(native.sin).ffid)
assert(util.funcinfo(math.sin).ffid,'数学内建函数没有 LuaJIT 快速函数编号')
local function exercise(f,frames)
    local sum=0
    for frame=1,frames do for i=1,2048 do
        local angle=(i*7+frame*.37)%720-360
        local x,y=f.cos(angle)*3.7,f.sin(angle)*3.7
        local alpha=f.sin((i%31+frame*.21)*7)
        sum=sum+x*.1+y*.2+alpha*.3+f.atan2(y,x)*.01
    end end
    return sum
end
local function measure(f)
    jit.flush();exercise(f,8)
    local times={};local value
    for i=1,5 do
        collectgarbage('collect');local start=os.clock();value=exercise(f,120);times[i]=(os.clock()-start)*1000
    end
    table.sort(times);return times[3],times,value
end
local old,oldTimes,oldValue=measure(native)
local new,newTimes,newValue=measure(api)
local official,officialTimes,officialValue=measure(reference)
equal(newValue,officialValue)
local result={scope='本机 x64 LuaJIT 普通 C 数学入口与 Sub Lua 入口对照；不是 Android 实测',
    version=jit.version,arch=jit.arch,states=2048,frames=120,rounds=5,
    old_median_ms=old,new_median_ms=new,sub_median_ms=official,speedup=old/new,
    old_times_ms=oldTimes,new_times_ms=newTimes,sub_times_ms=officialTimes,
    angle_precision_error=math.abs(native.sin(1e9)-reference.sin(1e9))}
local f=assert(io.open(output..'/sub-math-result.lua','wb'))
for _,name in ipairs({'old_median_ms','new_median_ms','sub_median_ms','speedup','angle_precision_error'}) do
    f:write(name,'=',tostring(result[name]),'\n')
end
f:close()
print(('PASS Sub 三角函数、角度/距离重载与 sincos 双返回值；本机旧 C %.2f ms / 新 Lua %.2f ms / Sub %.2f ms，%.2fx'):format(old,new,official,result.speedup))
print(('旧换算常量在 1e9 度的 sin 偏差 %.9g；%s / %s，非 Android 实测'):format(result.angle_precision_error,jit.version,jit.arch))
