-- reco_normal.xex 的坐标和角度单位。保留 16.16 坐标，出图时才转宿主单位。
return function(tables)
local M={unit=65536}
local floor,abs=math.floor,math.abs
local function trunc(x) return x<0 and math.ceil(x) or floor(x) end
M.trunc=trunc
local sine=tables.sine
function M.dx(a) return sine[a%512+1] end
function M.dy(a) return sine[(a+128)%512+1] end

-- 88153070 对两个坐标先做减法，再抹掉低 16 位。近距离另走查表分支。
function M.angle(tx,ty,x,y)
    local x0,y0=floor((tx-x)/65536),floor((ty-y)/65536)
    local u,v=abs(x0),abs(y0)
    local a
    if u==v then a=64
    elseif u==0 then a=0
    elseif v==0 then a=128
    elseif u<=32 and v<=32 then a=tables.near[(v-1)*33+u+1]
    elseif u>v then
        a=128
        while a>64 and -floor(M.dx(a-128)/32)*u<floor(M.dx(a)/32)*v do a=a-1 end
    else
        a=0
        while a<64 and floor(M.dx(a-128)/32)*u < -floor(M.dx(a)/32)*v do a=a+1 end
    end
    if y0<0 then a=256-a end
    if x0<0 then a=-a end
    return a%512
end
function M.turn(target,a,step)
    local d=(target-a+256)%512-256
    return (a+math.max(-step,math.min(step,d)))%512
end

-- 881534c8 取高 16 位。分拆乘法，避免 Lua 的 double 丢失低位。
function M.random(s,n)
    local a=s.seed
    s.seed=((a%65536)*1103515245+floor(a/65536)*20077*65536+12345)%4294967296
    return floor(s.seed/65536)%n
end
return M
end
