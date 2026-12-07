-- 隐藏练习载体只属于宿主，不应令原作道中误判Boss仍在场。
arg={'th43-host-boss-isolation'}
local f=assert(io.open('tools/check_stage.lua'));local src=f:read('*a');f:close()
local popen=io.popen;io.popen=function()return nil end
assert(loadstring(src:sub(1,assert(src:find('if path == "--all" then',1,true))-1)))()
io.popen=popen
local originalClass=Class
Class=function(...)local c=originalClass(...);c.is_class=true;return c end
dofile('THlib/lib/Ltask.lua');SetAttr=rawset
bent_laser.RenderFunc,bent_laser.RenderFuncDeath={},{}
CheckRes=function()return nil end
_boss={_live=true}
dofile('tools/th43_registry.lua')
local R=TH43.runtime
assert(IsValid(_boss) and R.env._boss==false,'原作环境继承了宿主练习载体')
R.prepareSounds=function()end -- 本夹具只核对状态隔离，音频由原生练习验证。
R.env._boss={_live=true};R.reset(4,false)
assert(R.env._boss==false and IsValid(_boss),'切换道中未清理私有Boss状态或改动了宿主Boss')
local actual={_live=true}
local observed
local card=R.env.EGGlib.BossCard.createFullCard('probe','normal',{0,0,10},100,nil,
    function(o)observed=R.env._boss;assert(observed==o)end,function()end,function()end,function()end).main
card.before(actual)
assert(observed==actual and R.env._boss==actual and _boss~=actual,'实际Boss没有在原作prepare前交接')
R.clear(actual);assert(R.env._boss==actual,'清理本卡攻击误删仍有效的本作Boss引用')
R.reset(4,false);assert(R.env._boss==false,'回到道中后保留了本作Boss')
local M=R.env.EISlib.Bullet.Laser
local beam=R.env.New(M.lead_laser,1,1,0,0,10,-90,300,20,30,1,true,false,100)
assert(beam.IsLaser and beam.group==GROUP.GHOST and type(beam.len)=='table','派生GHOST激光没有被标记')
print('PASS 栖霞园宿主Boss隔离、实际Boss交接、道中重置及派生GHOST激光标记')
