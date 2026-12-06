-- 触点实际进入安卓输入链：停时丢弃增量，缓时拖动距离为三分之一，恢复后不补走。
package.preload.keycode=function() return setmetatable({}, {__index=function(_,k) return #k+100 end}) end
setting={keys={slow=16,shoot=90,spell=88},touchUnlimited=true}
lstg={var={__touch_always=true,__touch_unlimited=true},GetKeyState=function() return false end,GetLastKey=function() return 0 end,
    world={l=-192,r=192,b=-224,t=224,pl=-192,pr=192,pb=-224,pt=224,scrl=100,scrr=484,scrb=40,scrt=488}}
stage={current_stage={}};player={x=0,y=0,hspeed=4,lspeed=2,death=0}
ext={StageIsMenu=function() return false end}
local pause=0
GetCurrentSuperPause=function() return pause end
dofile('THlib/lib/Linput.lua')
local I=dofile('android/lua/input.lua')
local function near(a,b) assert(math.abs(a-b)<1e-8,tostring(a)..' / '..tostring(b)) end
local function start()
    I.reset();I.beginFrame();player.x,player.y=0,0
    I.touch(1,300,250,'began')
end
local function move(x,y)
    I.touch(1,x,y,'moved');player.key={};I.readMovement(player.key)
    player._touch_movement_used=nil;ApplyPendingTouchMovement(player)
end
start();move(330,280);near(player.x,30);near(player.y,30)
player.time_stop=true;I.beginFrame();move(390,340);near(player.x,30);near(player.y,30)
player.time_stop=false;I.beginFrame();move(396,346);near(player.x,36);near(player.y,36)
for _,kind in ipairs({'th08','native','global'}) do
    start()
    if kind=='th08' then player.th08_move_time_scale=1/3
    elseif kind=='native' then NativeTime={owner={},scale=.25}
    else lstg.var.timeslow=2 end
    move(330,280);near(player.x,10);near(player.y,10)
    player.th08_move_time_scale=nil;NativeTime=nil;lstg.var.timeslow=nil
    move(336,286);near(player.x,16);near(player.y,16)
end
for _,kind in ipairs({'superpause','native'}) do
    start();move(312,262)
    if kind=='native' then NativeTime={owner={},scale=.01} else pause=10 end
    I.beginFrame();move(372,322);near(player.x,12);near(player.y,12)
    NativeTime=nil;pause=0;I.beginFrame();move(378,328);near(player.x,18);near(player.y,18)
end
-- 停时必须阻断补偿；只有death数字而未提交扣命的临时状态，仍沿用移动端拖动选项。
start();player.lock=true;player.time_stop=true;move(330,280);near(player.x,0);near(player.y,0)
player.lock,player.time_stop=nil,nil;player.death=70;move(336,286);near(player.x,6);near(player.y,6)
-- 常规自机移动也调用正式事件，防止触点缩放后又被TH08倍率乘一次。
player_lib={};plus={Class=function() return {} end}
Forbid=function(v,a,b) return math.max(a,math.min(b,v)) end
dofile('THlib/player/player_system.lua')
start();player.th08_move_time_scale=1/3
player.__left_counting,player.__right_counting,player.__up_counting,player.__down_counting=0,0,0,0
I.touch(1,330,280,'moved');player.key={};I.readMovement(player.key)
player_lib.defaultFrameEvent['frame.move'][2](player)
near(player.x,10);near(player.y,10)
player.key={right=true};player.__right_flag=true
player_lib.defaultFrameEvent['frame.move'][2](player)
near(player.x,10+4/3)
print('触控停时、三类缓时、恢复无积压及死亡补偿检查通过')
-- 词条灵敏度只在触点到目标的换算时乘一次；引擎移动不得再次放大。
local A=dofile('mod/rogue_affixes.lua')
player.death,player.th08_move_time_scale,player.__right_flag=0,nil,false
for _,rate in ipairs({1.2,.8}) do
    A.playerRate=rate;start();move(330,280)
    near(player.x,30*rate);near(player.y,30*rate)
end
A.playerRate=1.2;start();player.key={right=true};player.__right_flag=true;player._touch_movement_used=nil
player_lib.defaultFrameEvent['frame.move'][2](player);near(player.x,4.8)
A.playerRate,A.slippery=1,true;player.__right_flag=false;player._affix_slide=nil
start();move(330,250);local before=player.x
I.touch(1,330,250,'ended');player.key={};I.readMovement(player.key)
assert(not player.key.touch_x,'打滑松手后不能继续拉回旧触点目标')
player._touch_movement_used=nil
player_lib.defaultFrameEvent['frame.move'][2](player)
assert(player.x>before,'拖动松手后应有惯性位移')
A.reset()
print('词条键盘速度、安卓灵敏度单次缩放及松手惯性通过')
-- 持有触点时也连续受重力影响；经过实际读入、目标追赶、限速和边界，不只单测位移函数。
AndroidInput=I
local function gravityFrame()
    I.beginFrame();local key={};I.readMovement(key)
    player.key=key;player._touch_movement_used=nil
    player_lib.defaultFrameEvent['frame.move'][2](player)
    return {key=key,x=player.x,y=player.y}
end
for _,unlimited in ipairs({false,true}) do for _,rate in ipairs({-1,.3,-.5,.15}) do
    A.reset();A.gravityRate=rate;lstg.var.__touch_unlimited=unlimited
    start();local frames={}
    for i=1,60 do
        if i==20 then I.touch(1,300,270,'moved') end
        frames[i]=gravityFrame()
    end
    local expected=60*rate*(lstg.world.t-lstg.world.b)/A.le04.FIELD_HEIGHT+20
    assert(math.abs(player.y-expected)<1/16,'按住/拖动抵消重力或重复施加重力')
    I.reset();player.x,player.y=0,0
    for _,frame in ipairs(frames) do
        player.key=frame.key;player._touch_movement_used=nil
        player_lib.defaultFrameEvent['frame.move'][2](player)
        near(player.x,frame.x);near(player.y,frame.y)
    end
end end
A.reset();A.gravityRate=-1;lstg.var.__touch_unlimited=true
I.reset();I.beginFrame();player.x,player.y=0,lstg.world.pb+16
I.touch(1,300,250,'began')
for i=1,90 do gravityFrame() end
near(player.y,lstg.world.pb+16)
I.touch(1,300,270,'moved');gravityFrame()
assert(player.y>lstg.world.pb+16,'贴边后重力目标积压，导致反向拖动失效')
I.touch(1,300,270,'ended');local y=player.y;gravityFrame()
assert(player.y<y,'松手后重力失效')
A.reset()
print('高/反重力持有与拖动、半强度、两种限速、逐帧录像重放及边界无积压通过')

-- 完整触屏链路：每次读入后走正式自机移动和AfterObjects，包含边界后的触点对齐。
local function slidingStart(unlimited)
    A.reset();A.slippery=true;lstg.var.__touch_unlimited=unlimited
    player._affix_slide=nil;player.slow=0;player.death=0;player.lock=nil;player.time_stop=nil
    player.__left_flag,player.__right_flag,player.__up_flag,player.__down_flag=false,false,false,false
    start()
end
local function slidingFrame(x,y,event)
    I.beginFrame()
    if event then I.touch(1,x,y,event) end
    local key,again={},{};I.readMovement(key);I.readMovement(again)
    assert(key.touch_x==again.touch_x and key.touch_y==again.touch_y,'读取触屏输入不能消费或改变目标')
    player.key=key;player._touch_movement_used=nil
    player_lib.defaultFrameEvent['frame.move'][2](player)
    A.afterObjects()
    return {key=key,x=player.x,y=player.y}
end
for _,unlimited in ipairs({false,true})do
    local tracks={}
    for _,held in ipairs({false,true})do
        slidingStart(unlimited)
        for frame=1,12 do slidingFrame(300+frame*8,250,'moved') end
        local origin=player.x
        if not held then I.touch(1,396,250,'ended') end
        local positions={}
        for frame=1,30 do positions[frame]=slidingFrame() end
        assert(player.x>origin,'手指静止或松开后未继续滑行')
        tracks[#tracks+1]=positions
    end
    for frame=1,30 do
        near(tracks[1][frame].x,tracks[2][frame].x);near(tracks[1][frame].y,tracks[2][frame].y)
    end
    slidingStart(unlimited);local records={}
    for frame=1,12 do records[#records+1]=slidingFrame(300+frame*8,250,'moved') end
    local before=player.x
    records[#records+1]=slidingFrame(388,250,'moved')
    assert(player._affix_slide.x>0 and player.x>=before-player.hspeed*.5,'减半打滑后反向更跟手，惯性状态仍先制动')
    for frame=2,30 do records[#records+1]=slidingFrame(396-frame*8,250,'moved') end
    assert(player._affix_slide.x<0,'反向输入未制动并转向')
    I.reset();player.x,player.y=0,0;player._affix_slide=nil
    for _,record in ipairs(records)do
        player.key=record.key;player._touch_movement_used=nil
        player_lib.defaultFrameEvent['frame.move'][2](player);A.afterObjects()
        near(player.x,record.x);near(player.y,record.y)
    end
    slidingStart(unlimited);slidingFrame(800,250,'moved')
    assert(player.x<=player.hspeed*.55+1e-6,'大幅拖动绕过半正常输入、半惯性位移的上限')
    slidingStart(unlimited);player.x=lstg.world.pr-8
    I.rebaseMovementTarget(player);player._affix_slide={x=4,y=0}
    for frame=1,12 do slidingFrame(300+frame*8,250,'moved')end
    near(player.x,lstg.world.pr-8)
    for frame=1,30 do slidingFrame(396-frame*8,250,'moved')end
    assert(player.x<lstg.world.pr-8-5,'贴边后目标积压，反向拖动无法离开边界')
end
A.reset()
print('小心地滑触屏持有/松手同轨、反向制动、不限速约束、贴边与逐帧录像重放通过')
