-- 对齐锁定的 Sub 0.21.129：engine/embedded-script/luastg/{math,GameObject}.lua。
-- 使用 LuaJIT 数学内建函数，避免普通 C 绑定打断热循环；角度仍使用度数。
return function(expose)
    local rad,deg=math.rad,math.deg
    local sin,cos,tan=math.sin,math.cos,math.tan
    local asin,acos,atan,atan2=math.asin,math.acos,math.atan,math.atan2 or math.atan
    local sqrt,type=math.sqrt,type
    local api={}
    function api.sin(x) return sin(rad(x)) end
    function api.cos(x) return cos(rad(x)) end
    function api.tan(x) return tan(rad(x)) end
    function api.asin(x) return deg(asin(x)) end
    function api.acos(x) return deg(acos(x)) end
    function api.atan(...) return deg(atan(...)) end
    function api.atan2(y,x) return deg(atan2(y,x)) end
    function api.sincos(x)
        local angle=rad(x)
        return sin(angle),cos(angle)
    end
    local degreeAtan2=api.atan2
    -- SetV/GetV 保留引擎的一次批量访问，避免扩大为多次对象属性跨界。
    local function dxdy(a,b,c,d)
        if d then return c-a,d-b
        elseif type(c)=='number' then return b-a.x,c-a.y
        elseif c then return c.x-a,c.y-b
        else return b.x-a.x,b.y-a.y end
    end
    function api.Dist(a,b,c,d)
        local dx,dy=dxdy(a,b,c,d)
        return sqrt(dx*dx+dy*dy)
    end
    function api.Angle(a,b,c,d)
        local dx,dy=dxdy(a,b,c,d)
        return degreeAtan2(dy,dx)
    end
    for name,fn in pairs(api) do expose(name,fn) end
end
