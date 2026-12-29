-- roguelike 模式持续战斗至生命耗尽；所选卡池抽完后重新洗牌，不重置生命和强化。
-- 复用原卡的标定值，阶段倍率只作用于运行中的敌机，不改共享卡表、时限或弹幕。
local R={COUNT=10,MISS_LIMIT=3,NAME='RogueTen',BATTLE='RogueTen@RogueTen',RESULT='RogueResult@RogueTen',
    CHAIN_HP=0.15,CHAIN_TIME_FRAMES=3*60}
local titles=dofile('mod/rogue_titles.lua')
local affixes=dofile('mod/rogue_affixes.lua')
local tech=WarChronicleTech or dofile('mod/war_chronicle_tech.lua')
local checkpoint=dofile('mod/war_chronicle_save.lua')
R.tech=tech
R.checkpoint=checkpoint
R.modes={single={name=R.NAME,battle=R.BATTLE,result=R.RESULT,title='混沌模式',width=1,record='rogue10'},
    staged={name='RogueTwo',battle='RogueTwo@RogueTwo',result='RogueTwoResult@RogueTwo',title='挑战模式',width=1,record='rogue2',count=38,progression=true},
    affixed={name='RogueAffixed',battle='RogueAffixed@RogueAffixed',result='RogueAffixedResult@RogueAffixed',title='战记模式',width=1,record='rogue_affixed',count=38,progression=true,affixes=true},
    dual={name='RogueDuo',battle='RogueDuo@RogueDuo',result='RogueDuoResult@RogueDuo',title='双Boss随机十战',width=2,record='rogue_dual10'},
    chain={name='RogueChain',battle='RogueChain@RogueChain',result='RogueChainResult@RogueChain',title='接续模式',width=1,record='rogue_chain10',chain=true}}
local function misses() return lstg.var.dead end
local function mode(run) return R.modes[run and run.mode or 'single'] or R.modes.single end
function R.missLimit(run)
    run=run or lstg.var.rogue_run or {}
    return R.MISS_LIMIT+(run.extra_lives or 0)-(run.affix_life_penalty or 0)
end
function R.usesTitleOverlay()
    local run=lstg.var.rogue_run
    return run and not run.finished and stage.current_stage and stage.current_stage.stage_name==mode(run).battle
end
local function chainDone(b)
    if not IsValid(b) then return true,'gone' end
    if not b.is_combat or b.__is_waiting then return false end
    local maxhp=tonumber(b.maxhp)
    if maxhp and maxhp>0 and b.hp and b.hp<=maxhp*R.CHAIN_HP then return true,'hp' end
    local t3,timer=tonumber(b.t3),tonumber(b.timer)
    if t3 and timer and t3-timer<R.CHAIN_TIME_FRAMES then return true,'time' end
    return false
