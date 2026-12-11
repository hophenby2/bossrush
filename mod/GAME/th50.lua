-- 秋霜玉：原始C++定点逻辑、ECL/SCL和绘制共用正式入口。
local Session=dofile('mod/GAME/original/ssg/session.lua');local F=Session.practice
local W={code='TH50',level=48,session=Session,rows={},cards={}}
TH50=W;_editor_class.TH50=W;GameContent.ports[48]=W
NativePlayers.register(48,'TH50@BossRush',{
 {id='wide',weapon=0,name='VIVIT · 广域射击',art='reimu'},
 {id='homing',weapon=1,name='VIVIT · 诱导射击',art='reimu'},
 {id='laser',weapon=2,name='VIVIT · 激光射击',art='reimu'},
},{spawn=Session.spawn,reset=function(s,v,spell)
 s.life,s.power,s.bombs=spell and 0 or v.is_practice and 8 or 2,(v.is_practice or v.sequence_key=='ssg_extra')and 255 or 0,spell and 0 or 2
 v.lifeleft,v.power,v.bomb=s.life,s.power,s.bombs
end})
W.hud={active=function()local m=Session.active;return m and m.root and IsValid(m.root)and not m.root.stopped end,
 layout=function()local m=Session.active;if m and m.root and IsValid(m.root)and not m.root.stopped then Session.engine.layout(m.root)end end}
local difficulty={'Easy','Normal','Hard','Lunatic','Extra'}
local registration={};for _,case in ipairs(F.cases)do registration[#registration+1]=case end
table.sort(registration,function(a,b)return a.id<b.id end)
for _,case in ipairs(registration)do
 local band=tostring(case.id)..'a';local label=case.role=='road'and'道中'or'秋霜玉头目'
 boss.Define(band,label,nil,nil,{0,112},nil,'img_void',48)
 local cls=_editor_boss[band..48];local init=cls.init
 cls.init=function(o,cards)
  init(o,cards)
  o._bosssys.CheckGetCard=function(system)o._getcard,o._getscore,o._timeout=false,0,o.timeout;system:finishSpellHist(false);return true end
  o._bosssys.resultSpell=function()end
 end
 local card=boss.card.New('',0,0,9999,1000)
 card.own_phase_display=true;card.phase_name=case.title;card.phase_kind=case.role;card.ssg_case=case
 card.phase_source={chapter=case.chapter,kind=case.kind,source=case.source}
 function card:before()
  self.ssg_started=false;self.hide,self.colli,self._colli=true,false,false;self.group=GROUP.GHOST;SetAttr(self,'colli',false)
  self.no_killeff,self.no_clear,self.__NoPlayerProtect=false,true,true
  self.__dieinstantly,self.__NoCleanBullet,self.__no_drop_explode_cherry=true,true,true
  self.ui.hide=true;if self._bosssys.aura then self._bosssys.aura.hide=true end
  self.ui.drawhp,self.ui.drawname,self.ui.drawtime,self.ui.drawspell,self.ui.drawpointer=false,false,false,false,false
 end
 function card:init()self.ssg_root=Session.start(case);self.ssg_started,self.ssg_finished=true,false end
 function card:frame()
  if not self.ssg_started or self.ssg_finished then return end
  local root=self.ssg_root;assert(root and IsValid(root),'秋霜玉执行体被提前释放')
  local ended,reason=Session.finished(root)
  if ended then self.ssg_finished=true;self.timeout=reason=='script_boundary';self.hp=0 end
 end
 function card:del()Session.stop();self.ssg_root=nil end
 boss.card.add({{card,band}},48,'秋霜玉 '..difficulty[case.rank+1]..' '..case.chapter..'面 · '..case.title,case.id)
 W.cards[case.id]=card;W.rows[#W.rows+1]={id=case.id,chapter=case.chapter,role=case.role,difficulty=case.rank,stage=case.stage}
end
function W.units()
 local entries={};for index,unit in ipairs(_sc_pr_table[48])do entries[unit.sc_group[1].card.card_id]={index=index,unit=unit}end
 local rows={};for _,row in ipairs(W.rows)do local item=assert(entries[row.id]);for key,value in pairs(row)do item[key]=value end;rows[#rows+1]=item end
 local order={};for i,case in ipairs(F.cases)do order[case.id]=i end
 table.sort(rows,function(a,b)return order[a.id]<order[b.id]end);return rows
end
function W.runChapter(scene,chapter)
 local rank=({easy=0,normal=1,hard=2,lunatic=3,extra=4})[chapter.difficulty]
 local st=chapter.name=='EX'and 131 or assert(tonumber(chapter.name))
 local root=Session.start(assert(F.roads[rank..':'..st]),{continuous=true})
 while IsValid(root)and not Session.finished(root)do task.Wait()end
end
function W.stop()Session.stop()end
W.validation_manifest={game='ssg',complete=true,cases=F.cases}
return W
