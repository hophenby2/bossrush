-- 数值热路径通过有类型的 FFI 调用进入 JIT 轨迹，减少 Lua/C 元方法切换。
-- 不暴露对象布局、不缓存物理槽位，仍由引擎按 luaID 查找和写入。
return function(native, expose)
    if not native.AndroidObjectAccess then return false end
    local ffi=require('ffi')
    local objects,context,readPointer,writePointer,projectPointer,capacity,renderPointer,propertyPointer=native.AndroidObjectAccess()
    context=ffi.cast('void*',context)
    local read=ffi.cast('double (*)(void*, uint32_t, int)',readPointer)
    local write=ffi.cast('void (*)(void*, uint32_t, int, double)',writePointer)
    local project=ffi.cast('int (*)(void*, uint32_t, double, double, double, double, double, double, double, double, int, int)',projectPointer)
    local property=propertyPointer and ffi.cast('int (*)(const char*)',propertyPointer)
    local properties,propertyCount={},0
    local function nativeProperty(key)
        local value=properties[key]
        if value==nil then
            value=property(key)~=0
            -- 动态字段名不能让诊断/长局的名称缓存无界增长。
            if propertyCount>=4096 then properties,propertyCount={},0 end
            properties[key]=value;propertyCount=propertyCount+1
        end
        return value
    end
    local indices={x=1,y=2,vx=3,vy=4,ax=5,ay=6,rot=7,omiga=8,hscale=9,vscale=10,
        dx=11,dy=12,timer=13,ani=14,hide=15,bound=16,navi=17,colli=18}
    local function idOf(o)
        if type(o)~='table' then return end
        local id=rawget(o,2)
        if type(id)=='number' and id>=0 and id<capacity and id%1==0 then return id end
    end
    local function get(o,key)
        local property=indices[key]
        if property then
            local id=idOf(o)
            if id then
                local value=read(context,id,property)
                if property>=15 then return value~=0 end
                return value
            end
        end
        -- 原生GetAttr对非内建字段只返回nil。普通对象索引已先查过Lua表；
        -- 显式GetAttr也必须保持原来的nil，不能改成读取自定义字段。
        -- 仅对当前有效对象走捷径，旧引用/错误参数继续交给原生入口报错。
        if propertyPointer and type(key)=='string' and not nativeProperty(key) then
            local id=idOf(o)
            if id and rawget(objects,id+1)==o then return nil end
        end
        return native.GetAttr(o,key)
    end
    local function set(o,key,value)
        local property=indices[key]
        if property and (property<=10 or property>=15) then
            local id=idOf(o)
            if id then
                if property>=15 then write(context,id,property,value and 1 or 0);return end
                if type(value)=='number' then write(context,id,property,value);return end
            end
        end
        return native.SetAttr(o,key,value)
    end
    local mt=assert(objects.mt,'原生对象元表缺失')
    assert(mt.__index==native.GetAttr and mt.__newindex==native.SetAttr,'原生对象元表已被替换')
    mt.__index,mt.__newindex=get,set
    expose('GetAttr',get);expose('SetAttr',set)
    expose('IsValid',function(o,...)
        -- 原生 IsValid 读取栈顶参数；保留多参数时的旧接口行为。
        if select('#',...)~=0 then return native.IsValid(o,...) end
        local id=idOf(o)
        if id then return rawget(objects,id+1)==o end
        return native.IsValid(o)
    end)
    expose('AndroidProjectBullet',function(o,image,x,y,rot,hs,vs,a,b,layer,group,collidable)
        if image==nil then
            local id=idOf(o)
            if id and type(x)=='number' and type(y)=='number' and type(rot)=='number'
                and type(hs)=='number' and type(vs)=='number' and type(a)=='number' and type(b)=='number'
                and a>=0 and b>=0 and type(layer)=='number' and type(group)=='number'
                and group>=-2147483648 and group<=2147483647 and group%1==0 then
                if project(context,id,x,y,rot,hs,vs,a,b,layer,group,collidable and 1 or 0)~=0 then return end
            end
        end
        return native.AndroidProjectBullet(o,image,x,y,rot,hs,vs,a,b,layer,group,collidable)
    end)
    if renderPointer then
        local draw=ffi.cast('int (*)(void*, uint32_t, int, int, int, int, int)',renderPointer)
        expose('AndroidRenderAttachedSprite',function(o,blend,a,r,g,b)
            local id=idOf(o)
            if id and (blend=='' or blend=='mul+add') and type(a)=='number' and type(r)=='number'
                and type(g)=='number' and type(b)=='number' and a>=-2147483648 and a<=2147483647
                and r>=-2147483648 and r<=2147483647 and g>=-2147483648 and g<=2147483647
                and b>=-2147483648 and b<=2147483647 then
                return draw(context,id,blend=='' and 0 or 1,a,r,g,b)~=0
            end
            return false -- 调用方继续走完整的原资源绘制入口。
        end)
    end
    return true
end
