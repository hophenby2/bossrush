-- TH16 Interp.cpp / 4033F0；公共曲线与有状态的7/8/17插值分开。
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local bit=require('bit')
local T=dofile('mod/GAME/original/16/timer.lua')
local pi,halfpi=f(math.pi),f(math.pi/2)
local I={}
local function power(x,n)local out=x;for _=2,n do out=f(out*x)end;return out end
local function back(x,a)
    a=f(a);local one=f(1-a);local denominator=f(one*one)
    local constant=f(f(a*a)/denominator)
    local delta=f(x-a)
    return f(f(f(f(delta*delta)/denominator)-constant)/f(1-constant))
end
local backs={.25,.3,.35,.38,.4}
function I.ease(mode,time,duration)
    time,duration=f(time),f(duration)
    if duration==0 then return 1 end
    local x=f(time/duration)
    if mode>=1 and mode<=3 then return power(x,mode+1)
    elseif mode>=4 and mode<=6 then return f(1-power(f(1-x),mode-2))
    elseif mode>=9 and mode<=11 then
        x=f(x*2);local n=mode-7
        return f((x<1 and power(x,n)or f(2-power(f(2-x),n)))*.5)
    elseif mode>=12 and mode<=14 then
        x=f(x*2);local n=mode-10
        if x<1 then return f(.5-f(power(f(1-x),n)*.5))end
        return f(f(power(f(x-1),n)*.5)+.5)
    elseif mode==15 then return 0
    elseif mode==16 then return 1
    elseif mode==18 then return f(math.sin(f(f(x*pi)*.5)))
    elseif mode==19 then return f(1-f(math.sin(f(f(f(x*pi)*.5)+halfpi))))
    elseif mode==20 then
        x=f(x*2);local sine=f(math.sin(f(f(x*pi)*.5)))
        if x<1 then return f(sine*.5)end
        return f(f(f(1-sine)*.5)+.5)
    elseif mode==21 then
        x=f(x*2)
        if x<1 then return f(f(1-f(math.sin(f(f(f(x*pi)*.5)+halfpi))))*.5)end
        return f(f(f(math.sin(f(f(f(x-1)*pi)*.5)))*.5)+.5)
    elseif mode>=22 and mode<=26 then return back(x,backs[mode-21])
    elseif mode>=27 and mode<=31 then return f(1-back(f(1-x),backs[mode-26]))end
    -- 线性，以及7/8/17由各插值器单独处理；未知编号也沿原始default返回线性值。
    return x
end
local function copy(a)local out={};for n,value in ipairs(a)do out[n]=value end;return out end
function I.new(dimension)
    assert(dimension>=1 and dimension<=3 and dimension==math.floor(dimension),'TH16插值维度无效')
    local i={dimension=dimension,time={previous=0,current=0,fraction=0,speed_index=0,control=0},duration=0,mode=0}
    for _,name in ipairs({'initial','goal','bezier_1','bezier_2','current'})do
        i[name]={};for n=1,dimension do i[name][n]=0 end
    end
    return i
end
function I.start(i,duration,mode,initial,goal)
    i.duration,i.mode=bit.tobit(duration),bit.tobit(mode)
    for n=1,i.dimension do
        i.initial[n],i.goal[n]=f(assert(initial[n])),f(assert(goal[n]))
        i.bezier_1[n],i.bezier_2[n]=0,0
    end
    T.reset(i.time)
end
local function tick(t,scale)
    T.tick(t,scale)
end
function I.step(i,scale,axis_modes)
    scale=f(assert(scale,'TH16插值时间倍率未提供'))
    local mode=i.mode;local endless=mode==7 or mode==17
    if i.duration>0 then
        tick(i.time,scale)
        if i.time.current>=i.duration then
            T.set(i.time,i.duration)
            i.duration=0;return copy(endless and i.initial or i.goal)
        end
    elseif i.duration==0 then return copy(endless and i.initial or i.goal)end
    for n=1,i.dimension do
        local method=axis_modes and axis_modes[n]or mode
        if method==7 then
            i.initial[n]=f(i.initial[n]+i.goal[n]);i.current[n]=i.initial[n]
        elseif method==17 then
            i.initial[n]=f(i.initial[n]+i.bezier_2[n]);i.bezier_2[n]=f(i.bezier_2[n]+i.goal[n]);i.current[n]=i.initial[n]
        elseif method==8 then
            local t=f(i.time.fraction/f(i.duration));local previous,remaining=f(t-1),f(1-t)
            local ci=f(f(previous*previous)*f(f(2*t)+1))
            local cg=f(f(t*t)*f(3-f(2*t)))
            local cb1=f(f(remaining*remaining)*t);local cb2=f(f(previous*t)*t)
            i.current[n]=f(f(f(f(i.initial[n]*ci)+f(i.goal[n]*cg))+f(i.bezier_1[n]*cb1))+f(i.bezier_2[n]*cb2))
        else
            local x=I.ease(method,i.time.fraction,f(i.duration))
            i.current[n]=f(f(f(i.goal[n]-i.initial[n])*x)+i.initial[n])
        end
    end
    return copy(i.current)
end
function I.new_strange()
    local i=I.new(3);i.axis_flags=0;i.methods_1d={0,0,0};return i
end
function I.step_strange(i,scale)
    assert(i.dimension==3,'TH16分轴插值须为三维')
    return I.step(i,scale,bit.band(i.axis_flags,1)~=0 and i.methods_1d or nil)
end
return I
