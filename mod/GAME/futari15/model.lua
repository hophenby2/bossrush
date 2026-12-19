-- Xbox 360 Arcade / Ver 1.5 / Ultra，五面关底的三个控制任务。
local path='mod/GAME/futari15/'
local T=dofile(path..'tables.lua')
local M=dofile(path..'math.lua')(T)
local B=dofile(path..'bullets.lua')(M)
local S=dofile(path..'body.lua')(M,T)
local guns={}
for i,name in ipairs({'first','second','third'}) do guns[i]=dofile(path..name..'.lua')(M,B.fire) end
local function wait(frames)
    for i=1,frames do coroutine.yield() end
end
local function travel(s,y,speed,mode,radius)
    s:move(y,speed,mode,radius)
    repeat wait(1) until s.idle
end
local function light(s,id)
    s.glow,s.group=true,id
end
local function attack(s,n)
    s.attack=n
    s.gun=guns[s.bar][n](s)
    wait(16)
    while s.gun do wait(1) end
    s.glow=false
end
local function fade(s)
    while s.alpha>0 do wait(1) end
end

-- 88237e50。原任务在状态 0 直接移动，不读取上一轮留下的 192。
local function first(s)
    while true do
        travel(s,230,6,4,4)
        wait(1)
        light(s,4)
        attack(s,1)
        fade(s)
        s:move(260,6,4,4)
        wait(32)
        s:lower()
        light(s,5)
        wait(48)
        attack(s,2)
        fade(s)
        s:move(290,2,1,4)
        wait(32)
        s:lower()
        wait(16)
        s.jawStart,s.jawStep=s.t,1
        repeat wait(1) until s.jawStep==0
        light(s,6)
        attack(s,3)
        s.jawStart,s.jawStep=s.t,-1
        repeat wait(1) until s.jawStep==0
        fade(s)
        travel(s,270,2,1,4)
        light(s,7)
        wait(64)
        attack(s,4)
        fade(s)
        wait(1)
    end
end
-- 88237338
local function second(s)
    wait(31)
    while true do
        travel(s,250,6,4,8)
        light(s,8)
        wait(1)
        attack(s,1)
        fade(s)
        wait(32)
        s:lower()
        light(s,9)
        travel(s,240,2,1,4)
        wait(16)
        attack(s,2)
        fade(s)
        wait(256)
    end
end
-- 88236300。状态 20 和 80 均不消耗前一个状态写入的延时。
local function third(s)
    travel(s,220,6,4,8)
    wait(1)
    travel(s,300,4,4,8)
    light(s,2)
    wait(1)
    attack(s,1)
    fade(s)
    wait(32)
    s:lower()
    light(s,1)
    s.eyeBox=true
    s:move(380,6,6,4)
    wait(1+16)
    attack(s,2)
    fade(s)
    s.eyeBox=false
    wait(16)
    s.attack=3
    s.gun=guns[3][3](s)
end

local controller={first,second,third}
local Model={math=M,tables=T,hp={0x12a280,0xa9780,0xf0280},
    transition=dofile(path..'transition.lua')(M)}
function Model.new(bar,seed,spawn,previous)
    -- 从练习用的指定点入场，跳过依赖五面卷轴的登场剧情。
    local s=setmetatable({bar=bar,seed=seed,spawn=spawn,t=0,live={},queue={},commands=0,
        cycle=0,flash=0,x=120*M.unit,y=(bar==3 and 220 or 200)*M.unit,alpha=0,group=0,
        task=coroutine.create(controller[bar])},{__index=S})
    s:initBody()
    if previous then
        s.seed,s.cycle,s.flash=previous.seed,previous.cycle,previous.flash
        s.ox,s.oy,s.t=previous.ox,previous.oy,previous.t
        s.x,s.y,s.hx,s.hy=previous.x,previous.y,previous.hx,previous.hy
        s.left,s.right,s.arm=previous.left,previous.right,previous.arm
        s.angle,s.v=previous.angle,previous.v
        s.target,s.radiusX,s.radiusY=previous.target,previous.radiusX,previous.radiusY
        s.idle,s.turning=previous.idle,previous.turning
        s.delay,s.period,s.brake,s.slow=previous.delay,previous.period,previous.brake,previous.slow
        s.ex,s.ey=s.x,s.y-56*M.unit
        s.eyeX,s.eyeY=s.ex,s.ey
    end
    return s
end
function Model.step(s,px,py,down)
    s.t=s.t+1
    s.px,s.py,s.down=px,py,down
    s:tickBody()
    if coroutine.status(s.task)~='dead' then
        local ok,err=coroutine.resume(s.task,s)
        if not ok then error(err) end
    end
    if s.gun and s.gun() then s.gun=nil end
    s.alpha=math.max(0,math.min(255,s.alpha+(s.glow and 4 or -8)))
    B.step(s)
end
return Model
