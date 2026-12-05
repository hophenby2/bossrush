-- 驱动正式的碰撞/帧/Bomb入口，核对8帧边界及安卓第一击→中弹→第二击。
local function noop() end
max,min=math.max,math.min
player_lib={};plus={Class=function() return {} end}
IsValid=function(o) return type(o)=='table' and o.live~=false end
GROUP={ENEMY_BULLET=1,ENEMY_BULLET2=2,INDES=3}
SetAttr=function(o,k,v) o[k]=v end
object={Del=function(o) o.live=false end}
local effects,network,bombs=0,0,0
New=function() effects=effects+1;return {} end
local sounds={}
PlaySound=function(name)sounds[name]=(sounds[name] or 0)+1 end
GetResourceStatus=function()return 'global'end
SetResourceStatus=noop
CheckRes=function()return false end
LoadSound=noop
GameNet={miss=function() network=network+1 end}
lstg={var={},world={}}
stage={current_stage={stage_name='test',is_menu=false}}
GameDrops=dofile('THlib/drops.lua')
lstg.system={castCharge4=function(p) bombs=bombs+1;p.protect=300 end}
item={PlayerMiss=function() lstg.var.dead=lstg.var.dead+1 end}
dofile('THlib/player/player_system.lua')
local prototype=player_lib.system
local function setup(available,held)
    effects,network,bombs=0,0,0;sounds={}
    lstg.var={__drops_version=GameDrops.VERSION,dead=0};GameDrops.reset()
    lstg.var.upgrades.players[1].bombs=available
    local p={x=0,y=0,death=0,protect=0,A=2,B=2,grazer={},lh=0,slow=0,nextshoot=0,nextspell=0,nextsp=0,
        __shoot_count=0,supportx=0,supporty=0}
    local s=setmetatable({player=p,keyState={spell=held or false}}, {__index=prototype})
    s.updateKeyState=function(self) self.keyStatePre=self.keyState;self.keyState={spell=self.spell or false} end
    s.findTarget=noop
    s.doFrameEvent=function()
        player_lib.defaultFrameEvent['frame.updateDeathState'][2](p)
        player_lib.defaultFrameEvent['frame.updateVar'][2](p)
    end
    p._wisys={frame=noop}
    return p,s
end
local function hit(p,s)
    s:colli({live=true,colli=true,group=GROUP.ENEMY_BULLET})
    assert(sounds.pldead00==1,'碰撞当帧必须播放一次被弹音，不能等待决死/自动雷结果')
end
for frame=1,8 do
    local p,s=setup(3)
    hit(p,s)
    assert(p.death==98 and lstg.var.dead==0 and network==0 and effects==0,'命中当帧不能提交miss')
    for i=1,frame do s.spell=i==frame;s:frame() end
    assert(p.death==0 and not p.__deathbomb_pending and lstg.var.dead==0 and bombs==1,'第'..frame..'帧决死失败')
    for _=1,12 do s.spell=false;s:frame() end
    assert(lstg.var.dead==0 and effects==0 and network==0,'决死后仍登记死亡')
    assert(sounds.pldead00==1,'决死后重复播放被弹音')
end
for _,available in ipairs({3}) do
    local p,s=setup(available)
    hit(p,s)
    for i=1,8 do s.spell=available==0 and i==4;s:frame() end
    assert(p.death==90 and lstg.var.dead==0,'第8帧应仍可决死')
    s.spell=true;s:frame()
    assert(lstg.var.dead==1 and bombs==0 and effects==1 and network==1,'第9帧不能挽回miss')
    for _=1,4 do s:frame() end
    assert(lstg.var.dead==1 and network==1,'miss重复提交')
