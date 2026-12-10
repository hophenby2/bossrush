-- TH16 4643B0/464590/464080：整数颜色与角度插值，保留逐项转换/角度运算。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local I=dofile('mod/GAME/original/16/interpolation.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local f=V.f32
local S={}
local function integer(x)
    -- CVTTSS2SI对非有限/超范围结果返回0x80000000。
    if x~=x or x>=2147483648 or x< -2147483648 then return -2147483648 end
    return bit.tobit(x<0 and math.ceil(x)or math.floor(x))
end
function S.new(kind,dimension)
    assert(kind=='integer'or kind=='angle');assert(dimension==1 or dimension==3)
    if kind=='angle'then assert(dimension==1)end
    local i=I.new(dimension);i.kind=kind;return i
end
function S.start(i,duration,mode,initial,goal)
    I.start(i,duration,mode,initial,goal)
    for n=1,i.dimension do
        i.initial[n]=i.kind=='integer'and integer(initial[n])or V.normalize(initial[n])
        i.goal[n]=i.kind=='integer'and integer(goal[n])or V.normalize(goal[n])
    end
end
local function copy(a)local out={};for n,x in ipairs(a)do out[n]=x end;return out end
function S.step(i,scale)
    local mode=i.mode;local endless=mode==7 or mode==17
    if i.duration>0 then
        T.tick(i.time,scale)
        if i.time.current>=i.duration then T.set(i.time,i.duration);i.duration=0;return copy(endless and i.initial or i.goal)end
    elseif i.duration==0 then return copy(endless and i.initial or i.goal)end
    local angle=i.kind=='angle'
    local function add(a,b)return angle and V.normalize(f(a+b))or bit.tobit(a+b)end
    local function mul(a,b)return angle and V.normalize(f(a*b))or integer(f(f(a)*b))end
    for n=1,i.dimension do
        local initial,goal=i.initial[n],i.goal[n]
        if mode==7 then i.initial[n]=add(initial,goal);i.current[n]=i.initial[n]
        elseif mode==17 then i.initial[n]=add(initial,i.bezier_2[n]);i.bezier_2[n]=add(i.bezier_2[n],goal);i.current[n]=i.initial[n]
        elseif mode==8 then
            local t=f(i.time.fraction/f(i.duration));local previous,remaining=f(t-1),f(1-t)
            local ci=f(f(previous*previous)*f(f(2*t)+1));local cg=f(f(t*t)*f(3-f(2*t)))
            local cb1=f(f(remaining*remaining)*t);local cb2=f(f(previous*t)*t)
            if angle or i.dimension==3 then
                i.current[n]=add(add(add(mul(initial,ci),mul(goal,cg)),mul(i.bezier_1[n],cb1)),mul(i.bezier_2[n],cb2))
            else
                -- 标量先以float相加再转int，Int3在每项乘法后即转int。
                i.current[n]=integer(f(f(f(f(cg*f(goal))+f(ci*f(initial)))+f(cb1*f(i.bezier_1[n])))+f(cb2*f(i.bezier_2[n]))))
            end
        else
            local x=I.ease(mode,i.time.fraction,f(i.duration));local delta
            if angle then
                local pi,tau=f(math.pi),f(2*math.pi)
                if f(goal-initial)>pi then delta=f(goal-f(initial+tau))
                elseif f(initial-goal)>pi then delta=f(goal-f(initial-tau))else delta=f(goal-initial)end
                delta=V.normalize(delta);i.current[n]=add(mul(delta,x),initial)
            elseif i.dimension==3 then i.current[n]=add(mul(bit.tobit(goal-initial),x),initial)
            else i.current[n]=integer(f(f(x*f(bit.tobit(goal-initial)))+f(initial)))end
        end
    end
    return copy(i.current)
end
return S
