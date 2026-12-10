-- 东方地灵殿：原始ECL/ANM/STD/SHT执行层，练习与完整道中共用。
local F=dofile('mod/GAME/original/11/practice.lua')
local Session=dofile('mod/GAME/original/11/session.lua')
local W={code='TH44',level=42,rows={},cards={},session=Session}
W.hud=dofile('mod/GAME/original/11/hud.lua')
TH44=W;_editor_class.TH44=W;GameContent.ports[42]=W
local machines={}
local labels={'灵梦 / 紫','灵梦 / 萃香','灵梦 / 文','魔理沙 / 爱丽丝','魔理沙 / 帕秋莉','魔理沙 / 荷取'}
local data=dofile('mod/GAME/original/11/players.lua').tables
for selection=0,5 do
    machines[#machines+1]={id=string.format('pl%02d%s',math.floor(selection/3),string.char(97+selection%3)),
        name=labels[selection+1],selection=selection,art=selection<3 and 'reimu' or 'marisa'}
end
NativePlayers.register(42,'TH44@BossRush',machines,{
    spawn=Session.spawn,
    reset=function(s,v,spell)
        local machine=assert(NativePlayers.machine(42,v.native_player_id));local config=assert(data[machine.id])
        s.life,s.power,s.bombs,s.lifeChip=spell and 0 or v.is_practice and 8 or 2,config.power_levels*config.power_unit,config.power_levels,0
        v.lifeleft,v.power,v.bomb=s.life,s.power,s.bombs
    end,
})
local bosses={'黑谷山女','水桥帕露西','星熊勇仪','古明地觉','火焰猫燐','灵乌路空','古明地恋'}
for _,case in ipairs(F.catalog.cases)do
    local band=tostring(case.id)..'a';local chapter=case.chapter==7 and 'EX'or tostring(case.chapter)
    boss.Define(band,bosses[case.chapter],nil,nil,{0,128},nil,'img_void',42)
    local class=_editor_boss[band..42];local init=class.init
    class.init=function(o,cards)
        init(o,cards)
        -- 分数、收卡状态和道具已由原作343结算；保留框架练习历史，避免再次发放默认奖励。
        o._bosssys.CheckGetCard=function(system)
            local result=o.original11_result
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
    card.original11_case=case
    function card:before()
        self.original11_started=false
        self.hide,self.colli,self._colli=true,false,false
        self.group=GROUP.GHOST;SetAttr(self,'colli',false)
        self.no_killeff,self.no_clear,self.__NoPlayerProtect=false,true,true
        self.__dieinstantly,self.__NoCleanBullet,self.__no_drop_explode_cherry=true,true,true
        self.ui.hide=true
        if self._bosssys.aura then self._bosssys.aura.hide=true end
    end
    function card:init()
        self.original11_root=Session.start(case)
        self.original11_started=true
        self.original11_finished=false
    end
    function card:frame()
        if not self.original11_started then return end
        if self.original11_finished then return end
        local root=self.original11_root
        if not root or not IsValid(root)then error('地灵殿练习执行体被提前释放')end
        local ended,reason=Session.finished(root)
        if ended then
            self.original11_finished=true
            self.timeout=reason=='timeout'or case.survival or case.script_phase or case.kind=='road'
            self.hp=0
        else
            local a=root.scene.boss_slots[0]
            if a then self.x,self.y=a.world.position[1],224-a.world.position[2]end
        end
    end
    function card:del()
        self.original11_result=self.original11_root and self.original11_root.scene.spell_result
        Session.stop();self.original11_root=nil
    end
    boss.card.add({{card,band}},42,'地灵殿 '..chapter..'面 '..case.title,case.id)
    W.cards[case.id]=card
    W.rows[#W.rows+1]={id=case.id,chapter=chapter,role=case.role,difficulty=case.difficulty,character=case.character,source=case.source}
end
function W.units()
    local entries={}
    for index,unit in ipairs(_sc_pr_table[42])do entries[unit.sc_group[1].card.card_id]={index=index,unit=unit}end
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
    -- 原始338(1)请求宿主结束章节，随后main继续等待，不会立即退出线程。
    while IsValid(root)and root.scene.transition~=1 and not scene.sequence_finished do task.Wait()end
    Session.stop()
end
function W.stop()Session.stop()end
-- 完整验收门禁由独立来源清单控制；系统与全量练习尚未验完时不能提升为complete。
W.validation_manifest={game=11,complete=true,cases=F.catalog.cases}
return W
