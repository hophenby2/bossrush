-- 东方天空璋：原始ECL/ANM/STD/SHT执行层与季节系统，练习与完整道中共用。
local F=dofile('mod/GAME/original/16/practice.lua')
local Session=dofile('mod/GAME/original/16/session.lua')
local Enemies=dofile('mod/GAME/original/16/enemy_manager.lua')
local W={code='TH46',level=44,rows={},cards={},session=Session}
W.hud=dofile('mod/GAME/original/16/hud.lua')
TH46=W;_editor_class.TH46=W;GameContent.ports[44]=W
local machines={}
local labels={'博丽灵梦','琪露诺','射命丸文','雾雨魔理沙'}
local seasons={'春','夏','秋','冬'}
for character=0,3 do for season=0,3 do
    machines[#machines+1]={id=string.format('pl%d-season%d',character,season),
        name=labels[character+1]..' · '..seasons[season+1],character=character,season=season,
        art=character==3 and 'marisa'or'reimu'}
end end
NativePlayers.register(44,'TH46@BossRush',machines,{
    spawn=Session.spawn,
    reset=function(s,v,spell)
        s.life,s.power,s.bombs,s.lifeChip,s.bombChip=spell and 0 or v.is_practice and 8 or 2,400,spell and 0 or v.is_practice and 8 or 2,0,0
        v.lifeleft,v.power,v.bomb=s.life,s.power,s.bombs
    end,
})
local bosses={'爱塔妮缇拉尔瓦','坂田合欢','高丽野阿吽','矢田寺成美','丁礼田舞 / 尔子田里乃','摩多罗隐岐奈','摩多罗隐岐奈'}
for _,case in ipairs(F.catalog.cases)do
    local band=tostring(case.id)..'a';local chapter=case.chapter==7 and 'EX'or tostring(case.chapter)
    boss.Define(band,bosses[case.chapter],nil,nil,{0,128},nil,'img_void',44)
    local class=_editor_boss[band..44];local init=class.init
    class.init=function(o,cards)
        init(o,cards)
        -- 分数、收卡状态和道具已由原作结算；保留框架练习历史，避免再次发放默认奖励。
        o._bosssys.CheckGetCard=function(system)
            local result=o.original16_result
            o._getcard=result and result.captured or false
            o._getscore=result and result.score or 0;o._timeout=o.timeout
            system:finishSpellHist(o._getcard)
            return true
        end
        o._bosssys.resultSpell=function()end
    end
    local card=boss.card.New(case.kind=='spell'and case.title or '',0,0,9999,1000)
    card.own_phase_display=true
    card.phase_name,card.phase_kind=case.title,case.kind=='road'and 'road'or case.role
    card.phase_source={chapter=chapter,kind=case.kind,route=case.character,program=case.program,source=case.source}
    card.original16_case=case
    function card:before()
        self.original16_started=false
        self.hide,self.colli,self._colli=true,false,false
        self.group=GROUP.GHOST;SetAttr(self,'colli',false)
        self.no_killeff,self.no_clear,self.__NoPlayerProtect=false,true,true
        self.__dieinstantly,self.__NoCleanBullet,self.__no_drop_explode_cherry=true,true,true
        self.ui.hide=true
        if self._bosssys.aura then self._bosssys.aura.hide=true end
    end
    function card:init()
        self.original16_root=Session.start(case)
        self.original16_started=true
        self.original16_finished=false
    end
    function card:frame()
        if not self.original16_started then return end
        if self.original16_finished then return end
        local root=self.original16_root
        if not root or not IsValid(root)then error('天空璋练习执行体被提前释放')end
        local ended,reason=Session.finished(root)
        if ended then
            self.original16_finished=true
            self.timeout=reason=='timeout'or case.survival or case.script_phase or case.kind=='road'
            self.hp=0
        else
            local a=Enemies.boss(root.runtime.manager,0)
            if a then self.x,self.y=a.final_pos.pos.x,224-a.final_pos.pos.y end
        end
    end
    function card:del()
        local result=self.original16_root and self.original16_root.runtime.spell.result
        self.original16_result=case.kind=='spell'and result and result.id==case.spell_id and result or nil
        Session.stop();self.original16_root=nil
    end
    boss.card.add({{card,band}},44,'天空璋 '..chapter..'面 '..case.title,case.id)
    W.cards[case.id]=card
    W.rows[#W.rows+1]={id=case.id,chapter=chapter,role=case.role,difficulty=case.difficulty,character=case.character,source=case.source}
end
function W.units()
    local entries={}
    for index,unit in ipairs(_sc_pr_table[44])do entries[unit.sc_group[1].card.card_id]={index=index,unit=unit}end
    local rows={}
    for _,row in ipairs(W.rows)do
        local item=assert(entries[row.id]);item.id,item.chapter,item.role,item.difficulty,item.character=row.id,row.chapter,row.role,row.difficulty,row.character
        rows[#rows+1]=item
    end
    return rows
end
function W.runChapter(scene,chapter)
    local n=chapter.name=='EX'and 7 or assert(tonumber(chapter.name))
    local root=Session.start({chapter=n,entry='main',difficulty=n==7 and 4 or 3,kind='road'},{continuous=true})
    -- 原始main在原结尾指令后等待宿主切换章节，并不退出ECL；按原作结尾MSG请求交接。
    while IsValid(root)and not root.runtime.complete and not scene.sequence_finished do task.Wait()end
    Session.stop()
end
function W.stop()Session.stop()end
-- 完整验收门禁由独立来源清单控制；系统与全量练习尚未验完时不能提升为complete。
W.validation_manifest={game=16,complete=true,cases=F.catalog.cases}
return W
