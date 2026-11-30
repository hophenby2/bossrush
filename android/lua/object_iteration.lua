-- 泛型for仍在回调前取得下一ID；原引擎负责顺序、分组检查及槽位复用。
return function(native,expose)
    if not native.AndroidObjectIteration then return false end
    local ffi=require('ffi')
    local objects,context,pointer=native.AndroidObjectIteration()
    context=ffi.cast('void*',context)
    local advance=ffi.cast('int (*)(void*, int, int)',pointer)
    local enabled=true
    local function integer(value)
        return type(value)=='number' and value>=-2147483648 and value<=2147483647 and value%1==0
    end
    local function nextObject(group,id)
        if not integer(group) or not integer(id) or id==2147483647 then return native.NextObject(group,id) end
        if id<0 then return end
        local nextId=advance(context,group,id)
        return nextId,rawget(objects,id+1)
    end
    expose('ObjList',function(...)
        -- 工厂仍走原生接口，保留Lua整数转换、缺参和错误的原口径。
        local iterator,group,id=native.ObjList(...)
        if enabled then return nextObject,group,id end
        return iterator,group,id
    end)
    expose('AndroidFastObjList',function(value)
        local previous=enabled;enabled=not not value;return previous
    end)
    return true
end
