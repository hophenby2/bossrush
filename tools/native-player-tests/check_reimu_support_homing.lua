-- 正式灵梦射击入口与通用诱导运动：主炮不变，子机自动追踪并在目标失效后重新索敌。
local noop=function()end
for _,key in ipairs({'LoadTexture','LoadImage','LoadImageGroup','LoadAnimation','LoadPS',
    'SetImageCenter','SetAnimationState','CopyImage','SetImageState','PlaySound'})do _G[key]=noop end
function Class(base) return setmetatable({},{__index=base}) end
player_class={};player_lib={};player_bullet_straight={render=noop};object={}
GROUP={PLAYER_BULLET=3};LAYER={PLAYER_BULLET=-600}
function IsValid(o) return o and o.live~=false end
function GetDamageHandler(o) return o.damage end
abs,sign=math.abs,function(v)return v<0 and -1 or 1 end
cos,sin=function(a)return math.cos(math.rad(a))end,function(a)return math.sin(math.rad(a))end
function Angle(a,b)return math.deg(math.atan2(b.y-a.y,b.x-a.x))end
function Dist(a,b)return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)end
local enemies={}
function object.EnemyNontjtDo(fn)for _,e in ipairs(enemies)do fn(e)end end
local f=assert(io.open('THlib/player/player.lua','rb'));local code=f:read('*a');f:close()
local first=assert(code:find('function player_lib.CanTarget',1,true))
local last=assert(code:find('\nlocal SetImageState',first,true))
assert(loadstring(code:sub(first,last-1)))()
first=assert(code:find('player_bullet_trail = Class(object)',1,true))
last=assert(code:find('\nplayer_death_ef =',first,true))
assert(loadstring(code:sub(first,last-1)))()
function player_bullet_straight.init(o,img,x,y,v,a,dmg)
    o.img,o.x,o.y,o.v,o.rot,o.dmg=img,x,y,v,a,dmg
    o.vx,o.vy=v*cos(a),v*sin(a)
end
local shots={}
function New(cls,...)
    local o={class=cls};cls.init(o,...);shots[#shots+1]=o;return o
end
lstg={var={man=0}}
AfterFrame=noop
dofile('THlib/anm/original.lua')
dofile('THlib/player/reimu/reimu.lua')
local left={x=-150,y=200,colli=true,damage=noop}
local right={x=150,y=200,colli=true,damage=noop}
local ghost={x=0,y=100,colli=false,damage=noop}
enemies={left,ghost}
player={class=reimu_player,timer=4,x=0,y=-100,sp={{-30,-90},{-10,-80},{10,-80},{30,-90}}}
player_class.findtarget(player);assert(player.target==left,'索敌选中了不可受击对象')
reimu_player.shoot(player)
assert(#shots==6,'主炮或子机发弹数量改变')
for i=1,2 do local o=shots[i]
    assert(o.class==reimu_player.bullets.square and o.v==24 and o.rot==90 and o.dmg==2,'主炮参数改变')
end
for i=3,6 do local o=shots[i]
    assert(o.class==reimu_player.bullets.needle and o.v==26 and o.dmg==.3,'子机射速或伤害改变')
    reimu_player.bullets.needle.frame(o)
    assert(o.target==left and o.rot>90 and o.vx<0,'子机未转向左侧目标')
    left.live=false;enemies={right};player_class.findtarget(player)
    local before=o.rot;reimu_player.bullets.needle.frame(o)
    assert(o.target==right and o.rot<before and math.abs(o.vx^2+o.vy^2-26^2)<1e-6,'子机未重新索敌或改变了弹速')
    right.live=false;player_class.findtarget(player)
    before=o.rot;reimu_player.bullets.needle.frame(o);assert(o.rot==before,'无目标时应保持当前飞行方向')
    left.live,right.live=true,true;enemies={left,ghost};player_class.findtarget(player)
end
shots={};player.timer,lstg.var.man=8,80
reimu_player.shoot(player)
assert(#shots==10,'高火力主炮、子机或追加诱导弹数量改变')
for i=7,10 do
    local o=shots[i]
    assert(o.class==reimu_player.bullets.trail and o.v==15 and o.dmg==.65,'追加诱导弹速度或伤害改变')
    assert(o.reimu_vm.sprite==29,'追加诱导弹没有使用同一风神录A动画')
end
print('灵梦主炮、四子机及高火力追加弹参数、诱导和失效目标重选检查通过')
