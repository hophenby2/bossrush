-- 原作自机的宿主拖动输入：在原移动积分、限位、碰撞及子机更新之前提供速度。
local T=rawget(_G,'OriginalNativeTouch')
if T then return T end
T={}
local weak={__mode='v'}
-- 每关独有的闭包会成为LuaJIT调用守卫的常量，连带保留整个旧世界。
-- 使用共享调用入口；会话与宿主自机均为弱引用，不让输入绑定拥有它们。
local callable={__call=function(t,x,y,speed,scale)
        if not TouchInputMovement or not KeyState or type(KeyState.touch_x)~='number' then return end
        local carrier,state=t.refs[1],t.refs[2]
        if not carrier or not IsValid(carrier) or not state then return end
        local preparing=t.root_field and state[t.root_field] or state
        if preparing and preparing.preparing then return end
        if carrier.lock or carrier.dialog or PlayerRespawn and PlayerRespawn.locked(carrier) then return 0,0 end
        scale=scale or 1;if scale<=0 then return 0,0 end
        local proxy,units=t.proxy,t.units
        proxy.x,proxy.y=x/units-t.origin_x,t.origin_y-y/units
        proxy.death,proxy.time_stop=carrier.death,carrier.time_stop
        local dx,dy=TouchInputMovement(proxy,KeyState,math.abs(speed)*scale/units)
        if dx==nil then return end
        carrier._touch_movement_used=true
        return dx*units/scale,-dy*units/scale
    end}
function T.bind(carrier,units,origin_x,origin_y,state,root_field)
    return setmetatable({refs=setmetatable({carrier,state},weak),proxy={},units=units,
        origin_x=origin_x,origin_y=origin_y,root_field=root_field},callable)
end
function T.direction(dx,dy)
    return dy<0 and dx<0 and 5 or dy>0 and dx<0 and 7 or dy<0 and dx>0 and 6 or dy>0 and dx>0 and 8
        or dy>0 and 2 or dy<0 and 1 or dx<0 and 3 or dx>0 and 4 or 0
end
OriginalNativeTouch=T
return T
