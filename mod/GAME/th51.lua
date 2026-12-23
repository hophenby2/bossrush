local Session=dofile('mod/GAME/original/bsm/session.lua');local F=Session.practice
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
W.hud={active=Session.activeNow,layout=function()if Session.activeNow()then Session.layout(Session.active.root)end end}
local first={};F.by_id={}
local difficulty={'Easy','Normal','Hard','Lunatic'}
for _,case in ipairs(F.cases)do
 F.by_id[case.id]=case
 -- 鳶子道中通常用 CreateBossTalk 发三波弹后自行撤退，脚本没有受伤判定。
 case.script_phase=case.role=='road' or case.source=='stg/stage2/boss/02a_attack01.dnh'
 if case.role=='road'and not case.source:find('_after',1,true)then first[case.rank..':'..case.stage]=case end
 local band=tostring(case.id)..'a';local label=case.role=='road'and'道中'or'魔宝城头目'
 boss.Define(band,label,nil,nil,{0,112},nil,'img_void',49)
 local cls=_editor_boss[band..49];local init=cls.init
 cls.init=function(o,cards)
  init(o,cards)
  o._bosssys.CheckGetCard=function(system)o._getcard,o._getscore,o._timeout=false,0,o.timeout;system:finishSpellHist(false);return true end
  o._bosssys.resultSpell=function()end
 end
 local card=boss.card.New('',0,0,9999,1000)
 card.is_sc=case.role=='spell';card.own_phase_display=true;card.phase_name=case.title;card.phase_kind=case.role;card.bsm_case=case
 card.phase_source={chapter=case.chapter,kind=case.role,source=case.source}
 function card:before()
  self.bsm_started=false;self.hide,self.colli,self._colli=true,false,false;self.group=GROUP.GHOST;SetAttr(self,'colli',false)
  self.no_killeff,self.no_clear,self.__NoPlayerProtect=false,true,true
  self.__dieinstantly,self.__NoCleanBullet,self.__no_drop_explode_cherry=true,true,true
  self.ui.hide=true;if self._bosssys.aura then self._bosssys.aura.hide=true end
  self.ui.drawhp,self.ui.drawname,self.ui.drawtime,self.ui.drawspell,self.ui.drawpointer=false,false,false,false,false
 end
 function card:init()self.bsm_root=Session.start(case);self.bsm_started,self.bsm_finished=true,false end
 function card:frame()
  if not self.bsm_started or self.bsm_finished then return end
  local root=self.bsm_root;assert(root and IsValid(root),'魔宝城执行体被提前释放')
  local ended,reason=Session.finished(root)
  if ended then self.bsm_finished=true;self.timeout=reason=='script_boundary';self.hp=0 end
 end
 function card:del()Session.stop();self.bsm_root=nil end
 boss.card.add({{card,band}},49,'魔宝城 '..difficulty[case.rank+1]..' '..case.chapter..'面 · '..case.title,case.id)
 W.cards[case.id]=card;W.rows[#W.rows+1]={id=case.id,chapter=case.chapter,role=case.role,difficulty=case.rank,stage=case.stage}
end
function W.units()
 local entries={};for index,unit in ipairs(_sc_pr_table[49])do entries[unit.sc_group[1].card.card_id]={index=index,unit=unit}end
 local rows={};for _,row in ipairs(W.rows)do local item=assert(entries[row.id]);for key,value in pairs(row)do item[key]=value end;rows[#rows+1]=item end
 -- 机体分支的稳定编号在主路线之后，顺序目录按连续章节分组。
 table.sort(rows,function(a,b)
  if a.difficulty~=b.difficulty then return a.difficulty<b.difficulty end
  if a.stage~=b.stage then return a.stage<b.stage end
  return a.id<b.id
 end)
 return rows
end
function W.runChapter(scene,chapter)
 local rank=assert(({easy=0,normal=1,hard=2,lunatic=3})[chapter.difficulty])
 local root=Session.start(assert(first[rank..':'..chapter.name]),{continuous=true})
 while IsValid(root)and not Session.finished(root)do task.Wait()end
end
function W.stop()Session.stop()end
W.validation_manifest={game='bsm',complete=true,cases=F.cases}
return W