end
for _,fraction in ipairs({0,GameDrops.BOMB_FRAMES*10000-1}) do
    local p,s=setup(0)
    lstg.var.upgrades.players[1].bomb_fraction=fraction
    lstg.var.rogue_run={filters={rules={auto_bomb=true}}}
    hit(p,s)
    assert(p.death==90 and not p.__deathbomb_pending and lstg.var.dead==1 and network==1 and effects==1,
        '无雷必须在碰撞当帧提交一次死亡')
    GameDrops.onMiss(p) -- 死亡补给或下一帧恢复都不能挽回已经确认的死亡。
    for _=1,12 do s.spell=true;s:frame() end
    assert(lstg.var.dead==1 and network==1 and effects==1 and bombs==0,'补雷后错误触发自动/手动决死或重复miss')
end
local p,s=setup(3,true);hit(p,s);s.spell=true
for _=1,9 do s:frame() end
assert(lstg.var.dead==1 and bombs==0,'命中前一直按住X不能自动决死')
local now=1
lstg.AndroidClock=function() return now end
lstg.GetKeyState=function() return false end;lstg.GetLastKey=function() return 0 end
package.preload.keycode=function() return setmetatable({}, {__index=function(_,k) return k end}) end
setting={keys={spell=88},touchBombInterval=170}
GameNet=nil;ext={StageIsMenu=function() return false end}
local I=dofile('android/lua/input.lua')
local function firstTap()
    I.reset();now=now+1
    I.touch(1,480,270,'began');now=now+.02;I.touch(1,480,270,'ended')
    assert(I.lastTap,'第一击未保留')
end
p,s=setup(3);player=p
firstTap();hit(p,s);now=now+.06
I.touch(2,480,270,'began')
assert(I.pulses[88],'miss截断了双击')
s.spell=lstg.GetKeyState(88);s:frame()
assert(lstg.var.dead==0 and bombs==1 and p.death==0,'双击没有完成决死')
I.touch(2,480,270,'ended')
-- 原生旧作已有决死状态使用death=90，同样不能阻断第二击。
firstTap();p.death=90;p.original_deathbomb=6;now=now+.06
I.touch(2,480,270,'began');assert(I.pulses[88],'原作自机决死截断双击')
I.touch(2,480,270,'ended');p.original_deathbomb=nil
firstTap();p.death=90;now=now+.06
I.touch(2,480,270,'began');assert(not I.pulses[88],'已确认死亡仍响应双击')
print('PASS：有雷第1–8帧决死、无雷当帧死亡且补雷不能挽回、miss仅登记一次、安卓跨命中双击及原作决死。')

-- 旧作正式碰撞入口也按真实库存判断；风神录检查20点灵击火力而非Bomb字段。
local f=assert(io.open('THlib/sequence_player.lua','rb'));local source=f:read('*a');f:close()
local first=assert(source:find('function P.collide(p,other)',1,true))
local last=assert(source:find('local function move(p,key)',first,true))
local state,misses
local P={state=function()return state end,miss=function()misses=misses+1 end,systemSound=noop,clear=noop}
local compile=assert(loadstring('local P,live,min,floor=...\n'..source:sub(first,last-1)))
compile(P,IsValid,math.min,math.floor)
item.ClearBossBonus=noop;boss_group={}
for _,case in ipairs({{6,0,0,false},{6,1,0,true},{7,0,0,false},{7,1,0,true},
    {8,0,0,false},{8,1,0,true},{10,99,19,false},{10,0,20,true}}) do
    local game,stock,power,available=unpack(case)
    state={game=game,bombs=stock,power=power,border=0,time=0,machine='team0'};misses=0
    local actor={death=0,protect=0,x=0,y=0,original_game=game,original_data={deathbomb=6}}
    P.collide(actor,{})
    if available then assert(misses==0 and actor.original_deathbomb,'有雷的旧作自机丢失决死窗口')
    else assert(misses==1 and actor.original_respawn and not actor.original_deathbomb and not actor.original_death_freeze,
        '无雷的旧作自机没有当帧进入死亡流程') end
end
print('PASS 红/妖/永无雷当帧死亡，风神录按灵击火力判断；有雷窗口保留')
