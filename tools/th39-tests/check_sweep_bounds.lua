-- 同一正式扫掠判定开/关粗筛逐例相等，涵盖旋转椭圆、快弹、端点和大坐标。
local f=assert(io.open('mod/GAME/th39/runtime.lua','rb'));local source=f:read('*a');f:close()
local a=assert(source:find('function R.sweptHit(',1,true))
local b=assert(source:find('function R.checkSweep(',a,true))
local prefix=[[
local R={}
local abs,min,max=math.abs,math.min,math.max
local function cos(x)return math.cos(x*math.pi/180)end
local function sin(x)return math.sin(x*math.pi/180)end
local function profile(pattern)return pattern end
]]
local R=assert(loadstring(prefix..source:sub(a,b-1)..'return R'))()
local total,hits=0,0
local function check(s,x,y)
    R.useSweepBounds=false;local expected=R.sweptHit(s,x,y)
    R.useSweepBounds=true;local actual=R.sweptHit(s,x,y)
    assert(actual==expected,'扫掠粗筛改变了原判定：'..total)
    total=total+1;if actual then hits=hits+1 end
end
math.randomseed(20261130)
for i=1,100000 do
    local scale=10^math.random(-4,9)
    local bx,by=(math.random()-.5)*scale,(math.random()-.5)*scale
    local dx,dy=(math.random()-.5)*scale,(math.random()-.5)*scale
    local p={[7]=math.random()*18+.01}
    local ws,hs=10^(math.random()*4-2),10^(math.random()*4-2)
    local s={pattern=p,type=1,fx=bx+dx,fy=by+dy,previousX=bx,previousY=by,
        wscale=i%2==0 and -ws or ws,hscale=hs,head=math.random()*360,
        Withspeedd=i%3==0,mx=dx,my=dy}
    local t=math.random()*3-1
    local radius=(p[7]+1)*math.max(ws,hs)
    local angle=math.random()*math.pi*2;local off=math.random()*2
    check(s,bx+t*dx+radius*off*math.cos(angle),by+t*dy+radius*off*math.sin(angle))
    if i%1000==0 then
        check(s,s.fx,s.fy)
        s.previousX,s.previousY=s.fx,s.fy;check(s,s.fx+radius,s.fy)
        s.wscale=0;check(s,s.fx,s.fy)
    end
end
for _,center in ipairs({0,1e-20,1e12,1e20,-1e20}) do
    for _,radius in ipairs({.001,1,16,1e6})do for _,delta in ipairs({-1e-6,0,1e-6})do
        check({pattern={[7]=radius},type=1,previousX=center-100,previousY=center,
            fx=center+100,fy=center,wscale=1,hscale=1,head=0},center,center+radius+1+delta)
    end end
end
assert(hits>1000,'未覆盖有效命中')
print(('PASS 永夜篇扫掠粗筛：%d组原判定完全一致，命中%d，未改椭圆/旋转/端点规则'):format(total,hits))
