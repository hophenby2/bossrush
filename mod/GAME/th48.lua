-- 东方幻想乡：PC-98原始MAIN、STD、攻击与16色光栅显示共用正式入口。
local Session=dofile('mod/GAME/original/4/session.lua')
local F=Session.practice
local W={code='TH48',level=46,session=Session,rows={},cards={}}
TH48=W;_editor_class.TH48=W;GameContent.ports[46]=W
local machines={}
for character=0,1 do for shot=0,1 do
    machines[#machines+1]={id=string.format('pl%d-%d',character,shot),character=character,shot_type=shot,
        name=(character==0 and'博丽灵梦'or'雾雨魔理沙')..' '..(shot==0 and'A'or'B'),art=character==0 and'reimu'or'marisa'}
end end
NativePlayers.register(46,'TH48@BossRush',machines,{spawn=Session.spawn,reset=function(s,v,spell)
    s.life,s.power,s.bombs=spell and 0 or v.is_practice and 8 or 2,128,spell and 0 or 2
    v.lifeleft,v.power,v.bomb=s.life,s.power,s.bombs
end})
W.hud={active=function()local m=Session.active;return m and m.root and IsValid(m.root)and not m.root.stopped end,
    layout=function()local m=Session.active;if m and m.root and IsValid(m.root)and not m.root.stopped then Session.engine.layout(m.root)end end}
local bosses={orange='奥莲姬',kurumi='胡桃',elly='艾丽',reimu='博丽灵梦',marisa='雾雨魔理沙',yuuka5='幽香',yuuka6='幽香',mugetsu='梦月',gengetsu='幻月'}
for _,case in ipairs(F.cases)do
    local band=tostring(case.id)..'a';local label=bosses[case.boss]or(case.kind=='road'and'道中'or'道中头目')
    boss.Define(band,label,nil,nil,{0,112},nil,'img_void',46)
    local class=_editor_boss[band..46];local init=class.init
    class.init=function(o,cards)
        init(o,cards)
        -- PC-98没有符卡奖励；分数及道具由原作管理器发放。
        o._bosssys.CheckGetCard=function(system)o._getcard,o._getscore,o._timeout=false,0,o.timeout;system:finishSpellHist(false);return true end
        o._bosssys.resultSpell=function()end
    end
    local card=boss.card.New('',0,0,9999,1000)
    card.own_phase_display=true;card.phase_name=label..' · '..case.title;card.phase_kind=case.role
    card.phase_source={chapter=case.chapter,kind=case.kind,character=case.character,source=case.source};card.original04_case=case
    function card:before()
        self.original04_started=false;self.hide,self.colli,self._colli=true,false,false;self.group=GROUP.GHOST;SetAttr(self,'colli',false)
        self.no_killeff,self.no_clear,self.__NoPlayerProtect=false,true,true
        self.__dieinstantly,self.__NoCleanBullet,self.__no_drop_explode_cherry=true,true,true
        self.ui.hide=true;if self._bosssys.aura then self._bosssys.aura.hide=true end
        self.ui.drawhp,self.ui.drawname,self.ui.drawtime,self.ui.drawspell,self.ui.drawpointer=false,false,false,false,false
    end
    function card:init()self.original04_root=Session.start(case);self.original04_started,self.original04_finished=true,false end
    function card:frame()
        if not self.original04_started or self.original04_finished then return end
        local root=self.original04_root;assert(root and IsValid(root),'幻想乡练习执行体被提前释放')
        local ended,reason=Session.finished(root)
        if ended then self.original04_finished=true;self.timeout=reason=='timeout'or reason=='script_boundary';self.hp=0 end
    end
    function card:del()Session.stop();self.original04_root=nil end
    boss.card.add({{card,band}},46,'幻想乡 '..case.chapter..'面 '..label..' · '..case.title,case.id)
    W.cards[case.id]=card;W.rows[#W.rows+1]={id=case.id,chapter=case.chapter,role=case.role,difficulty=case.rank,character=case.character}
end
function W.units()
    local entries={};for index,unit in ipairs(_sc_pr_table[46])do entries[unit.sc_group[1].card.card_id]={index=index,unit=unit}end
    local rows={};for _,row in ipairs(W.rows)do local item=assert(entries[row.id]);for key,value in pairs(row)do item[key]=value end;rows[#rows+1]=item end
    table.sort(rows,function(a,b)local x,y=F.by_id[a.id],F.by_id[b.id];if x.stage~=y.stage then return x.stage<y.stage end;return a.id<b.id end);return rows
end
function W.runChapter(scene,chapter)
    local id=chapter.name=='EX'and 6 or assert(tonumber(chapter.name))-1
    local root=Session.start(assert(F.roads[id]),{continuous=true})
    while IsValid(root)and not root.session.complete and not root.session.world.next_stage_requested and not scene.sequence_finished do task.Wait()end
    if root.session.complete or scene.sequence_finished then Session.stop()end
end
function W.stop()Session.stop()end
W.validation_manifest={game=4,complete=true,cases=F.cases}
return W
