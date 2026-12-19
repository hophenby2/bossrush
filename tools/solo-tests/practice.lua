-- 在同一进程模拟强化局、固定练习和旧版录像，不启动游戏或访问玩家存档。
local function noop() end
lstg={var={}}
stage={current_stage={AllowMissCount=2}}
AffixStatus,GameFeedback,GameQuiz={},{play=noop},{clearSelection=noop}
LoadTexture,LoadImageGroup,SetImageState,Include,New,PlaySound=noop,noop,noop,noop,noop,noop
object,Class={},function() return {} end
dofile('THlib/item/item.lua')
local D=dofile('THlib/drops.lua')
local H=dofile('THlib/rogue_hp.lua')
local v=lstg.var
v.__drops_version,v.__hp_scale_version=D.VERSION,H.VERSION
v.rogue_run={hp_growth={total=2}}
RogueAffixes={powerRate=2,hpRate=1.5}
local b={is_combat=true,current_card={is_combat=true,card_id=920409,t1=90,t3=3720}}
D.reset()
D.beginCard(b,b.current_card)
D.apply(1,1)
D.apply(1,2)
assert(D.award(b) and D.power(1)==2.4 and H.targetFactor(b)==3)
assert(H.health(b,100)==300)
-- 刻意保留上局的倍率、队列和词缀，验证练习保护不依赖入口的清理顺序。
v.is_practice,v.__fixed_practice=true,true
assert(not D.frame(stage.current_stage) and #v.upgrades.queue==0)
assert(not H.enabled() and H.factor(b)==1 and H.targetFactor(b)==1)
local maxhp,hp=H.health(b,1370,1210)
assert(maxhp==1370 and hp==1210)
assert(D.damage(10,{})==10 and D.damage(10,{_drop_bomb=true})==10)
assert(D.recoveryRate(1)==1 and D.hitboxScale(1)==1)
D.playerStep({})
assert(v.upgrades.players[1].bomb_fraction==10000)
D.reset()
for i=1,10 do
    D.beginCard(b,b.current_card)
    assert(not D.award(b))
    for option=1,3 do D.apply(1,option) end
    item.obj.addmisscount:collect()
end
assert(stage.current_stage.AllowMissCount==2 and v.upgrades.count==0)
assert(D.bombState(1)==3 and v.upgrades.players[1].red==10000 and v.upgrades.players[1].blue==10000)
for i=1,D.BOMB_FRAMES do D.playerStep({}) end
assert(D.bombState(1)==4)
-- 初版录像仍按原来的选择结算。
v.__fixed_practice,v.__hp_scale_version,v.rogue_run=nil,nil,nil
RogueAffixes=nil
assert(D.award(b))
D.apply(1,2)
item.obj.addmisscount:collect()
assert(D.power(1)==1.2 and stage.current_stage.AllowMissCount==3)
print('练习基础残机、火力、Bomb、Boss 血量和旧版奖励规则通过')
