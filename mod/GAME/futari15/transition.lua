-- 881f2048、881f1a58 两次击破后由独立任务负责击退和回位。
-- 这里只推进本体与部件，击破粒子和音效不进入弹幕队列。
return function(M)
local U=M.unit
local function tick(s,yieldFrame)
    s.t=s.t+1
    s:tickBody()
    yieldFrame(s)
end
local function first(s,yieldFrame)
    s.recoil,s.recoilAngle=48,M.random(s,33)-16
    -- 881534c8 接收的是包含上限的随机数范围。
    local a,b,c=M.random(s,5)+4,M.random(s,5)+7,M.random(s,5)+10
    for t=1,math.max(a,b,c) do
        if t==a then s.arms,s.wing=true,0 end
        if t==b then s.hideLeft=true end
        if t==c then s.hideRight=true end
        tick(s,yieldFrame)
    end
    s.stationary=false
    s:move(200,4,4,24)
    for t=1,60 do tick(s,yieldFrame) end
    -- 880a9588 在第 9、12 张后分别增加重载计数。
    local delay=1
    s.wing=0
    while s.wing<15 do
        delay=delay-1
        if delay==0 then
            delay=s.wing>=12 and 3 or s.wing>=9 and 2 or 1
            s.wing=s.wing+1
        end
        tick(s,yieldFrame)
    end
end
local function second(s,yieldFrame)
    local a,b,c=M.random(s,5)+4,M.random(s,5)+10,M.random(s,5)+16
    s.recoil,s.recoilAngle=64,496+M.random(s,33)
    local kick,angle=64,8+M.random(s,17)
    local rx,ry=0,48*U
    local age=0
    local function advance()
        age=age+1
        if age==a then s.hideShieldLeft=true end
        if age==b then s.hideShieldRight=true end
        if age==c then s.hideCrown=true end
        if s.stationary and s.recoil==0 then
            s.stationary=false
            s:move(220,1,2,24)
        end
        tick(s,yieldFrame)
    end
    -- 880ac660 上方乘员先脱离本体，越过 384 后用四分之一正弦落到右手。
    repeat
        rx=rx+M.dx(angle)*kick
        ry=ry+2*U+M.dy(angle)*kick
        kick=math.max(0,kick-2)
        s.riderX,s.riderY=rx,ry
        advance()
    until s.y+ry>384*U
    s.riderX=64*U
    local travel=ry+36*U
    for i=0,126,2 do
        s.riderY=ry-M.dx(i)*M.trunc(travel/4096)
        s.hand=math.min(23,math.floor(i/4))
        advance()
    end
    s.riderY=-36*U
    for i=1,16 do advance() end
    for i=1,22 do
        s.change=math.floor(i/2)
        advance()
    end
end
return function(s,yieldFrame)
    s.stationary=true
    s.jawStep,s.gun,s.task=0,nil,nil
    s.glow,s.alpha,s.lowerAt=false,0,nil
    if s.bar==1 then first(s,yieldFrame) else second(s,yieldFrame) end
end
end
