-- 共享练习外壳和顺序入口，运行的攻击由各自的 DNH 目录决定。
return function(W,title,name)
local Session=W.session
local F=Session.practice
W.hud={active=Session.activeNow,layout=function()if Session.activeNow()then Session.layout(Session.active.root)end end}
local first,classes={},{};F.by_id={}
local difficulty={'Easy','Normal','Hard','Lunatic','Extra','Extra Easy'}
if name=='sp' then difficulty[6],difficulty[7]='Carrefour','Last Word' end
for _,case in ipairs(F.cases)do
 F.by_id[case.id]=case
 -- 鳶子道中通常用 CreateBossTalk 发三波弹后自行撤退，脚本没有受伤判定。
 case.script_phase=case.role=='road' or (W.level==49 and case.source=='stg/stage2/boss/02a_attack01.dnh')
 if case.role=='road'and not first[case.rank..':'..case.stage]then first[case.rank..':'..case.stage]=case end
 local band=tostring(case.id)..'a';local label=case.role=='road'and'道中'or title..'头目'
 -- ph3sx 的数百张卡共用同一套回调，按关卡和角色类型注册，避免耗尽引擎类编号。
 if name=='sp' then band='sp'..case.stage..case.role end
 if not classes[band] then
 classes[band]=true
 boss.Define(band,label,nil,nil,{0,112},nil,'img_void',W.level)
 local cls=_editor_boss[band..W.level];local init=cls.init
 cls.init=function(o,cards)
  init(o,cards)
  o._bosssys.CheckGetCard=function(system)o._getcard,o._getscore,o._timeout=false,0,o.timeout;system:finishSpellHist(false);return true end
  o._bosssys.resultSpell=function()end
 end
 end
 local card=boss.card.New('',0,0,9999,1000)
 card.is_sc=case.role=='spell';card.own_phase_display=true;card.phase_name=case.title;card.phase_kind=case.role;card.bsm_case=case
 card.phase_source={chapter=case.chapter,kind=case.role,source=case.source}
 function card:before()
  if name=='sp' then self.ID=tostring(case.id) end
  self.bsm_started=false;self.hide,self.colli,self._colli=true,false,false;self.group=GROUP.GHOST;SetAttr(self,'colli',false)
  self.no_killeff,self.no_clear,self.__NoPlayerProtect=false,true,true
  self.__dieinstantly,self.__NoCleanBullet,self.__no_drop_explode_cherry=true,true,true
  self.ui.hide=true;if self._bosssys.aura then self._bosssys.aura.hide=true end
  self.ui.drawhp,self.ui.drawname,self.ui.drawtime,self.ui.drawspell,self.ui.drawpointer=false,false,false,false,false
 end
 function card:init()self.bsm_root=Session.start(case);self.bsm_started,self.bsm_finished=true,false end
 function card:frame()
  if not self.bsm_started or self.bsm_finished then return end
  local root=self.bsm_root;assert(root and IsValid(root),title..'执行体被提前释放')
  local ended,reason=Session.finished(root)
  if ended then self.bsm_finished=true;self.timeout=reason=='script_boundary';self.hp=0 end
 end
 function card:del()Session.stop();self.bsm_root=nil end
 boss.card.add({{card,band}},W.level,title..' '..difficulty[case.rank+1]..' '..case.chapter..'面 · '..case.title,case.id)
 W.cards[case.id]=card;W.rows[#W.rows+1]={id=case.id,chapter=case.chapter,role=case.role,difficulty=case.rank,stage=case.stage}
end
function W.units()
 local entries={};for index,unit in ipairs(_sc_pr_table[W.level])do entries[unit.sc_group[1].card.card_id]={index=index,unit=unit}end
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
 local rank=assert(({easy=0,normal=1,hard=2,lunatic=3,extra=4,extra_easy=5,carrefour=5})[chapter.difficulty])
 local root=Session.start(assert(first[rank..':'..(chapter.name=='EX'and 7 or chapter.name=='CF'and 8 or chapter.name)]),{continuous=true})
 while IsValid(root)and not Session.finished(root)do task.Wait()end
end
function W.stop()Session.stop()end
W.validation_manifest={game=name,complete=true,cases=F.cases}
return W
end
