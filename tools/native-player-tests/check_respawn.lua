-- 正式miss、键盘事件、安卓拖动和各作死亡计时共同驱动；不代替原生画面实测。
local noop=function()end
math.randomseed(1)
int,max,min=math.floor,math.max,math.min
sin=function(a)return math.sin(math.rad(a))end
cos=function(a)return math.cos(math.rad(a))end
player_lib={};plus={Class=function()return {}end}
lstg={var={dead=0,man=0,__touch_always=true,__touch_unlimited=true},world={l=-192,r=192,b=-224,t=224,
    pl=-192,pr=192,pb=-224,pt=224,scrl=100,scrr=484,scrb=40,scrt=488},
    GetKeyState=function()return false end,GetLastKey=function()return 0 end}
stage={current_stage={}};ext={StageIsMenu=function()return false end}
Forbid=function(x,a,b)return math.max(a,math.min(b,x))end
GROUP={GHOST=0,ENEMY_BULLET=1};LAYER={TOP=1000}
object={};Class=function(_,definition)return definition or {}end
_editor_class={};PlaySound=noop
ObjList=function()return function()end end
New=function(cls,...)local o={};if cls.init then cls.init(o,...)end;return o end
item={}
dofile('THlib/player/player_system.lua');dofile('THlib/item/item_func.lua')
package.preload.keycode=function()return setmetatable({},{__index=function(_,k)return #k+100 end})end
setting={keys={slow=16,shoot=90,spell=88},touchUnlimited=true}
dofile('THlib/lib/Linput.lua')
AndroidInput=dofile('android/lua/input.lua')
local R=PlayerRespawn
local p={name='Reimu',x=50,y=120,death=90,protect=0,hspeed=4,lspeed=2,
    __left_counting=0,__right_counting=0,__up_counting=0,__down_counting=0,
    lh=0,slow=0,nextshoot=0,nextspell=0,nextsp=0,__shoot_count=0,supportx=50,supporty=120}
player=p;KeyState={right=true,shoot=true,spell=true}
local s=setmetatable({player=p,_keys={right=true,shoot=true,spell=true},_keys_remove={},keyState={},keyStatePre={}},
    {__index=player_lib.system})
p._playersys=s;s.doKeyEvent=noop
local shots=0;s.shoot=function()shots=shots+1 end
AndroidInput.beginFrame();AndroidInput.touch(1,300,250,'began')
p.native_shoot_pending,p.native_bomb_pending=true,true
item.PlayerMiss(p)
assert(lstg.var.dead==1 and R.locked(p),'真正miss没有建立复活输入锁')
assert(not p.native_shoot_pending and not p.native_bomb_pending,'真正死亡后保留了尚未执行的攻击输入')
local events=player_lib.defaultFrameEvent
local age=0;local fx,fy=300,250
while R.locked(p)do
    age=age+1;assert(age<150,'复活输入锁没有释放')
    AndroidInput.beginFrame();fx,fy=fx+30,fy+20
    AndroidInput.touch(1,fx,fy,'moved');p.key={right=true,shoot=true,spell=true}
    AndroidInput.readMovement(p.key);p._touch_movement_used=nil
    s:updateKeyState();assert(not s.keyState.right and not s.keyState.shoot and not s.keyState.spell,'复活期间接收键盘/雷输入')
    events['frame.respawn'][2](p)
    p.__right_flag,p.__shoot_flag=true,true -- 即使本帧确认死亡前已有输入，也不能绕过锁。
    events['frame.move'][2](p);events['frame.control'][2](p,s)
    ApplyPendingTouchMovement(p)
    events['frame.updateVar'][2](p);R.frame(p)
    if age<=30 then assert(p.x==50 and p.y==120,'死亡演出等待期被拖动')
    else
        local t=age-31
        assert(p.x==0 and math.abs(p.y-(-256+math.floor(t*8000/60)/100))<1e-8,'键盘、拖动或边界裁切改写了TH10入场路径')
        assert(p.protect==279-t,'入场期间的无敌递减与TH10机器码不一致')
    end
end
assert(age==91 and p.y==-176 and shots==0,'入场位置、时长或输入锁错误')
assert(p.protect==219,'项目自机的280计时没有包含60帧入场及设置当帧')
for frame=1,219 do
    assert(p.protect==220-frame,'无敌时间没有按60Hz逐帧递减')
    events['frame.updateVar'][2](p)
end
assert(p.protect==0,'原作无敌计时没有结束')
ext.replay={IsReplay=function()return true end}
local old={x=0,y=0,protect=77};R.commit(old);R.enter(old,nil,1);R.frame(old);R.frame(old)
assert(old.protect==77 and not R.locked(old),'旧录像的死亡无敌时序被改写')
lstg.var.__miss_protect_version=1
local recent={x=0,y=0,protect=77};R.commit(recent);R.enter(recent,nil,1);R.frame(recent);R.frame(recent)
assert(recent.protect==210,'6.12.06.11录像没有保留旧计时')
lstg.var.__miss_protect_version=2
local current={x=0,y=0,protect=77};R.commit(current);R.enter(current,nil,1);R.frame(current)
assert(current.protect==279,'当前录像没有从280开始并在当帧递减')
current.protect=current.protect-1;R.frame(current)
assert(current.protect==278,'当前录像在入场结束时错误补回无敌')
for version=0,2 do
    lstg.var.__miss_protect_version=version>0 and version or nil
    local playback={x=0,y=0,protect=77,death=90};R.commit(playback)
    local first=version==2 and 31 or 41
    for frame=1,first do
        events['frame.respawn'][2](playback);playback.death=playback.death-1;R.frame(playback)
        assert((playback.__respawn.age~=nil)==(frame==first),'新旧录像的死亡等待起点改变：'..version)
    end
end
lstg.var.__miss_protect_version=2
ext.replay=nil
AndroidInput.beginFrame();p.key={};AndroidInput.readMovement(p.key);p._touch_movement_used=nil
ApplyPendingTouchMovement(p)
assert(p.x==0 and p.y==-176,'复活结束后追赶积攒的触点目标')
AndroidInput.touch(1,fx+12,fy+9,'moved');p.key={};AndroidInput.readMovement(p.key);p._touch_movement_used=nil
ApplyPendingTouchMovement(p);assert(p.x==12 and p.y==-167,'入场结束后触屏控制没有恢复')
AndroidInput.reset();p.key={};p.__right_flag=true;events['frame.move'][2](p)
assert(p.x==16,'入场结束后键盘控制没有恢复')
print('PASS 真正miss、TH10等待30帧/入场60帧/280无敌计时、键盘/雷/触屏锁定、触点无积压与解锁')

local D=dofile('THlib/native_player_death.lua')
local nativeState={}
NativePlayers={state=function()return nativeState end}
local timings={[35]={30,65,-180},[36]={0,160,-176.4},[37]={60,65,-400/3},
    [38]={0,71,-194},[39]={0,90,-176},[41]={0,90,-176}}
for level,case in pairs(timings)do
    local b={native_level=level,x=70,y=80,protect=200,death=90,native_death_clock=case[1],machine={fast=4}}
    D.miss(b);local n=0
    repeat
        n=n+1;assert(n<200,'原作自机复活锁未释放：'..level)
        D.frame(b);ApplyPendingTouchMovement(b)
        if b.protect>0 then b.protect=b.protect-1 end
        R.frame(b)
    until not R.locked(b)
    assert(n==case[2] and b.x==0 and math.abs(b.y-case[3])<1e-8,'原作自机复活时钟或终点错误：'..level)
    local duration=(level==35 or level==37) and 64 or level==38 and 70 or (level==39 or level==41) and 50 or 60
    assert(b.protect==279-duration,'原作自机无敌没有包含各自入场时间：'..level)
end
-- 原作NativePlayers.miss的真实扣命分支：结界破裂不算死亡，延迟演出前不提前扣命。
local f=assert(io.open('THlib/native_players.lua'));local text=f:read('*a');f:close()
local first=assert(text:find('function P.miss(',1,true));local last=assert(text:find('local function tick(p)',first,true))
local P={adapters={},state=function()return nativeState end,barriers=function(v)return v.barrier and v.barrier/100000 or 0 end}
assert(loadstring('local P,SourceDeath=...\n'..text:sub(first,last-1)))(P,D)
boss_group={}
nativeState={level=36,life=3,bombs=15,barrier=100000};local b={native_level=36,x=0,y=0}
P.miss(b);assert(nativeState.life==3 and nativeState.barrier==0 and not R.locked(b),'只破结界触发了复活入场')
nativeState={level=35,life=10,bombs=10,power=0};b={native_level=35,x=0,y=0,machine={art='reimu'}}
P.miss(b);assert(nativeState.life==10 and not R.locked(b),'死亡演出延期阶段提前扣命或锁定入场')
b.native_death_clock=30;P.miss(b)
assert(nativeState.life==5 and R.locked(b),'原作真正扣命没有建立复活锁')
print('PASS 六作原作死亡计时/入场终点、真正扣命、死亡延期与只破结界例外')

-- 真正碰撞入口：无雷不等原作命中窗口或延期扣命，有雷仍保留窗口。
local beginHit=assert(text:find('function Player:colli(other)',1,true))
local endHit=assert(text:find('function Player:render()',beginHit,true))
local collider={};P.out=function()return false end
assert(loadstring('local Player,P,SourceDeath,ActorCollision,OriginalBulletVisual=...\n'..text:sub(beginHit,endHit-1)))(
    collider,P,D,{contact=function()return true end},{cancel_bullet=noop})
for _,stock in ipairs({0,5}) do
    nativeState={level=35,life=10,bombs=stock,power=0}
    local actor={native_level=35,x=0,y=0,protect=0,death=0,machine={window=10,art='reimu'}}
    collider.colli(actor,{group=GROUP.ENEMY_BULLET})
    if stock==0 then
        assert(nativeState.life==5 and not actor.hit and actor.native_death_clock==0 and R.locked(actor),
            '无雷碰撞没有当帧扣命，或跳过了正常死亡演出')
        for _=1,30 do D.frame(actor) end
        assert(nativeState.life==5 and actor.native_death_clock==30,'原定延期结束时重复扣命')
    else assert(nativeState.life==10 and actor.hit==10 and not R.locked(actor),'有雷时丢失原作决死窗口') end
end
print('PASS 原作自机无雷碰撞当帧扣命，死亡演出保留；有雷仍保留决死')

-- Like Dreamer用原始_settleDeath区分免死雷与扣命，桥接在逻辑坐标/世界坐标之间同步入场。
LikeDreamer={};dofile('mod/GAME/ports/dreamer/LikeDreamer/core.lua')
local L=LikeDreamer;L.runtime={stage=true,routeMode=-1}
local cls={_spawnSpecial=noop,colli=function()error('复活锁没有拦住碰撞')end}
L.PlayerClass=cls
L.Reward={spendMental=function()lstg.var.bomb=0 end}
f=assert(io.open('mod/GAME/ports/dreamer/LikeDreamer/player.lua'));text=f:read('*a');f:close()
first=assert(text:find('function likedreamer_player:_settleDeath()',1,true))
last=assert(text:find('function likedreamer_player:_updateVisualFrame()',first,true))
assert(loadstring('local clamp,runtime,likedreamer_player=...\n'..text:sub(first,last-1)))(
    Forbid,function()return L.runtime end,cls)
local env={KeyIsDown=function()return true end}
cls.frame=function(o)
    assert(not env.KeyIsDown('right') and not env.KeyIsDown('spell'),'独立后端绕过输入锁')
    o.playerStateTimer=o.playerStateTimer-1
    if o.invulnerableFrames>0 then o.invulnerableFrames=o.invulnerableFrames-1 end
    if o.__respawn and o.__respawn.age then o.x,o.y=9999,9999 end -- 模拟后端的自动移动写入。
end
dofile('mod/GAME/ports/likedreamer_respawn.lua')(env,L)
local function ld()
    return {playerStateTimer=260,optionSlots={0,0,0,0},beingShotCount=0,invulnerableFrames=0,ldX=360,ldY=300,x=0,y=0}
end
local auto=ld();env.player=auto;lstg.var.lifeleft,lstg.var.bomb=2,1
cls._settleDeath(auto)
assert(lstg.var.lifeleft==2 and not R.locked(auto),'免死雷被误判为真正死亡')
local actual=ld();env.player=actual;lstg.var.bomb=0
cls._settleDeath(actual);actual.playerStateTimer=259
assert(lstg.var.lifeleft==1 and R.locked(actual),'独立后端扣命没有触发复活锁')
cls.colli(actual,{})
local n=0
repeat n=n+1;assert(n<120);cls.frame(actual)until not R.locked(actual)
local x,y=L.Core.toWorld(actual.ldX,actual.ldY,actual.ldX)
assert(n==100 and actual.x==0 and actual.y==-176 and math.abs(x)<1e-8 and math.abs(y+176)<1e-8,
    '独立后端覆盖了入场路径，或逻辑坐标没有同步')
assert(actual.invulnerableFrames==219 and actual.protect==219,'独立后端没有同步包含入场的原作计时')
assert(cls[3]==cls.frame and cls[5]==cls.colli,'独立后端原生回调没有接入桥接')
print('PASS Like Dreamer原始死亡结算、免死雷例外、键盘/碰撞锁定及坐标同步入场')
