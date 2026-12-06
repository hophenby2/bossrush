-- 确认扣命当帧不再绘制机体/子机/判定点/计量条；入场时恢复显示。
local R=dofile('THlib/player/respawn.lua')
local function read(path)local f=assert(io.open(path));local text=f:read('*a');f:close();return text end
local function method(path,first,last,prefix,...)
    local text=read(path);local start=assert(text:find(first,1,true));local stop=assert(text:find(last,start,true))
    assert(loadstring(prefix..text:sub(start,stop-1)))(...)
end
local base,reimu,grazer={},{},{}
method('THlib/player/player.lua','function player_class:render()','function player_class:colli',
    'local player_class,PlayerRespawn=...\n',base,R)
method('THlib/player/reimu/reimu.lua','function reimu_player:render()','local bullets = {}',
    'local reimu_player,player_class,PlayerRespawn=...\n',reimu,base,R)
method('THlib/player/player.lua','function grazer:render()','function grazer:colli',
    'local grazer,PlayerRespawn=...\n',grazer,R)
local gauge,body,support=0,0,0
GameDrops={renderBombGauge=function()gauge=gauge+1 end}
SetImageState=function()end
Render=function()support=support+1 end
lstg={world={l=-192,r=192,b=-224,t=224}}
local function noop()end
local p={x=40,y=80,graysmear={},timer=0,sp={{0,0},{0,0},{0,0},{0,0}},
    _playersys={keyState={},doRenderBeforeEvent=noop,doRenderAfterEvent=noop,
        render=function()body=body+1 end}}
assert(not R.hidden(p))
R.commit(p)
assert(R.hidden(p),'确认扣命当帧仍显示机体')
reimu.render(p);grazer.render({player=p})
assert(gauge==0 and body==0 and support==0,'死亡等待期间仍绘制机体/子机/判定点/计量条')
for _=1,30 do reimu.render(p) end
assert(gauge==0 and body==0 and support==0)
R.enter(p)
assert(not R.hidden(p),'从底部入场时没有恢复显示')
reimu.render(p)
assert(gauge==1 and body==1 and support==8,'入场机体、四子机或计量条没有恢复')
assert(not R.hidden({native_level=36,__respawn={}}) and not R.hidden({original_game=10,__respawn={}}),
    '覆盖了原作自机自身的死亡演出')
print('PASS 扣命当帧隐藏机体/四子机/判定点/雷条、死亡等待期间保持隐藏、底部入场恢复显示')
