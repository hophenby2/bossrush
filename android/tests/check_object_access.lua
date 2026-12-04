-- 在同一 LuaJIT / C 存储夹具中核对属性口径、回收换槽、错误回退和可编译性。
local directory,mode=assert(arg[1]),assert(arg[2])
require('jit.opt').start(3,'maxtrace=8192','maxside=1024','maxmcode=16384')
local native=assert(package.loadlib(directory..'/android_object_fixture.dll','luaopen_android_object_fixture'))()
if mode=='ffi_legacy' then
    local access=native.AndroidObjectAccess
    native.AndroidObjectAccess=function()
        local a,b,c,d,e,f,g=access();return a,b,c,d,e,f,g
    end
end
local fast={}
assert(loadfile('android/lua/object_access.lua'))()(native,function(k,v) fast[k]=v end)
local objects=native.AndroidObjectAccess()
local o=native.MakeObject(0)
local function same(a,b) assert(a==b or a~=a and b~=b,tostring(a)..' ~= '..tostring(b)) end
for _,key in ipairs({'x','y','vx','vy','ax','ay','rot','omiga','hscale','vscale'}) do
    for _,value in ipairs({0,-0,1/3,-1/3,1e8,1e-30,math.huge,-math.huge,0/0}) do
        native.SetAttr(o,key,value);local expected=native.GetAttr(o,key)
        fast.SetAttr(o,key,value);same(fast.GetAttr(o,key),expected)
    end
    fast.SetAttr(o,key,'0.375');same(fast.GetAttr(o,key),native.GetAttr(o,key))
    assert(not pcall(fast.SetAttr,o,key,{}),'错误数值参数被吞掉')
end
for _,key in ipairs({'hide','bound','navi','colli'}) do
    for _,value in ipairs({false,true,0,1,'',{},function() end}) do
        native.SetAttr(o,key,value);local expected=native.GetAttr(o,key)
        fast.SetAttr(o,key,value);same(fast.GetAttr(o,key),expected)
    end
    fast.SetAttr(o,key,nil);same(fast.GetAttr(o,key),false)
end
for _,key in ipairs({'dx','dy'}) do assert(not pcall(fast.SetAttr,o,key,2),'只读属性可写') end
fast.SetAttr(o,'timer',123);same(fast.GetAttr(o,'timer'),123)
fast.SetAttr(o,'ani',45);same(fast.GetAttr(o,'ani'),45)
o.custom={};same(fast.GetAttr(o,'custom'),native.GetAttr(o,'custom'))
for _,key in ipairs({'_native_missing','_original_despawning','ex_unused','custom','x\0suffix','y\0suffix','rot\0suffix','world\0suffix','nopause'}) do
    same(fast.GetAttr(o,key),native.GetAttr(o,key))
end
for _,key in ipairs({false,{},1}) do
    local ok1,v1=pcall(native.GetAttr,o,key);local ok2,v2=pcall(fast.GetAttr,o,key)
    same(ok1,ok2);if ok1 then same(v1,v2) end
end
-- 有效对象的缺省Lua字段不再反复进入C元方法；原生属性及无效引用仍走原入口。
local originalGet,fallbacks=native.GetAttr,0
native.GetAttr=function(...) fallbacks=fallbacks+1;return originalGet(...) end
for i=1,4500 do same(fast.GetAttr(o,'_native_absent_'..i),nil) end
local expected=mode=='ffi_legacy' and 4500 or 0
assert(fallbacks==expected,'缺省Lua字段仍调用原生GetAttr或缓存淘汰改变结果')
fast.GetAttr(o,'layer');assert(fallbacks==expected+1,'原生属性被缺省字段捷径拦截')
native.GetAttr=originalGet
assert(fast.IsValid(o) and not fast.IsValid({}) and not fast.IsValid(nil))
same(fast.IsValid(nil,o),native.IsValid(nil,o))
local moved=native.MakeObject(1);moved.x,moved.rot=13.25,71
native.Retire(o);assert(not fast.IsValid(o) and fast.IsValid(moved))
local oldOK,oldValue=pcall(native.GetAttr,o,'_native_missing')
local newOK,newValue=pcall(fast.GetAttr,o,'_native_missing')
same(oldOK,newOK);if oldOK then same(oldValue,newValue) end
same(moved.x,13.25);same(moved.rot,native.GetAttr(moved,'rot'))
assert(not pcall(fast.AndroidProjectBullet,o,nil,0,0,0,1,1,2,2,0,1,true),'空闲槽投影没有报错')
local replacement=native.MakeObject(0)
assert(not fast.IsValid(o) and fast.IsValid(replacement),'槽复用后旧对象重新有效')
local fields={'x','y','rot','hscale','vscale','vx','vy','colli'}
for _,scale in ipairs({.5,1,1.5}) do
    native.SetScale(scale)
    for _,api in ipairs({native,fast})do
        api.AndroidProjectBullet(replacement,nil,0,0,37,1,1,2,3,0,1,true)
        assert(native.ColliderShape(replacement)=='ellipse','长轴与短轴不同的子弹被投影成圆形')
        api.AndroidProjectBullet(replacement,nil,0,0,37,1,1,2,2,0,1,true)
        assert(native.ColliderShape(replacement)=='circle','等轴子弹失去圆形快路径')
    end
    for i=1,100 do
        local p={nil,i/7,-i/11,i*11.2,-i/37,i/23,i/17,i/19,i/29,i%13,i%2==0}
        native.AndroidProjectBullet(replacement,unpack(p,1,11))
        local values={};for j,key in ipairs(fields) do values[j]=native.GetAttr(replacement,key) end
        fast.AndroidProjectBullet(replacement,unpack(p,1,11))
        for j,key in ipairs(fields) do same(fast.GetAttr(replacement,key),values[j]) end
    end
