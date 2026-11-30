local folder=assert(arg[1])
local native=assert(package.loadlib(folder..'/android_iteration_fixture.so','luaopen_android_iteration_fixture'))()
local fast={}
assert(loadfile('android/lua/object_iteration.lua'))()(native,function(k,v)fast[k]=v end)
local function snapshot(factory,group)
    local out={}
    for nextId,o in factory(group) do out[#out+1]=nextId..':'..(o and o.slot..'/'..o.birth or 'nil') end
    return table.concat(out,',')
end
for group=0,15 do for i=0,12 do native.Create(group*16+i,group) end end
native.Create(32767,12)
for _,group in ipairs({-100,-1,0,1,5,12,15,16,100,'12',12.5}) do
    assert(snapshot(native.ObjList,group)==snapshot(fast.ObjList,group),'分组/整数转换不一致')
end
for _,value in ipairs({false,{},'wrong'}) do
    assert(pcall(native.ObjList,value)==pcall(fast.ObjList,value),'工厂错误回退不一致')
end
assert(pcall(native.ObjList)==pcall(fast.ObjList),'缺参回退不一致')
local oldIterator=native.ObjList(12)
local newIterator=fast.ObjList(12)
local function tuple(fn,group,id)
    local a,b=fn(group,id)
    return select('#',fn(group,id)),a,b
end
for _,id in ipairs({-100,-1,0,32767,32768,50000,2147483647,1.5,'2'}) do
    local n,a,b=tuple(oldIterator,12,id);local m,c,d=tuple(newIterator,12,id)
    assert(n==m and a==c and b==d,'手动迭代/终止/范围检查不一致')
end
local function run(factory,mode)
    native.Reset()
    for i=0,19 do native.Create(i,12) end
    for i=30,36 do native.Create(i,5) end
    local out={}
    for nextId,o in factory(12) do
        out[#out+1]=nextId..':'..(o and o.slot..'/'..o.birth or 'nil')
        if o and o.slot==2 then
            if mode==1 then native.Remove(2)
            elseif mode==2 then native.Remove(3)
            elseif mode==3 then native.Move(3,5)
            elseif mode==4 then native.Remove(3);native.Create(3,12)
            elseif mode==5 then native.Create(32767,12)
            elseif mode==6 then
                for k,inner in factory(5) do
                    out[#out+1]='nested:'..k..':'..inner.slot
                    if inner.slot==32 then native.Create(37,5) end
                end
            end
        end
        if mode==7 and o and o.slot==19 then native.Create(32767,12) end
    end
    out[#out+1]=snapshot(factory,12);out[#out+1]=table.concat(native.Errors(),'/')
    return table.concat(out,';')
end
for mode=0,7 do assert(run(native.ObjList,mode)==run(fast.ObjList,mode),'回调修改时机改变：'..mode) end
fast.AndroidFastObjList(false)
assert(run(native.ObjList,5)==run(fast.ObjList,5),'运行时关闭不等价')
fast.AndroidFastObjList(true)
-- 性能轮在独立进程中使用全新的Lua原型，避免旧C迭代器的黑名单影响新路径编译。
fast={}
assert(loadfile('android/lua/object_iteration.lua'))()(native,function(k,v)fast[k]=v end)
native.Reset();for i=0,1999 do native.Create(i,1) end
local function benchmark(factory)
    local sum=0;local start=os.clock()
    for frame=1,1200 do for _,o in factory(1) do sum=sum+o.slot end end
    return (os.clock()-start)*1000,sum
end
if arg[2] then
    local counts={abort=0,stop=0};local reasons={}
    local function trace(event,_,_,_,reason)
        if event=='abort' or event=='stop' then counts[event]=counts[event]+1 end
        if event=='abort' then reasons[tostring(reason)]=(reasons[tostring(reason)] or 0)+1 end
    end
    jit.off(trace,true);jit.attach(trace,'trace')
    local elapsed,sum=benchmark(arg[2]=='old' and native.ObjList or fast.ObjList)
    jit.attach(trace)
    print(('MODE=%s MS=%.2f CHECKSUM=%.0f ABORTS=%d STOPS=%d'):format(arg[2],elapsed,sum,counts.abort,counts.stop))
    for reason,count in pairs(reasons)do print('ABORT_REASON='..reason..' COUNT='..count)end
    return
end
local a,x=benchmark(native.ObjList);local b,y=benchmark(fast.ObjList);assert(x==y)
print(('PASS 正式引擎迭代器：16组/全组/最高槽、嵌套、回调增删切组复用、参数回退及终止一致；本机边界循环 %.2f→%.2fms，非安卓FPS'):format(a,b))
