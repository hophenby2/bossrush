local Session=dofile('mod/GAME/original/bsm/session.lua')
local W={code='TH51',level=49,session=Session,rows={},cards={}}
TH51=W;_editor_class.TH51=W;GameContent.ports[49]=W
NativePlayers.register(49,'TH51@BossRush',{
 {id='reimu_a',weapon=0,name='博丽灵梦 A',art='reimu'},
 {id='reimu_b',weapon=1,name='博丽灵梦 B',art='reimu'},
 {id='marisa_a',weapon=2,name='雾雨魔理沙 A',art='marisa'},
 {id='marisa_b',weapon=3,name='雾雨魔理沙 B',art='marisa'},
 {id='sanae_a',weapon=4,name='东风谷早苗 A',art='sanae'},
 {id='sanae_b',weapon=5,name='东风谷早苗 B',art='sanae'},
},{spawn=Session.spawn,reset=function(s,v,spell)
 s.life,s.power,s.bombs=spell and 0 or v.is_practice and 8 or 2,0,spell and 0 or 2
 v.lifeleft,v.power,v.bomb=s.life,s.power,s.bombs
end})
return dofile('mod/GAME/original/ph3_work.lua')(W,'魔宝城','bsm')