end
assert(not pcall(fast.AndroidProjectBullet,replacement,nil,0,0,0,1,1,-1,1,0,1,true),'负判定半径错误被吞掉')
native.SetScale(-1)
assert(not pcall(fast.AndroidProjectBullet,replacement,nil,0,0,0,1,1,1,1,0,1,true),'缩放后的负判定半径错误被吞掉')
-- 对照发布版本的完整 C 绘制入口，不通过新提交内核生成参考结果。
assert(fast.AndroidRenderAttachedSprite,'缺少绑定精灵绘制入口')
local colors={{255,255,255,255},{127.8,13.9,2.2,49.9},{-3,300,-17,511}}
local function sameDraw(expected)
    local actual=native.LastDraw();assert(#actual==#expected)
    for i,v in ipairs(expected) do same(actual[i],v) end
end
for _,image in ipairs({'fixture-first','fixture-second'}) do
    replacement.img=image;local resource=native.FindSprite(image)
    for _,scale in ipairs({-1,.5,1,1.25}) do
        native.SetImageScale(scale)
        for i=1,30 do
            replacement.x,replacement.y,replacement.rot=i/7,-i/11,i*17.3
            replacement.hscale,replacement.vscale=-i/31,i/23
            for _,blend in ipairs({'','mul+add'}) do for _,c in ipairs(colors) do
                native.AndroidRenderObjectSprite(resource,replacement,blend,unpack(c));local expected=native.LastDraw()
                assert(fast.AndroidRenderAttachedSprite(replacement,blend,unpack(c)))
                sameDraw(expected)
            end end
        end
    end
end
assert(not fast.AndroidRenderAttachedSprite(replacement,'invalid',255,255,255,255))
assert(not fast.AndroidRenderAttachedSprite(replacement,'',255,{},255,255))
local unbound=native.MakeObject(2)
assert(not fast.AndroidRenderAttachedSprite(unbound,'',255,255,255,255),'未绑定图片应回退')
local moving=native.MakeObject(3);moving.img='fixture-moved'
moving.x,moving.y,moving.rot,moving.hscale,moving.vscale=13.25,-27.75,71,-.75,1.25
native.AndroidRenderObjectSprite(native.FindSprite(moving.img),moving,'mul+add',127,200,250,35)
local movedDraw=native.LastDraw()
native.Retire(unbound)
assert(fast.AndroidRenderAttachedSprite(moving,'mul+add',127,200,250,35));sameDraw(movedDraw)
native.Retire(moving)
assert(not fast.AndroidRenderAttachedSprite(moving,'mul+add',127,200,250,35),'空闲槽仍被绘制')
native.SetImageScale(1)
native.Retire(replacement);native.Retire(moved);native.SetScale(1)
local api=mode~='old' and fast or native
objects.mt.__index,objects.mt.__newindex=api.GetAttr,api.SetAttr
local bullets={}
for i=0,1999 do local b=native.MakeObject(i);b.x,b.y,b.vx,b.vy,b.rot=1/3,2/3,1/7,-1/11,13;bullets[#bullets+1]=b end
local aborted,stopped=0,0
local reasons={}
local trace=function(event,id,fn,pc,reason,detail)
    if event=='abort' then aborted=aborted+1;local key=tostring(reason)..'/'..tostring(detail);reasons[key]=(reasons[key] or 0)+1
    elseif event=='stop' then stopped=stopped+1 end
end
jit.attach(trace,'trace')
local function motion()
    for frame=1,1200 do
        for i=1,#bullets do
            local b=bullets[i]
            b.x,b.y=b.x+b.vx,b.y+b.vy
            b.rot=b.rot+.17
        end
    end
end
local before=os.clock();motion();local motionTime=(os.clock()-before)*1000
local sum=0;for i=1,#bullets do local b=bullets[i];sum=sum+b.x+b.y+b.rot end
local function projection()
    for frame=1,1200 do
        for i=1,#bullets do
            api.AndroidProjectBullet(bullets[i],nil,i/7,frame/11,frame*.17,1,1,2,3,0,1,true)
        end
    end
end
before=os.clock();projection();local projectTime=(os.clock()-before)*1000
local resource=native.FindSprite('fixture-benchmark')
for i=1,#bullets do bullets[i].img='fixture-benchmark' end
local draw=mode~='old' and fast.AndroidRenderAttachedSprite or function(b,blend,a,r,g,bb)
    native.AndroidRenderObjectSprite(resource,b,blend,a,r,g,bb)
end
local function rendering()
    for frame=1,1200 do for i=1,#bullets do draw(bullets[i],'',127,254,200,33) end end
end
local count=native.DrawCount();before=os.clock();rendering();local drawTime=(os.clock()-before)*1000
assert(native.DrawCount()-count==1200*#bullets,'绘制调用被丢弃')
local misses=0
local function absentFields()
    for frame=1,1200 do for i=1,#bullets do
        local b=bullets[i]
        if not b._native_cancelled and not b._original_despawning and not b._original_silent_remove then misses=misses+1 end
    end end
end
before=os.clock();absentFields();local missingTime=(os.clock()-before)*1000
assert(misses==1200*#bullets)
jit.attach(trace)
print(('MODE=%s MOTION_MS=%.3f PROJECT_MS=%.3f DRAW_MS=%.3f MISSING_MS=%.3f CHECKSUM=%.17g ABORTS=%d STOPS=%d'):format(mode,motionTime,projectTime,drawTime,missingTime,sum,aborted,stopped))
for reason,count in pairs(reasons) do print('ABORT_REASON '..reason..' '..count) end
