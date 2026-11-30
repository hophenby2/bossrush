-- 原作结束回调比较sc_bonus>0；宿主扔雷/超时后用nil表示失去奖励。
arg={'th43-finish-bonus'}
local f=assert(io.open('tools/check_stage.lua'));local src=f:read('*a');f:close()
assert(loadstring(src:sub(1,assert(src:find('if path == "--all" then',1,true))-1)))()
local originalClass=Class
Class=function(...) local c=originalClass(...);c.is_class=true;return c end
dofile('THlib/lib/Ltask.lua')
bent_laser.RenderFunc,bent_laser.RenderFuncDeath={},{}
CheckRes=function() return nil end
dofile('tools/th43_registry.lua')
local R=TH43.runtime;local E=R.env
NativePlayers={enabled=function()return false end}
local function host(bonus)
    local o=New(object);o.x,o.y,o.hp=0,144,0;o.sc_bonus=bonus
    o.scBreakEffect=function()end
    return o
end
local card=assert(TH43.cards[86407],'没有加载秘宝「致潘多拉」的真实结束回调')
for _,value in ipairs({false,0,123}) do
    local b=host(value~=false and value or nil)
    card.del(b)
    assert(b.sc_bonus==(value~=false and value or nil),'源回调结束后改变了宿主奖励失效语义')
    object.RawDel(b)
end
local seen
local probe=E.EGGlib.BossCard.createFullCard('结束奖励桥接','normal',{1,1,2},1,nil,
    function()end,function()end,function()end,function(b)seen=b.sc_bonus end).main
local b=host();probe.del(b)
assert(seen==0 and b.sc_bonus==nil,'源finish未得到数字0或未还原宿主nil状态')
probe=E.EGGlib.BossCard.createFullCard('结束奖励写入','normal',{1,1,2},1,nil,
    function()end,function()end,function()end,function(b)b.sc_bonus=777 end).main
b=host();probe.del(b);assert(b.sc_bonus==777,'覆盖了源回调主动写入的奖励值')
print('PASS 栖霞园真实秘宝结束回调：失去奖励/零分/正分，以及宿主nil语义和源主动赋值保留')
