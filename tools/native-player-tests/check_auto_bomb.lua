-- 执行正式碰撞/决死窗口、自动雷对象和库存入口，不读写用户存档。
local function read(path)local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local setup=read('tools/native-player-tests/check_deathbomb.lua')
setup=setup:sub(1,assert(setup:find('for frame=1,8 do',1,true))-1)
local checks=[=[
local checked,used,classes=0,0,0
local function check(v,label)assert(v,label);checked=checked+1 end
Class=function(base,methods,sort)
    classes=classes+1
    local c=setmetatable(methods or {},{__index=base});c.is_class=true
    if sort then for i,key in ipairs({'init','del','frame','render','colli','kill'})do c[i]=c[key]end end
    return c
end
GROUP.PLAYER_BULLET=4;LAYER={PLAYER=10}
Del=object.Del;sin=function(v)return math.sin(math.rad(v))end
cos=function(v)return math.cos(math.rad(v))end
int=math.floor
task=dofile('THlib/lib/Ltask.lua')or task
item.ClearBossBonus=noop;ext={achievement={get=noop}}
-- 执行主动/自动共用的释放入口及启动时登记的Circle_Attack，不另外创建类。
local circle=read('Resources/System/system.lua')
system={frame4_ChargeAction={noop,noop}}
local castStart=assert(circle:find('function system:castCharge4(',1,true))
local castEnd=assert(circle:find('function system:frame()',castStart,true))
assert(loadstring(circle:sub(castStart,castEnd-1)))();lstg.system=system
local circleStart=assert(circle:find('Circle_Attack = Class(object)',1,true))
assert(loadstring(circle:sub(circleStart)))()
for i,key in ipairs({'init','del','frame','render','colli','kill'})do Circle_Attack[i]=Circle_Attack[key]end
local born={};player_death_ef={};bomb_bullet_killer={}
New=function(cls,...)
    if cls==player_death_ef then effects=effects+1;return {} end
    local o={class=cls,live=true,colli=true,timer=0,x=0,y=0,vx=0,vy=0}
    if cls.is_class then
        check(cls[1]==cls.init,'雷对象必须使用启动时登记的引擎init回调')
        cls[1](o,...)
        if cls==Circle_Attack and not o.auto_owner then bombs=bombs+1 end
    elseif cls.init then cls.init(o,...)end
    born[#born+1]=o;return o
end
local miss=read('THlib/item/item_func.lua')
assert(loadstring(miss:sub(1,assert(miss:find('function item:_init_item()',1,true))-1)))()
local function begin(stock,enabled,sealed,bypass)
    local p,s=setup(stock);player=p
    lstg.var.man=0
    lstg.var.rogue_run={mode='affixed',filters={rules={auto_bomb=enabled}}}
    RogueAffixes={bomb_seal=sealed,bomb_unseal=bypass,bombUsed=function()used=used+1 end,onMiss=noop}
    born={};used=0
    return p,s,lstg.var.upgrades.players[1]
end
local function expire(p,s)
    local empty=GameDrops.bombState(p)<1
    hit(p,s)
    if empty then
        check(p.death==90 and not p.__deathbomb_pending and lstg.var.dead==1 and PlayerRespawn.hidden(p),
            '无雷碰撞当帧必须确认死亡并隐藏机体')
        for _=1,9 do s:frame() end
        return
    end
    for _=1,8 do s:frame()end
    check(p.death==90 and p.__deathbomb_pending and #born==0 and lstg.var.dead==0,'前8帧保留手动决死，不能提前自动放雷')
    s:frame()
end
for _,case in ipairs({{3,true,false,false,2},{3,nil,false,false,2},{3,true,true,true,1},{1,true,true,true,0}})do
    local p,s,c=begin(unpack(case));c.bomb_fraction=12345
    expire(p,s)
    check(p.death==0 and not p.__deathbomb_pending and lstg.var.dead==0 and network==0 and effects==0,'自动雷挽救死亡，不扣残、不记录Miss或死亡动画')
    check(c.bombs==case[5] and c.bomb_fraction==12345+9*c.blue,'自动雷按封印费用扣库存，不改自然恢复进度')
    check(used==1 and #born==1,'只创建一次短雷且只统计一次Bomb')
    local bomb=born[1]
    check(bomb.class==Circle_Attack and classes==1 and bomb.dmg==.25 and bomb.radius==160 and bomb._drop_bomb and p.protect<=96,
        '自动雷复用主动雷已登记的类，保留低伤害、96帧保护和雷伤倍率')
    p.x,p.y=35,-120;bomb.class.frame(bomb)
    check(bomb.x==35 and bomb.y==-120 and bomb.vy==0,'防护雷跟随本机，不能再被引擎向上积分')
    for _=1,8 do s:frame()end
    check(used==1 and c.bombs==case[5] and lstg.var.dead==0,'自动雷触发后不能重复扣雷或迟到登记Miss')
    local before=#born
    check(not GameDrops.bombInput(p,{spell=true},{}) and used==1 and c.bombs==case[5] and #born==before,
        '自动雷有效期间禁止主动雷，不扣库存、不重复统计或生成雷')
    -- 继续执行真实圆环协程，96帧后停止伤害，再用30帧淡出。
    for i=2,127 do bomb.timer=i;bomb.class.frame(bomb)end
    check(not IsValid(bomb) and not bomb.colli,'短雷结束后停碰撞并回收')
end
do
    local p,s,c=begin(4,true,false,false);expire(p,s)
    local bomb=p._original_bomb
    local elapsed=0
    while bomb.colli do
        check(not GameDrops.bombInput(p,{spell=true},{}) and c.bombs==3 and used==1,'自动雷每个有效帧都拦截主动雷')
        elapsed=elapsed+1;assert(elapsed<=97);bomb.timer=elapsed;bomb.class.frame(bomb)
    end
    check(not bomb.colli and IsValid(bomb),'自动雷停止伤害后进入视觉淡出')
    p.nextspell=0
    check(GameDrops.bombInput(p,{spell=true},{}) and c.bombs==2 and used==2,'视觉淡出期间恢复主动雷')
end
for _,case in ipairs({{0,true,false,false},{8,false,false,false},{2,true,true,false}})do
    local p,s,c=begin(unpack(case));c.bomb_fraction=12345
    expire(p,s)
    check(lstg.var.dead==1 and network==1 and effects==1 and used==0,'无库存、关闭自动雷或未破封时应正常Miss')
    check(c.bombs==3 and c.bomb_fraction==12345+9*c.blue,'真正Miss把雷库存重置为3，保留恢复进度')
    for _=1,4 do s:frame()end
    check(lstg.var.dead==1 and used==0,'确认死亡只结算一次')
end
for _,stock in ipairs({1,2,4})do
    local p,s,c=begin(stock,true,true,true)
    hit(p,s);s.spell=true;s:frame()
    check(c.bombs==math.max(0,stock-2) and bombs==1 and used==1 and lstg.var.dead==0,'手动破封雷同样双倍消耗且允许最后一雷')
    check(not p.__deathbomb_pending and p.death==0,'手动决死成功后不触发自动雷')
    local bomb=p._original_bomb
    check(bomb.class==Circle_Attack and not bomb.auto_owner and classes==1 and bomb.dmg==1 and bomb.radius==250 and bomb.vy==1,
        '主动雷也使用同一类，保留原伤害、半径及运动')
end
local p,s,c=begin(3,true,false,false)
hit(p,s);for _=1,8 do s:frame()end;s.spell=true;s:frame()
check(c.bombs==2 and bombs==0 and used==1,'第9帧输入不能同时再放一次手动雷')
p,s,c=begin(3,true,true,false)
check(not GameDrops.bombInput(p,{spell=true},{}) and c.bombs==3,'没有科技仍禁止手动封印雷')
lstg.var.rogue_run=nil;p.__deathbomb_pending=true
check(not GameDrops.autoBomb(p),'练习/顺序不启用随机模式的自动雷')
print('自动雷：8帧边界、关闭/封印、破封费用、Miss重置、跟随与真实短雷回收通过：'..checked..'项')
]=]
assert(loadstring('local read=...\n'..setup..checks))(read)
