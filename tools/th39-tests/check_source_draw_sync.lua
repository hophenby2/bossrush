-- 检查正式弹体入口同步原作图层/混合/逆序，并在状态复用时清除旧缓存。
arg={'th39-source-draw-sync'}
local f=assert(io.open('tools/check_stage.lua'));local source=f:read('*a');f:close()
assert(loadstring(source:sub(1,assert(source:find('if path == "--all" then',1,true))-1)))()
local calls,groups={},0
lstg.CreateSourceDrawGroup=function() groups=groups+1;return 50,groups end
lstg.SetSourceDrawOrder=function(b,anchor,group,layer,blend,serial,reverse)
    calls[#calls+1]={b,anchor,group,layer,blend,serial,reverse}
end
local R=dofile('mod/GAME/th39/runtime.lua');R.sound=function() end
local c=R.controller({_live=true,x=0,y=100},'144')
local c2=R.controller({_live=true,x=0,y=100},'144')
assert(c.sourceDrawAnchor==c2.sourceDrawAnchor and c.sourceDrawGroup<c2.sourceDrawGroup)
local function clone(o) local out={};for k,v in pairs(o) do out[k]=v end;return out end
local s=clone(c.emitters[1]);s.controller,s.pattern=c,c.pattern
s.fx,s.fy,s.life,s.type,s.serial,s.layerid=481,360,100,52,1,0
s.wscale,s.hscale,s.alpha,s.Mist,s.Blend=1,1,100,false,false
s.sonspeed,s.sonaspeed,s.Sonevents=0,0,nil
local b=New(R.classes.projectile,s)
assert(#calls==1 and calls[1][3]==c.sourceDrawGroup and calls[1][4]==0 and calls[1][5]==0 and not calls[1][7])
b.class.frame(b);assert(#calls==1,'逐帧重复重排未改变的弹体')
s.Blend=true;b.class.frame(b);assert(#calls==2 and calls[2][5]==1)
s.layerid=3;b.class.frame(b);assert(#calls==3 and calls[3][4]==3)
c.pattern.order=1;b.class.frame(b);assert(#calls==4 and calls[4][7] and b.layer==LAYER.ENEMY_BULLET,'逆序错误地改变宿主图层')
local reused=clone(s);reused.serial=2
local second=New(R.classes.projectile,reused)
assert(#calls==5 and calls[5][1]==second and calls[5][6]==2,'复用状态漏同步排序键')
lstg.SetSourceDrawOrder,lstg.CreateSourceDrawGroup=nil,nil
local legacy=dofile('mod/GAME/th39/runtime.lua');legacy.sound=function() end
local old=legacy.controller({_live=true,x=0,y=100},'144');old.pattern.order=1
local oldState=clone(s);oldState.controller,oldState.pattern=old,old.pattern
local oldBullet=New(legacy.classes.projectile,oldState)
assert(oldBullet.layer==LAYER.ENEMY_BULLET+.1,'无新原生接口时的回退被改变')
print('PASS 普通弹排序同步、动态混合/图层/逆序、状态复用、控制器创建与旧引擎回退')
