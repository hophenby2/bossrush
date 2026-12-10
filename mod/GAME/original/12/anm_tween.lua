-- TH12 AnimationTween.cpp：RGB向量先截断每项乘积，alpha标量在求和后截断。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local Float=dofile('mod/GAME/original/11/tween.lua')
local f=V.f32
local T={new=Float.new}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function copy(v)local out={};for i,n in ipairs(v)do out[i]=n end;return out end
function T.step(t,scale,integer_vector,integer_scalar)
    if not integer_vector and not integer_scalar then return Float.step(t,scale)end
    scale=f(scale or 1)
    if t.duration>0 then
        if scale>f(.99)and scale<f(1.01)then t.current=t.current+1;t.time=f(t.time+1)
        else t.time=f(t.time+scale);t.current=trunc(t.time)end
        if t.current>=t.duration then
            t.time,t.current=t.duration,t.duration;t.duration=0
            return copy(t.mode==7 and t.initial or t.target)
        end
    end
    local out={}
    if t.mode==7 or t.mode==17 then
        local delta=t.mode==7 and t.target or t.control2
        for i,n in ipairs(t.initial)do out[i]=bit.tobit(n+delta[i])end
        t.initial=copy(out)
        if t.mode==17 then for i,n in ipairs(t.control2)do t.control2[i]=bit.tobit(n+t.target[i])end end
    elseif t.mode==8 then
        local p=f(t.time/t.duration)
        local a,b=f((p-1)*(p-1)*(2*p+1)),f(p*p*(3-2*p))
        local c,d=f((1-p)*(1-p)*p),f((p-1)*p*p)
        for i,n in ipairs(t.initial)do
            if integer_vector then out[i]=bit.tobit(trunc(n*a)+trunc(t.target[i]*b)+trunc(t.control1[i]*c)+trunc(t.control2[i]*d))
            else out[i]=trunc(n*a+t.target[i]*b+t.control1[i]*c+t.control2[i]*d)end
        end
    else
        local factor=Float.factor(t.mode,f(t.time/t.duration))
        for i,n in ipairs(t.initial)do
            local product=bit.tobit(t.target[i]-n)*factor
            out[i]=integer_vector and bit.tobit(trunc(product)+n)or trunc(product+n)
        end
    end
    return out
end
return T
