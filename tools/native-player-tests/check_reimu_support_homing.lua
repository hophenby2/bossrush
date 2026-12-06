-- 正式灵梦射击入口与通用诱导运动：保留各路DPS，按TH10A间隔/速度发弹并重新索敌。
local noop=function()end
for _,key in ipairs({'LoadTexture','LoadImage','LoadImageGroup','LoadAnimation','LoadPS',
    'SetImageCenter','SetAnimationState','CopyImage','SetImageState','PlaySound'})do _G[key]=noop end
function Class(base) return setmetatable({},{__index=base}) end
player_class={};player_lib={};player_bullet_straight={render=noop,del=noop};object={}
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
player={class=reimu_player,timer=15,x=0,y=-100,sp={{-30,-90},{-10,-80},{10,-80},{30,-90}}}
player_class.findtarget(player);assert(player.target==left,'索敌选中了不可受击对象')
reimu_player.shoot(player)
assert(#shots==6,'主炮或子机发弹数量改变')
for i=1,2 do local o=shots[i]
    assert(o.class==reimu_player.bullets.square and o.v==24 and o.rot==90 and math.abs(o.dmg-1.8)<1e-8,'主炮间隔换算后的速度或伤害错误')
    assert(o.a==9 and o.b==24 and o.rect==true,'主炮没有沿用TH10A的18×48判定')
end
for i=3,6 do local o=shots[i]
    assert(o.class==reimu_player.bullets.needle and o.v==12 and math.abs(o.dmg-.9)<1e-8,'子机间隔换算后的速度或伤害错误')
    assert(o.a==8 and o.b==8 and o.rect==true,'普通诱导弹没有沿用TH10A的16×16判定')
    reimu_player.bullets.needle.frame(o)
    assert(o.target==left and o.rot>90 and o.vx<0,'子机未转向左侧目标')
    left.live=false;enemies={right};player_class.findtarget(player)
    local before=o.rot;reimu_player.bullets.needle.frame(o)
    assert(o.target==right and o.rot<before and math.abs(o.vx^2+o.vy^2-12^2)<1e-6,'子机未重新索敌或改变了弹速')
    right.live=false;player_class.findtarget(player)
    before=o.rot;reimu_player.bullets.needle.frame(o);assert(o.rot==before,'无目标时应保持当前飞行方向')
    left.live,right.live=true,true;enemies={left,ghost};player_class.findtarget(player)
end
shots={};player.timer,lstg.var.man=15,80
reimu_player.shoot(player)
assert(#shots==10,'高火力主炮、子机或追加诱导弹数量改变')
for i=7,10 do
    local o=shots[i]
    assert(o.class==reimu_player.bullets.trail and o.v==12 and math.abs(o.dmg-.4875)<1e-8,'追加诱导弹间隔换算后的速度或伤害错误')
    assert(o.reimu_vm.sprite==29,'追加诱导弹没有使用同一风神录A动画')
    assert(o.a==8 and o.b==8 and o.rect==true,'追加诱导弹没有沿用TH10A的16×16判定')
end
-- 运行真实shoot一整秒，核对每路发弹时刻、数量、总伤害；相位跨秒边界也不能漂移。
local source=dofile('mod/GAME/original/players/10.lua').pl00a
for _,power in ipairs({0,79,80,128})do for _,slow in ipairs({false,true})do for _,offset in ipairs({0,1,7,59})do
    shots={};lstg.var.man=power;player.__slow_flag=slow
    local rows=source.levels[slow and 10 or 5].shots
    local expected={square={rows[1],2,72},needle={rows[3],4,43.2},trail={rows[3],4,power>=80 and 23.4 or 0}}
    local totals={square=0,needle=0,trail=0};local counts={square=0,needle=0,trail=0}
    for frame=offset,offset+59 do
        player.timer=frame;shots={};reimu_player.shoot(player)
        local seen={square=0,needle=0,trail=0}
        for _,o in ipairs(shots)do
            local kind=o.class==reimu_player.bullets.square and 'square' or o.class==reimu_player.bullets.needle and 'needle' or 'trail'
            local row=expected[kind][1]
            assert(frame%row.interval==row.frame and o.v==row.speed,'发射时刻或速度与TH10A不符')
            totals[kind]=totals[kind]+o.dmg;counts[kind]=counts[kind]+1;seen[kind]=seen[kind]+1
            o.class.del(o)
        end
        for kind,rule in pairs(expected)do
            local number=frame%rule[1].interval==rule[1].frame and rule[3]>0 and rule[2] or 0
            assert(seen[kind]==number,'发弹漏拍或多发：'..kind)
        end
        AfterFrame()
    end
    for kind,rule in pairs(expected)do
        assert(math.abs(totals[kind]-rule[3])<1e-8,'原DPS没有保持：'..kind)
        assert(counts[kind]==(rule[3]>0 and rule[2]*60/rule[1].interval or 0),'一秒发弹数错误')
    end
end end end
print('灵梦TH10A射击时序/弹速、两档DPS、诱导及32组跨相位射击检查通过')
