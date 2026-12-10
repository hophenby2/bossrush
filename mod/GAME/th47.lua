-- 东方封魔录：原TH02三型自机、原攻击函数表与双页VRAM显示。
local Session=dofile('mod/GAME/original/2/session.lua');local F=Session.practice
local W={code='TH47',level=45,session=Session,rows={},cards={}}
TH47=W;_editor_class.TH47=W;GameContent.ports[45]=W
local machines={};for shot=0,2 do machines[#machines+1]={id='pl'..shot,shot_type=shot,name='博丽灵梦 · '..({'A','B','C'})[shot+1],art='reimu'}end
NativePlayers.register(45,'TH47@BossRush',machines,{spawn=Session.spawn,reset=function(s,v,spell)
    s.life,s.power,s.bombs=spell and 0 or v.is_practice and 5 or 3,80,spell and 0 or 3;v.lifeleft,v.power,v.bomb=s.life,s.power,s.bombs
end})
W.hud={active=function()local m=Session.active;return m and m.root and IsValid(m.root)and not m.root.stopped end,
    layout=function()local m=Session.active;if m and m.root and IsValid(m.root)and not m.root.stopped then Session.engine.layout(m.root)end end}
local bosses={rika='里香',meira='明罗',stones='魔法石',marisa='雾雨魔理沙',mima='魅魔',sigma='Evil Eye Σ'}
for _,row in ipairs(F.cases)do
    local band=tostring(row.id)..'a';local label=row.kind=='road'and'道中'or row.role=='midboss'and'道中头目'or assert(bosses[row.boss])
    boss.Define(band,label,nil,nil,{0,112},nil,'img_void',45)
    local class=_editor_boss[band..45];local init=class.init
    class.init=function(o,cards)init(o,cards);o._bosssys.CheckGetCard=function(system)o._getcard,o._getscore,o._timeout=false,0,o.timeout;system:finishSpellHist(false);return true end;o._bosssys.resultSpell=function()end end
    local card=boss.card.New('',0,0,9999,1000);card.own_phase_display=true;card.phase_name=label..' · '..row.title;card.phase_kind=row.role;card.original02_case=row;card.native_no_timeout=row.no_timeout==true
    card.phase_source={chapter=row.chapter,kind=row.kind,source=row.source}
    function card:before()
        self.original02_started=false;self.hide,self.colli,self._colli=true,false,false;self.group=GROUP.GHOST;SetAttr(self,'colli',false)
        self.no_killeff,self.no_clear,self.__NoPlayerProtect=false,true,true;self.__dieinstantly,self.__NoCleanBullet,self.__no_drop_explode_cherry=true,true,true
        self.ui.hide=true;if self._bosssys.aura then self._bosssys.aura.hide=true end
        self.ui.drawhp,self.ui.drawname,self.ui.drawtime,self.ui.drawspell,self.ui.drawpointer=false,false,false,false,false
    end
    function card:init()self.original02_root=Session.start(row);self.original02_started,self.original02_finished=true,false end
    function card:frame()
        if not self.original02_started or self.original02_finished then return end;local root=self.original02_root;assert(root and IsValid(root),'封魔录练习执行体被提前释放')
        local ended,reason=Session.finished(root);if ended then self.original02_finished=true;self.timeout=reason=='script_boundary';self.hp=0 end
    end
    function card:del()Session.stop();self.original02_root=nil end
    boss.card.add({{card,band}},45,'封魔录 '..row.chapter..'面 '..label..' · '..row.title,row.id)
    W.cards[row.id]=card;W.rows[#W.rows+1]={id=row.id,chapter=row.chapter,role=row.role,difficulty=row.rank}
end
function W.units()
    local entries={};for i,u in ipairs(_sc_pr_table[45])do entries[u.sc_group[1].card.card_id]={index=i,unit=u}end
    local rows={};for _,row in ipairs(W.rows)do local entry=assert(entries[row.id]);for k,v in pairs(row)do entry[k]=v end;rows[#rows+1]=entry end
    table.sort(rows,function(a,b)local x,y=F.by_id[a.id],F.by_id[b.id];if x.stage~=y.stage then return x.stage<y.stage end;return a.id<b.id end);return rows
end
function W.runChapter(scene,chapter)
    local id=chapter.name=='EX'and 5 or assert(tonumber(chapter.name))-1;local root=Session.start(assert(F.roads[id]),{continuous=true})
    while IsValid(root)and not root.session.complete and not root.session.world.next_stage_requested and not scene.sequence_finished do task.Wait()end
    if root.session.complete or scene.sequence_finished then Session.stop()end
end
function W.stop()Session.stop()end
W.validation_manifest={game=2,complete=true,cases=F.cases}
return W
