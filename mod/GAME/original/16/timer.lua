-- TH16 ZunTimer：20字节状态，保留未初始化/坏索引与接近1的整数推进分支。
local bit=require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local T={}
local function integer(n)return bit.tobit(n<0 and math.ceil(n)or math.floor(n))end
function T.new()return{previous=0,current=0,fraction=0,speed_index=0,control=0}end
local function initialize(t)
    if bit.band(t.control,1)==0 then t.previous,t.current,t.fraction,t.speed_index=-999999,0,0,0;t.control=bit.bor(t.control,1)end
end
function T.set(t,n)initialize(t);t.previous,t.current,t.fraction=bit.tobit(n-1),bit.tobit(n),f(n)end
function T.reset(t)initialize(t);t.previous,t.current,t.fraction=-1,0,0 end
function T.set_f(t,n)initialize(t);n=f(n);t.current=integer(n);t.fraction=n;t.previous=bit.tobit(t.current-1)end
function T.add(t,frames,scale)
    if t.speed_index>=1 then t.speed_index=0 end
    t.previous=t.current;scale=f(scale);frames=f(frames)
    t.fraction=f(t.fraction+(scale>f(.99)and scale<f(1.01)and frames or f(scale*frames)));t.current=integer(t.fraction)
end
function T.tick(t,scale)
    if t.speed_index>=1 then t.speed_index=0 end
    t.previous=t.current;scale=f(scale)
    if scale>f(.99)and scale<f(1.01)then t.current=bit.tobit(t.current+1);t.fraction=f(t.fraction+1)
    else t.fraction=f(t.fraction+scale);t.current=integer(t.fraction)end
end
function T.decrement(t,scale)
    if t.speed_index>=1 then t.speed_index=0 end
    t.previous=t.current;scale=f(scale)
    t.fraction=f(t.fraction-(scale>f(.99)and scale<f(1.01)and 1 or scale));t.current=integer(t.fraction)
end
return T