end
R.chainDone=chainDone
local function holdChainGhost(battle, previous, active)
    local previousAlive=false
    for _,b in ipairs(previous) do
        if IsValid(b) then previousAlive=true;break end
    end
    if not previousAlive then return end
    local watch={previous=previous,active={},groups={}}
    for _,b in ipairs(active) do
        if IsValid(b) then
            watch.active[#watch.active+1]=b
            watch.groups[#watch.groups+1]=b.group or GROUP.ENEMY
            b.group=GROUP.GHOST
        end
    end
    if #watch.active==0 then return end
    battle.rogue_chain_ghosts=battle.rogue_chain_ghosts or {}
    battle.rogue_chain_ghosts[#battle.rogue_chain_ghosts+1]=watch
end
local function releaseChainGhosts(battle)
    local watches=battle.rogue_chain_ghosts
    if not watches then return end
    for i=#watches,1,-1 do
        local watch=watches[i]
        local previousAlive=false
        for _,b in ipairs(watch.previous) do
            if IsValid(b) then previousAlive=true;break end
        end
        for j,b in ipairs(watch.active) do
            if IsValid(b) then b.group=previousAlive and GROUP.GHOST or watch.groups[j] end
        end
        if not previousAlive then table.remove(watches,i) end
    end
end
local poolSource=dofile('mod/rogue_pool.lua')
local staged=assert(loadfile('mod/rogue_staged.lua'))(poolSource)
local rogueMusic=dofile('mod/rogue_music.lua')
local encounter=dofile('mod/rogue_encounter.lua')
RogueBossHUD=dofile('mod/rogue_boss_hud.lua')
R.sources=poolSource.sources
R.defaultFilters=poolSource.defaults
R.copyFilters=poolSource.copy
R.buildPool=poolSource.build
function R.savedFilters(variant)
    local function upgraded(saved)
        local options=R.copyFilters(saved,variant)
        if not saved or not saved.stages then return R.defaultFilters(variant)end
        for _,code in ipairs({'TH44','TH45','TH46','TH47','TH48','TH49','TH50','TH51'})do
            if saved.stages[code]==nil then options.stages[code]=true end
        end
        if TH52 and saved.stages.TH52==nil then options.stages.TH52=true end
        for _,g in ipairs(dofile('mod/GAME/ports/lenen/installed.lua')) do
            if saved.stages[g.code]==nil then options.stages[g.code]=true end
        end
        if TH53 and saved.stages.TH53==nil then options.stages.TH53=true end
        return options
    end
    if variant=='staged' or variant=='affixed' then
        local key=variant=='affixed' and 'rogue_affixed' or 'rogue2'
        local options=upgraded(scoredata[key..'_filters'])
        -- 过去固定包含耐久卡，保存的true不是用户勾选过的新选项。
        if not scoredata[key..'_survival_configured'] then options.cards.survival=false end
        return options
    end
    return upgraded(scoredata.rogue10_filters)
end
-- 单人无限模式只需一个候选；双 Boss 与接续模式校验完整十战所需卡数。
function R.poolStatus(filters,width,variant)
    if variant=='staged' or variant=='affixed' then return poolSource.stageStatus(filters) end
    return poolSource.status(filters,width and R.COUNT*width or 1)
end
R.STAGE_COUNTS=poolSource.STAGE_COUNTS
-- 战斗和结算使用同一进度口径；模式2按抽卡路线的每面张数换算，不读取当前作品的面数。
function R.progressLabel(run)
    if mode(run).progression then return staged.label(run) end
    return tostring(math.max(1,math.floor(run.current or run.completed or 1)))
end
R.progressAlpha=staged.alpha
function R.afterLogic(scene)
    local run=lstg.var.rogue_run
    if scene and run and mode(run).progression and scene.stage_name==mode(run).battle and not run.finished then staged.choiceFrame(run) end
end

R.buildStagePool=poolSource.buildStages
function R.drawStages(seed,filters,run,first)
    return staged.draw(seed,filters,run,first)
end

function R.draw(seed,width,filters,wholePool)
    width=width or 1;assert(width==1 or width==2)
    local pool,total=R.buildPool(filters or (width==2 and R.defaultFilters('dual') or nil))
    assert(total>=(wholePool and 1 or R.COUNT*width),'所选随机卡池不足，不能跨池补抽')
    local count=wholePool and total or R.COUNT*width
    local gen=Rand();gen:Seed(seed)
    local cards={}
    for step=1,count do
        local available={};for _,bucket in ipairs(pool) do if #bucket.cards>0 then available[#available+1]=bucket end end
        assert(#available>0,'随机十战卡池不足')
        local bucket=available[gen:Int(1,#available)]
        cards[step]=table.remove(bucket.cards,gen:Int(1,#bucket.cards))
        if width==2 then
            for _,other in ipairs(pool) do
                for i=#other.cards,1,-1 do if other.cards[i].cardId==cards[step].cardId then table.remove(other.cards,i) end end
            end
        end
    end
    return cards
end
function R.start(variant,filters,restored,menuMusic)
    variant=variant or 'single'
    local config=assert(R.modes[variant])
    local configurable=variant=='single' or config.progression
    local options=R.copyFilters(configurable and (filters or R.savedFilters(variant)) or R.defaultFilters(variant),variant)
    local endless=variant=='single'
    local status=endless and R.poolStatus(options) or R.poolStatus(options,config.width,variant)
    if not status.valid then return false,status.message end
    if variant=='affixed' then
        lstg.var.player_name,lstg.var.rep_player='reimu_player','Reimu'
        if not restored then checkpoint.discard() end
    end
    lstg.var.rogue_restore=restored
    -- stage.group.Start立即序列化录像初态；筛选必须先写入lstg.var，不能只放在菜单对象里。
    lstg.var.rogue_filters=options
    lstg.var.rogue_variant=variant
    lstg.var.__rogue_deck_version=config.progression and 1 or nil
    lstg.var.__rogue_motion_version=config.affixes and 1 or nil
    lstg.var.rogue_tech=config.affixes and tech.snapshot() or nil
    local record=scoredata[config.record]
    lstg.var.rogue_extend_unlocked=config.progression and type(record)=='table'
        and type(record.cleared)=='number' and record.cleared>0 or false
    lstg.var.rogue_run=nil
    if variant=='single' then scoredata.rogue10_filters=R.copyFilters(options) end
    if config.progression then
        scoredata[config.record..'_filters']=R.copyFilters(options,variant)
        scoredata[config.record..'_survival_configured']=true
    end
    -- 续玩直接从标题进入，必须同时停止已播放的菜单曲和尚未执行的切歌协程。
    if stage.current_stage and stage.current_stage.is_menu then
        if ext.MusicChange then ext.MusicChange:stop() end
        -- 音乐条是标题init的局部对象，由菜单回调传入；拖动进度条还会绕过切歌器直接播放。
        if menuMusic and IsValid(menuMusic) then
            menuMusic.locked=true
            StopMusic(menuMusic.now)
            scoredata.music_bar_time=menuMusic.music_timer
        end
    end
    StopMusic('SCORE')
    lstg.var.current_system=''
    stage.group.Start(stage.groups[config.name])
    return true
end
function R.findEntry(key)
    local filters=R.defaultFilters()
    filters.stages.TH42=false
    filters.difficulties.extra=true;filters.encounters.road=true;filters.cards.survival=true
    for _,bucket in ipairs(R.buildPool(filters))do for _,entry in ipairs(bucket.cards)do
        if entry.key==key then return entry end
    end end
end
function R.continueGame(menuMusic)
    if not checkpoint.available() then return false,'续玩点已使用或不存在' end
    local restored=checkpoint.copy(checkpoint.peek())
    if not R.findEntry(restored.card.key) then return false,'续玩卡片已不在当前游戏中' end
    local filters=R.savedFilters('affixed')
    if not R.poolStatus(filters,1,'affixed').valid then filters=R.defaultFilters('affixed') end
    return R.start('affixed',filters,restored,menuMusic)
end
function R.interruptedResult()
    if not checkpoint.hasPending() then return false end
    local c=checkpoint.peek()
    if checkpoint.available() and R.findEntry(c.card.key) then return false end
    local run=checkpoint.interrupted(true)
    if not run then return false end
    lstg.var.rogue_run=run
    stage.Set('none',R.modes.affixed.result)
    return true
end
function R.requestNewGame(parent,open)
    if not checkpoint.available()then open();return end
    local dialog=New(SimpleChoose,parent,function()
        local run=checkpoint.abandon()
        if not run then return end
        lstg.var.rogue_run=run
        stage.Set('none',R.modes.affixed.result)
    end,function()end,'开启新游戏','是否放弃当前存档并开启新游戏？')
    dialog.pos,dialog.yes_text,dialog.no_text=2,'是','否'
    return dialog
end
function R.suspend(self,saveReplay)
    if self.rogue_finished then return end
    if misses()>=R.missLimit(lstg.var.rogue_run) then return R.finish(self,false,'death') end
    self.rogue_finished=true
    local run=lstg.var.rogue_run
    run.suspended=true
    staged.clearChoice(run);affixes.clear(run)
    run.stage_banner,run.banner_queue,run.card_title,run.special_intro=nil,{},nil,nil
    RogueBossHUD.clear()
    encounter.stop(self);rogueMusic.stop(self)
    stage.group.ReturnToTitle(saveReplay==true,0)
end
function R.finish(self,won,reason)
    if reason=='quit' then return R.suspend(self,false) end
    if self.rogue_finished then return end
    self.rogue_finished=true
    local run=lstg.var.rogue_run
    run.exit_reason=reason or (won and 'clear' or 'death')
    run.replay_available=not run.no_replay and ext.replay.IsRecording and ext.replay.IsRecording() or false
    staged.clearChoice(run)
    affixes.clear(run)
    run.stage_banner,run.banner_queue,run.card_title,run.special_intro=nil,{},nil,nil
    RogueBossHUD.clear()
    encounter.stop(self)
    -- 六面已经通关后，无尽挑战耗尽生命仍按胜利结算。
    run.won=run.cleared==true or (not run.endless and won and misses()<R.missLimit(run))
    run.finished=true
    rogueMusic.stop(self)
    if GameNet and GameNet.host() then GameNet.finish(run.won) end
    run.score=lstg.var.score;run.misses=lstg.var.dead;run.captures=lstg.var.getsc
    run.revives=lstg.var.revive and lstg.var.revive.used or 0
    run.elapsed=self.stop_watch:GetElapsed()
    if IsValid(player) then player.lock=true;player.protect=600 end
    if ext.replay.IsReplay() then
        ext.rep_over=true;ext.pop_pause_menu=true
        lstg.tmpvar.pause_menu_text={'再放送','返回标题菜单'}
    else
        if SaveResume then SaveResume.clear() end
        checkpoint.finish(run)
        -- 结算单独换场景，回收旧卡的子机、弹池和协程；录像只保留战斗部分。
        stage.Set('none',mode(run).result)
    end
end
function R.confirmResult(result)
    if result.confirmed then return end
    result.confirmed=true
    local run=result.run
    local names=stage.stages[result.group.title].save_replay
    local canSave=not run.no_replay and not ext.replay.IsReplay() and not (GameNet and GameNet.active())
        and run.replay_available and type(names)=='table' and #names>0
    local function back() stage.group.ReturnToTitle(false,run.won and 1 or 0) end
    if canSave then
        result.replay_saver=New(replay_saver,names,run.won and 1 or 0,back)
        menu.FadeIn(result.replay_saver,'left')
    else back() end
end
function R.renderRoundIntro()
    local run=lstg.var.rogue_run
    if ext.pause_menu and not ext.pause_menu:IsKilled() then return end
    if run and run.mode=='affixed' and stage.current_stage.stage_name==R.modes.affixed.battle then staged.renderIntro(run) end
end
local function runCards(self)
    local run=lstg.var.rogue_run
    task.Wait(60)
    local config=mode(run)
    local count=config.count or R.COUNT
    -- 正常入口已在独立资源任务中预载；续玩重建和独立工具入口仍可自行准备。
    if not self.rogue_resources_ready then self:prepareResources() end
    local function prepare(entry)
        local port=encounter.begin(self,entry)
        if GameHPScale then GameHPScale.enter(run.current) end
        local unit=assert(_sc_pr_table[entry.level][entry.index],'随机卡片已移除')
        local class=unit.sc_group[1].boss
        self.level=entry.level
        if port then encounter.prepare(self,entry,unit) end
        -- 首张卡的真实关卡背景整局保留；这里只切换音乐及当前符卡背景。
        if config.progression then
            -- 模式2整局连续轮播；换卡只更新攻击和符卡背景，不重启歌曲。
            self.rogue_scene_ready=true
            if not rogueMusic.start(self,class.bgm) then rogueMusic.resume(self) end
        elseif port then
            rogueMusic.stop(self)
            if self.now_music then StopMusic(self.now_music) end
            self.rogue_scene_ready=false
            -- Lua 原作后端须先装载本关资源，再由自身入口播放配乐。
            self.now_music=entry.level<=37 and class.bgm or nil
            if self.now_music then PlayMusic(self.now_music) end
        elseif not self.rogue_scene_ready then
            self.rogue_scene_ready=true
            self.now_music=class.bgm
            if class.bgm and not rogueMusic.start(self,class.bgm) then
                if not rogueMusic.resume(self) then PlayMusic(class.bgm) end
            end
        end
        if config.progression and not config.affixes then staged.announce(run) end
        player.protect=math.max(player.protect or 0,90)
        return unit
    end
    local function spawnSingle(unit)
        local active={}
        for i,part in ipairs(unit.sc_group) do active[i]=New(part.boss,{part.card}) end
        for i,b in ipairs(active) do
            for j,other in ipairs(active) do if i~=j then table.insert(b.otherboss,other) end end
        end
        return active
    end
    local function retire(active)
        for _,b in ipairs(active) do
            if IsValid(b) and IsValid(b.ui) then
                b.NotPlayTimeOutSound=true
                b.ui.no_infobar=true;b.ui.no_timeCounter=true;b.ui.no_pointer=true
            end
        end
    end
    if config.chain then
        local previous
        for index=1,R.COUNT do
            if misses()>=R.missLimit(run) then R.finish(self,false);return end
            run.current=index
            local entry=run.cards[index]
            local unit=prepare(entry)
            if index==1 then task.Wait(45) end
            local active=spawnSingle(unit)
            titles.announce(run,entry)
            -- 旧 Boss 死亡时不能清掉仍在战斗的其他 Boss 弹幕，结算 / 爆炸共用此开关。
            for _,b in ipairs(active) do b.__NoCleanBullet=true end
            if previous then holdChainGhost(self,previous,active) end
            previous=active
            while true do
                local done=true
                for _,b in ipairs(active) do if not chainDone(b) then done=false;break end end
                if done then break end
                task.Wait()
            end
            if misses()>=R.missLimit(run) then R.finish(self,false);return end
            run.completed=index
            if lstg.SystemLog then lstg.SystemLog('BOSSRUSH_CHAIN: advance '..index..'/'..R.COUNT..' '..entry.key) end
            if index==R.COUNT then R.finish(self,true);return end
            retire(active)
        end
        return
    end
    local index=run.resume_current and run.resume_current-1 or 0
    while run.endless or run.overtime or index<count or config.affixes and run.round==2 and index<count*2 do
        index=index+1
        if misses()>=R.missLimit(run) then R.finish(self,false);return end
        run.current=index
        local routeIndex=config.affixes and (index-1)%count+1 or index
        if config.affixes and not run.overtime then run.round_index=routeIndex end
        if run.endless then
            run.cardIndex=run.cardIndex+1
            if run.cardIndex>#run.cards then
                local previous=run.cards[#run.cards]
                run.cycle=run.cycle+1
                -- 每轮使用独立种子，抽卡不消耗弹幕随机数；只保留当前轮，避免无限积累路线。
                local seed=(run.seed+(run.cycle-1)*104729)%2147483647
                run.cards=R.draw(seed,1,run.filters,true)
                if #run.cards>1 and run.cards[1].cardId==previous.cardId then
                    run.cards[1],run.cards[2]=run.cards[2],run.cards[1]
                end
                run.cardIndex=1
            end
        end
        local first=run.endless and run.cardIndex or (routeIndex-1)*config.width+1
        local entry
        local restoring=run.resume_current==index
        if restoring then
            entry=assert(R.findEntry(run.restore_card),'续玩卡片已移除')
            if run.overtime then run.overtime_index=run.overtime_index+1
            else run.cards[first]=entry end
        elseif run.overtime then entry=staged.nextEndless(run) else entry=run.cards[first] end
        if config.progression and not run.overtime and not restoring then staged.record(run,entry) end
        local unit=prepare(entry)
        if config.affixes then
            local number=run.overtime and 7 or staged.position(routeIndex)
            local duration=affixes.begin(run,number,restoring and run.restore_tags or nil)
            titles.preview(run,entry)
            staged.announce(run)
            checkpoint.enter(run,entry)
            task.Wait(duration)
            affixes.activate(run)
        end
        -- 单 Boss 只保留首战入场；后续战在上一位死亡后立即创建。双 Boss 节奏不变。
        if index==1 and not config.affixes or config.width==2 then task.Wait(45) end
        local active,owners={},{}
        if config.width==2 then
            for side=1,2 do
                local card=run.cards[first+side-1]
                local owner=RogueDualRuntime.context(card.source,side==1 and 96 or -96)
                owners[side]=owner;active[side]=owner:spawn(card)
            end
            titles.announce(run,entry,run.cards[first+1])
            -- 两张不同卡各自结算，不能使用同卡双人的 otherboss 同步逻辑。
            while true do
                local alive=false
                for side,b in ipairs(active) do
                    if IsValid(b) then alive=true else owners[side]:cleanup() end
                end
                if not alive then break end
                task.Wait()
            end
        else
            active=spawnSingle(unit)
            titles.announce(run,entry)
            for _,b in ipairs(active) do while IsValid(b) do task.Wait() end end
        end
        run.card_title=nil
        local cleared=config.progression and not run.overtime and routeIndex==count
        if cleared then run.cleared=true;run.completed=index end
        if misses()>=R.missLimit(run) then R.finish(self,false);return end
        run.completed=index
        if config.affixes then tech.cleared(run,index) end
        if config.affixes and cleared then checkpoint.cardCleared(run,entry) end
        if lstg.SystemLog then lstg.SystemLog('BOSSRUSH_ROGUE: cleared '..index..((run.endless or run.overtime) and '' or '/'..count)..' '..entry.key) end
        local lifeRewards=config.affixes and affixes.lifeRewards(run) or 0
        if config.affixes then affixes.clear(run) end
        encounter.stop(self)
        for reward=1,lifeRewards do affixes.awardLife(run,(reward-(lifeRewards+1)/2)*32) end
        if cleared then
            staged.beginChoice(run)
            local choice=run.endless_choice
            while not choice.answer do task.Wait() end
            if config.affixes then
                if choice.answer==1 then R.finish(self,true,'fin');return end
                if choice.answer==3 and run.round==1 then
                    local special=misses()==0
                    staged.beginRound2(run,R.drawStages((run.seed+524287)%2147483647,run.filters,run),special)
                    local locked=player.lock
                    if special then player.lock=true end
                    while run.special_intro do task.Wait() end
                    if special then player.lock=locked end
                else staged.beginEndless(run,true) end
            else
                if choice.answer==2 then R.finish(self,true,'fin');return end
                staged.beginEndless(run,choice.answer==3)
            end
        end
        if config.width==2 then task.Wait(90) end
    end
    R.finish(self,true)
end
local panel=Class(object)
local tagPanel=Class(object)
local function register(variant,config)
    local group=stage.group.New('menu',{},config.name,false)
    local battle=stage.group.AddStage(config.name,config.battle,false)
    battle.displayname=config.title
    function battle:prepareResources()
        if config.affixes then affixes.prepare() end
        encounter.warmup(self)
        self.rogue_resources_ready=true
    end
    function battle:init()
        self.rogue_resources_ready=false
        self.rogue_finished=false
        self.rogue_scene_ready=false
        self.rogue_chain_ghosts=nil
        self:Option()
        local filters=R.copyFilters(lstg.var.rogue_filters,variant)
        local endless=variant=='single'
        local cards
        local legacy=ext.replay.IsReplay() and lstg.var.__rogue_deck_version~=1
        if config.progression then cards=R.drawStages(lstg.var.ran_seed,filters,{deck_legacy=legacy})
        else cards=R.draw(lstg.var.ran_seed,config.width,filters,endless) end
        lstg.var.rogue_run={mode=variant,seed=lstg.var.ran_seed,filters=filters,total=config.count or R.COUNT,
            cards=cards,current=0,completed=0,enhanced=not config.affixes and filters.rules.enhanced,
            round=1,
            cleared=false,extend_unlocked=lstg.var.rogue_extend_unlocked==true,
            endless=endless,cycle=1,cardIndex=0,deck_legacy=legacy}
        affixes.clear()
        self.AllowMissCount=R.missLimit(lstg.var.rogue_run)-1
        if config.affixes then
            local run=lstg.var.rogue_run
            run.tech=tech.copy(lstg.var.rogue_tech)
            run.tech_earned=0
            local effects=tech.effects(run)
            run.extra_lives=effects.life or 0;run.affix_life_penalty=0
            self.AllowMissCount=R.missLimit(run)-1
            -- Option已初始化道具状态；科技只在本局开始时叠加一次。
            for _,p in ipairs(lstg.var.upgrades.players)do
                p.blue=p.blue+math.floor((effects.recovery or 0)*10000+.5)
            end
            if lstg.var.rogue_restore then
                checkpoint.restore(run,lstg.var.rogue_restore)
                local entry=assert(R.findEntry(run.restore_card),'续玩卡片已移除')
                if not run.card_history then staged.record(run,entry) end
                if not run.overtime then R.drawStages(run.seed,filters,run,run.round_index+1) end
                run.cards[1]=entry
                if not run.overtime then run.cards[run.round_index]=entry end
            end
            self.AllowMissCount=R.missLimit(run)-1
        end
        if GameHPScale then GameHPScale.init(lstg.var.rogue_run) end
        -- 曲库取本模式四作的全部原有配乐，不因只选某一Boss而退化成单曲循环。
        local musicFilters=R.defaultFilters();musicFilters.cards.survival=true;musicFilters.encounters.road=true
        for _,source in ipairs(dofile('mod/rogue_ports.lua').sources) do musicFilters.stages[source.code]=false end
        rogueMusic.init(lstg.var.rogue_run,R.buildPool(musicFilters))
        self.level=29
        task.New(self,function() runCards(self) end)
        New(panel)
        if config.affixes then New(tagPanel) end
        if lstg.SystemLog then
            local keys={};for _,e in ipairs(lstg.var.rogue_run.cards) do keys[#keys+1]=e.key end
            lstg.SystemLog('BOSSRUSH_ROGUE: start seed='..lstg.var.ran_seed..' cards='..table.concat(keys,','))
        end
    end
    function battle:frame()
        encounter.frame(self.timer)
        staged.frame(lstg.var.rogue_run)
        affixes.frame(lstg.var.rogue_run)
        titles.frame(lstg.var.rogue_run)
        if GameHPScale then GameHPScale.frame() end
        releaseChainGhosts(self)
        if self.rogue_finished then stage.group.frame(self);return end
        if config.affixes and not ext.replay.IsReplay() then
            local order=ext.GetPauseMenuOrder()
            if order=='返回标题菜单' or order=='退出并保存录像' or order=='重新开始' or order=='推把' then
                ext.pause_menu_order=nil;lstg.var.timeslow=nil
                if order=='重新开始' or order=='推把' then R.finish(self,false,'abandon')
                else R.suspend(self,order=='退出并保存录像') end
                return
            end
        end
        if misses()>=R.missLimit() then R.finish(self,false);return end
        stage.group.frame(self)
    end
    function battle:render()
        stage.group.render(self)
    end
    function battle:del()
        staged.clearChoice(lstg.var.rogue_run)
        affixes.clear(lstg.var.rogue_run)
        RogueBossHUD.clear()
        encounter.stop(self)
        encounter.release()
        rogueMusic.stop(self)
    end
    local result=stage.New(config.result,false,true)
    result.group=group
    function result:init()
        -- stage表跨局复用；上一局确认后留下的状态不能隐藏本次按钮或屏蔽返回键。
        self.confirmed=false
        self.replay_saver=nil
        ext.notUIdraw=true
        mask_fader:Do('open')
        self.run=assert(lstg.var.rogue_run)
        self.lockUntil=45
        if not ext.replay.IsReplay() then
            local record=type(scoredata[config.record])=='table' and scoredata[config.record] or {}
            for _,key in ipairs({'played','cleared','best_score','best_completed'}) do
                if type(record[key])~='number' or record[key]<0 then record[key]=0 end
            end
            if not self.run.already_settled then
                tech.settle(self.run)
                record.played=record.played+1;record.cleared=record.cleared+(self.run.won and 1 or 0)
                record.best_score=math.max(record.best_score,self.run.score)
                record.best_completed=math.max(record.best_completed,self.run.completed)
            end
            checkpoint.settled(self.run)
            self.run.already_settled=true
            scoredata[config.record]=record;SaveScoreData();SaveSpellCardData()
        end
        PlayMusic('SCORE')
        if lstg.SystemLog then lstg.SystemLog('BOSSRUSH_ROGUE: result won='..tostring(self.run.won)..' completed='..self.run.completed) end
    end
    local function overButton(x,y,left,right) return x>=left and x<=right and y>=85 and y<=125 end
    function result:frame()
        if self.timer<self.lockUntil or self.confirmed then return end
        menu:Updatekey()
        local mouse=ext.mouse
        if menu:keyNo() or menu:keyYes() or (mouse:isDown(1) and overButton(mouse.x,mouse.y,380,580)) then R.confirmResult(self) end
    end
    -- SCORE 是全局资源，切场景不会卸载它；返回标题、重开和外部切场都须停播。
    function result:del()
        StopMusic('SCORE')
    end
    function result:render()
        if AndroidPortrait and AndroidPortrait.enabled() then return AndroidPortrait.result(self) end
        SetViewMode('ui');RenderClear(Color(255,12,21,36))
        local c=Color(255,225,241,250);local run=self.run
        ui:RenderText('title',run.won and '胜利' or '挑战结束',480,420,1.2,c,'centerpoint')
        ui.RunHUD.stage(R.progressLabel(run),480,270,560)
        ui.RunHUD.techEarnings(run,480,174)
        if not self.confirmed then
            SetImageState('white','',Color(255,29,64,85));RenderRect('white',380,580,85,125)
            ui:RenderText('title','确定',480,105,.8,c,'centerpoint')
        end
    end
end
-- 词条独立于进度HUD绘制，位于Boss UI与屏幕HUD下方。
function tagPanel:init() self.group=GROUP.GHOST;self.layer=LAYER.TOP-1 end
function tagPanel:render()
    local run=lstg.var.rogue_run
    if run then affixes.render(run) end
end
-- 战斗和结算共用数字排版，避免阶段号在不同场景采用不同口径。
function panel:init() self.group=GROUP.GHOST;self.layer=LAYER.TOP+90 end
function panel:render()
    local run=lstg.var.rogue_run
    if not run then return end
    if AndroidPortrait and AndroidPortrait.enabled() then
        AndroidPortrait.roguePanel(run);staged.render(run);titles.render(run);return
    end
    local previous=lstg.viewmode
    SetViewMode('ui')
    ui.RunHUD.stage(R.progressLabel(run),lstg.world.scrl/2,270,lstg.world.scrl,nil,staged.alpha(run))
    if run.preparing then
        local text=run.preloadTotal and ('加载资源 '..run.preloadIndex..' / '..run.preloadTotal) or '准备下一战…'
        ui:RenderText('title',text,lstg.world.scrl/2,220,.5,Color(255,255,255,255),'centerpoint')
    end
    if GameHPScale then GameHPScale.render(lstg.world.scrl/2,165) end
    staged.render(run)
    titles.render(run)
    if previous then SetViewMode(previous) end
end
register('single',R.modes.single)
register('staged',R.modes.staged)
register('affixed',R.modes.affixed)
register('dual',R.modes.dual)
register('chain',R.modes.chain)
RogueTen=R
return R
