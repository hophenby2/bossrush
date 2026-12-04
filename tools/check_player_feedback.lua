-- 只在实际事件边界提示：恢复一雷、拆库存雷、自动雷与封印开场。
local sounds,loaded={},{}
GetResourceStatus=function()return 'stage'end
SetResourceStatus=function()end
CheckRes=function(_,id)return loaded[id] end
LoadSound=function(id,path)local f=assert(io.open(path,'rb'));f:close();loaded[id]=true end
PlaySound=function(id)sounds[id]=(sounds[id]or 0)+1 end
lstg={var={__drops_version=9},world={}}
stage={current_stage={is_menu=false}}
local D=dofile('THlib/drops.lua');D.reset()
local p={x=0,death=90,__deathbomb_pending=true}
local run={mode='affixed',filters={rules={auto_bomb=true}}};lstg.var.rogue_run=run
lstg.system={castCharge4=function()end}
RogueAffixes={bombUsed=function()end}
local c=lstg.var.upgrades.players[1]
c.bomb_fraction=D.BOMB_FRAMES*10000-c.blue
D.playerStep(p)
assert(sounds.player_feedback_bomb_ready==1 and c.bombs==4 and c.bomb_fraction==0)
D.playerStep(p);assert(sounds.player_feedback_bomb_ready==1,'进度未满时重播')
c.bomb_fraction=0
D.drainBombGauge(p,1,1000)
assert(c.bombs==3 and sounds.invalid==1 and c.bomb_fraction==D.BOMB_FRAMES*10000*.99)
D.drainBombGauge(p,1,1000);assert(sounds.invalid==1,'扣进度时不能重复播放丢雷提示')
assert(D.autoBomb(p)and sounds.player_feedback_auto_bomb==1)
local F=GameFeedback
F.play('life');F.play('bomb_seal')
assert(sounds.extend==1 and sounds.player_feedback_bomb_seal==1)
local n=0;for _ in pairs(loaded)do n=n+1 end;assert(n==3)
print('PASS：真实Bomb恢复/漏油/自动雷事件、残机及封印提示，资源驻留全局且无同名冲突')
