-- TH11 StageTween.cpp、StageEasing.cpp：先推进原作计时器，再求值；保留7/8/17特殊模式。
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local T={}
local function copy(v) local out={};for i,n in ipairs(v) do out[i]=f(n) end;return out end
function T.new(initial,target,duration,mode,c1,c2)
    local zero={};for i=1,#initial do zero[i]=0 end
    return {initial=copy(initial),target=copy(target),duration=duration,mode=mode,time=0,current=0,
        control1=copy(c1 or zero),control2=copy(c2 or zero)}
end
function T.factor(mode,p)
    if mode>=1 and mode<=3 then return f(p^(mode+1)) end
    if mode>=4 and mode<=6 then return f(1-(1-p)^(mode-2)) end
    if mode>=9 and mode<=11 then
        local u=f(p*2);local power=mode-7
        return f(u<1 and u^power*.5 or (2-(2-u)^power)*.5)
    end
    if mode>=12 and mode<=14 then
        local u=f(p+p);local power=mode-10
        return f(u<1 and .5-(1-u)^power*.5 or (u-1)^power*.5+.5)
    end
    if mode==15 then return 0 end
    if mode==16 then return 1 end
    return p
end
function T.step(t,scale)
    scale=f(scale or 1)
    if t.duration>0 then
        if scale>f(.99) and scale<f(1.01) then t.current=t.current+1;t.time=f(t.time+1)
        else t.time=f(t.time+scale);t.current=t.time<0 and math.ceil(t.time) or math.floor(t.time) end
        if t.current>=t.duration then
            t.time,t.current=t.duration,t.duration;t.duration=0
            return copy(t.mode==7 and t.initial or t.target)
        end
    end
    local out={}
    if t.mode==7 or t.mode==17 then
        local delta=t.mode==7 and t.target or t.control2
        for i,n in ipairs(t.initial) do out[i]=f(n+delta[i]) end
        t.initial=copy(out)
        if t.mode==17 then for i,n in ipairs(t.control2) do t.control2[i]=f(n+t.target[i]) end end
    elseif t.mode==8 then
        local p=f(t.time/t.duration)
        local a,b=f((2*p+1)*((p-1)*(p-1))),f((3-2*p)*(p*p))
        local c,d=f((1-p)*(1-p)*p),f((p-1)*p*p)
        for i,n in ipairs(t.initial) do out[i]=f(f(f(f(n*a)+f(b*t.target[i]))+f(c*t.control1[i]))+f(d*t.control2[i])) end
    else
        local factor=T.factor(t.mode,f(t.time/t.duration))
        for i,n in ipairs(t.initial) do out[i]=f(f(f(t.target[i]-n)*factor)+n) end
    end
    return out
end
return T
