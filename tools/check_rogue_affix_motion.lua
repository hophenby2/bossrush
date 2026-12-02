-- 实际作品后端的最终位移倍率；不改源速度、加速度、事件时钟或敌机速度。
arg={'rogue-affix-motion'}
local function read(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local setup=read('tools/check_stage.lua')
assert(loadstring(setup:sub(1,assert(setup:find('if path == "--all" then',1,true))-1)))()
local total=0
local function near(a,b,label) total=total+1;assert(math.abs(a-b)<1e-3,label..': '..tostring(a)..' / '..tostring(b)) end
local function clone(s) local t={};for k,v in pairs(s)do t[k]=v end;return t end
local rates={1,.8,1.2,.5,.6}
local function configure(rate)
    if rate==.5 or rate==.6 then
        local A=dofile('mod/rogue_affixes.lua');A.reset();A.bulletRate=rate*2
        A.barrier={l=-10000,r=10000,b=-10000,t=10000}
    else RogueAffixes={bulletRate=rate} end
end
local function beamRate(rate)return (rate==.5 or rate==.6)and rate*2 or rate end
for _,code in ipairs({'th37','th39'})do
    local R=dofile('mod/GAME/'..code..'/runtime.lua');R.sound=function()end
    for _,rate in ipairs(rates)do
        configure(rate)
        local c=R.controller({_live=true,x=0,y=100},code=='th37' and '585' or '146')
        local spec;for _,e in ipairs(c.pattern.emitters)do if e.kind=='batch' then spec=e;break end end
        local s=clone(assert(spec));s.controller,s.pattern=c,c.pattern;s.parentid,s.layerid=spec.id,spec.parentid
        s.fx,s.fy,s.life,s.type=317,200,500,code=='th37' and 1 or 52
        s.wscale,s.hscale,s.sonspeed,s.sonaspeed=1,1,2,0
        s.alpha,s.head,s.sonspeedd,s.Mist,s.Dispel,s.Afterimage,s.Outdispel=100,0,0,false,true,false,false
        s.Sonevents=nil;s.xscale,s.yscale=1,1
        local b=New(R.classes.projectile,s)
        for _=1,20 do b.class.frame(b) end
        near(s.fx-317,40*rate,code..'实际弹体位移');near(s.fy,200,code..'方向')
        near(s.sonspeed,2,code..'原始速度未被累计放大');near(b.vx,0,code..'无引擎二次积分')
        near(s.age,20,code..'事件时钟不变');R.clear(c)
    end
end
local R=dofile('mod/GAME/th38/runtime.lua')
for _,rate in ipairs(rates)do
    configure(rate)
    local c=R.controller(nil,'L/stage1/a');local shot,enemy
    local create=New
    New=function(cls,s,...)
        local b=create(cls,s,...)
        if cls==R.classes.projectile then shot=b elseif cls==R.classes.fairy then enemy=b end
        return b
    end
    for _=1,400 do R.step(c) end
    R.step(c);local ex,ey=enemy.x,enemy.y;R.step(c)
    near(enemy.x-ex,2.4*cos(280),'雪莲华敌机不应用弹速词条')
    near(enemy.y-ey,2.4*sin(280),'雪莲华敌机Y不应用弹速词条')
    for _=1,105 do R.step(c) end
    local b=assert(shot);local s=b.asl
    local x,y,speed,angle=b.x,b.y,s.speed,s.direction
    R.step(c)
    near(b.x-x,speed*.01*48*cos(angle)*rate,'雪莲华实际弹体X')
    near(b.y-y,speed*.01*48*sin(angle)*rate,'雪莲华实际弹体Y')
    near(s.speed,speed,'雪莲华原始速度未改');New=create;R.clear(c)
end
local F=dofile('mod/GAME/th38/fixed_laser.lua')
local M=dofile('mod/GAME/th38/moving_laser.lua')
local advance=dofile('mod/GAME/ports/mhj/straight_laser.lua')({},function()end,{firstType=0,outside=function()return false end})
for _,rate in ipairs(rates)do
    configure(rate)
    local e={events={},a54_2=100,a54_3=1,a54_5=0}
    local s={x=4.5,y=-5,direction=0,laserStyle=0,life=100,speed=2}
    F.init(s,e);F.step(s)
    near(s.x-4.5,.28*beamRate(rate),'固定激光头');near(s.lineLength,.07*beamRate(rate),'固定激光尾');near(s.life,99,'固定激光寿命')
    s={x=4.5,y=-5,direction=0,laserStyle=0,life=100,speed=2}
    M.init(s,e);M.step(s)
    near(s.x-4.5,.02*beamRate(rate),'移动激光头');near(s.lineLength,.005*beamRate(rate),'移动激光尾');near(s.speed,2,'移动激光源速度')
    s={age=1,life=100,fx=0,fy=0,mx=2,my=0,ax=0,ay=0,sonspeed=2,sonaspeed=0,sonspeedd=0,
        wscale=1,rwscale=1,rlongs=10,longs=10,alreadyLong=true,controller={slow=1},type=0}
    advance(s);near(s.fx,2*beamRate(rate),'幕华祭直线激光实际位移');near(s.mx,2,'幕华祭激光原始速度')
end
-- 夏夜祭运动内核为局部函数，读取正式函数体；sync只负责宿主坐标投影。
local text=read('mod/GAME/th40/native.lua')
local motion=text:match('(local function motion%(o%).-)\nlocal function cull')
local prelude=[=[
local cos,sin,sqrt,abs,max,pi=math.cos,math.sin,math.sqrt,math.abs,math.max,math.pi
local atan2,R=math.atan2,math.pi/180
local function clamp(x,a,b)return math.max(a,math.min(b,x))end
local function normalize(a)return a%360 end
local function valid(o)return false end
local function sync(o)o.x,o.y=o.cx-320,240-o.cy;o.vx,o.vy=0,0 end
]=]
local step=assert(loadstring(prelude..assert(motion)..'\nreturn motion'))()
for _,rate in ipairs(rates)do for _,mode in ipairs({'bullet','laser','ray','bend','enemy','effect','emitter'})do
    configure(rate)
    local o={mode=mode,emitter=mode=='emitter',cx=320,cy=240,direction=0,speed=2,scale_x=1,scale_y=1,accel=0,accel_angle=0,angle=0}
    for _=1,20 do step(o) end
    local affected=mode~='enemy' and mode~='effect' and mode~='emitter'
    near(o.cx-320,40*(affected and (mode=='bullet' and rate or beamRate(rate))or 1),'夏夜祭'..mode..'最终位移')
    near(o.speed,2,'夏夜祭源速度');near(o.vx,0,'夏夜祭无引擎二次积分')
end end
RogueAffixes=nil
print('词条实际运动检查通过：'..total..'项，四个手动积分后端与三种移动激光')
