---=====================================
---stage group
---=====================================

----------------------------------------
---关卡组
local stage = stage
local stg = {}
stage.group = stg
stage.groups = {}

---新建关卡组
function stg.New(title, stages, name, allow_practice, difficulty)
    local sg = { title = title, number = #stages, _name = name }
    for i = 1, #stages do
        sg[i] = stages[i]
        local s = stage.New(stages[i])
        s.frame = stage.group.frame
        s.render = stage.group.render
        s.number = i
        s.group = sg
        sg[stages[i]] = s
        s.x, s.y = 0, 0
        s.name = stages[i]
    end
    if name then
        if stage.groups[name] then
            return stage.groups[name]
        end
        stage.groups[name] = sg
        local flag
        for _, c in ipairs(stage.groups) do
            if c == name then
                flag = true
                break
            end
        end
        if not flag then
            table.insert(stage.groups, name)
        end
    end
    sg.allow_practice = allow_practice or false
    sg.difficulty = difficulty or 1
    return sg
end

---为关卡组添加关卡
function stg.AddStage(groupname, stagename, allow_practice, sc_pr)
    if stage.stages[stagename] then
        return stage.stages[stagename]
    end
    if stage.groups[groupname] then
        local sg = stage.groups[groupname]
        sg.number = sg.number + 1
        table.insert(sg, stagename)
        local s = stage.New(stagename)
        if sc_pr then
            s.frame = stage.group.frame_sc_pr
        else
            s.frame = stage.group.frame
        end
        s.render = stage.group.render
        s.number = sg.number
        s.group = sg
        sg[stagename] = s
        s.x, s.y = 0, 0
        s.name = stagename
        s.allow_practice = allow_practice or false
        return s
    end
end

---为关卡的对应key赋值
function stg.DefStageValue(stagename, key, value)
    stage.stages[stagename][key] = value
end
local RetryCountToUnlockAchievement = 0

function stg.frame(self)
    ext.sc_pr = false
    cheat = lstg.var.cheat or false--读取本局开关，保留调试模式 F8 的切换结果。
    if not lstg.var.init_player_data then
        error('玩家数据加载失败')
    end
    local native=NativePlayers and NativePlayers.state()
    local failed
    if native then failed=NativePlayers.out()
    elseif self.AllowMissCount then failed=self.AllowMissCount < (lstg.var.dead) end
    if failed and not lstg.tmpvar.stage_failure_started then
        PlaySound("pldead01")
       --lstg.tmpvar.lost = true
       lstg.var.lost = true
        lstg.tmpvar.stage_failure_started = true
        lstg.tmpvar.noPause = true
        player.colli = false
        player.lock = true
        object.EnemyNontjtDo(function(b)
            task.Clear(b)
        end)
        object.BulletIndesDo(function(b)
            task.Clear(b)
        end)
        task.Clear(stage.current_stage)
        task.New(stage.current_stage, function()
            Failed_Show:Do(175)
            for i = 1, 160 do
                for _, v in pairs(EnumRes2('bgm')) do
                    if GetMusicState(v) == "playing" then
                        SetBGMVolume(v, 1 - i / 160)
                    end
                end
                task.Wait()
            end
            for _, v in pairs(EnumRes2('bgm')) do
                if GetMusicState(v) == "playing" then
                    StopMusic(v)
                end
            end
            mask_fader:Do("close")
            task.Wait(30)
            stg.FinishStage()
        end)
    end
    stg.frame_pause(self)
end
-- 答题冻结战斗时仍需处理暂停菜单，不能因此启动超额失误的原失败演出。
local function restartPractice(self)
    local v=lstg.var
    if self.group.sequence_key then
        OriginalSequence.start(self.group.sequence_key,v.practice_player or v.sequence_player,v.like_dreamer_loadout,v.sequence_practice_chapter)
    else stage.group.PracticeStart(self.name,self.name=='Spell Practice@Spell Practice',v.practice_player,v.like_dreamer_loadout) end
end
function stg.frame_pause(self)
    local order = ext.GetPauseMenuOrder()
    if order == "返回标题菜单" then
        lstg.var.timeslow = nil
        stage.group.ReturnToTitle(false, 0)
    end
    if order == "再放送" then
        lstg.var.timeslow = nil
        stage.Restart()
    end
    if order == "推把" then
        RetryCountToUnlockAchievement = RetryCountToUnlockAchievement + 1
        if RetryCountToUnlockAchievement >= 10 then
            ext.achievement:get(47)
        end
        lstg.var.timeslow = nil
        if lstg.var.is_practice then
            restartPractice(self)
        else
            if ContinueGame then
                stage.group.StartSaving()
            else
                stage.group.Start(self.group,lstg.var.like_dreamer_loadout)
            end
        end
    end
    if order == "退出并保存录像" then
        stage.group.ReturnToTitle(true, 0)
        lstg.tmpvar.pause_menu_text = nil
        lstg.tmpvar.death = true
        lstg.var.timeslow = nil
    end
    if order == "重新开始" then
        if lstg.var.is_practice then
            restartPractice(self)
        else
            if ContinueGame then
                stage.group.StartSaving()
            else
                stage.group.Start(self.group,lstg.var.like_dreamer_loadout)
            end
        end
        lstg.tmpvar.pause_menu_text = nil
        lstg.var.timeslow = nil
    end
end
function stg.frame_sc_pr()
    ext.sc_pr = true
    -- 符卡练习将调试无敌设置写入录像初态；接触消弹始终按当前碰撞规则处理。
    cheat = lstg.var.cheat or false
    if not lstg.var.init_player_data then
        error('玩家数据加载失败')
    end

    if lstg.var.dead >= 1 then
        if ext.replay.IsReplay() then
            ext.pop_pause_menu = true
            ext.rep_over = true
            lstg.tmpvar.pause_menu_text = { "再放送", "返回标题菜单" }
        else
            if cur_setting.SCAutoRetry then
                stage.Restart()
                lstg.var.timeslow = nil
            else
                ext.pop_pause_menu = true
                lstg.tmpvar.death = true
                lstg.tmpvar.pause_menu_text = { "重新开始", "退出并保存录像", "返回标题菜单" }
            end
        end
        lstg.var.dead = 0
    end
    local order = ext.GetPauseMenuOrder()
    if order == "推把" or order == "重新开始" then
        stage.Restart()
        lstg.tmpvar.pause_menu_text = nil
        lstg.var.timeslow = nil
    end
    if order == "返回标题菜单" then
        stage.group.ReturnToTitle(false, 0)
        lstg.var.timeslow = nil
    end
    if order == "再放送" then
        stage.Restart()
        lstg.var.timeslow = nil
    end
    if order == "重新开始" then
        stage.Restart()
        lstg.var.timeslow = nil
    end
    if order == "退出并保存录像" then
        stage.group.ReturnToTitle(true, 0)
        lstg.tmpvar.pause_menu_text = nil
        lstg.tmpvar.death = true
        lstg.var.timeslow = nil
    end
end

function stg.render()
    SetViewMode 'world'
    RenderClearViewMode(Color(255, 0, 0, 0))
end

function stg.Start(group,loadout,practice)
    local projectPractice=practice and type(lstg.var.practice_player)=='string' and lstg.var.practice_player:match('^project:')
    -- 写入开局快照，旧录像仍按当时的强化规则播放。
    lstg.var.__fixed_practice=practice==true or nil
    if practice then
        lstg.var.rogue_run=nil
        if RogueAffixes then RogueAffixes.reset() end
    end
    if not practice then lstg.var.practice_player=nil end
    lstg.var.__original_practice_version=nil
    lstg.var.__miss_protect_version=2
    lstg.var.__drops_version=GameDrops.VERSION;lstg.var.upgrades=nil
    if GameNet then GameNet.newRound() end
    -- 移动模式随关卡初态保存，录像与续玩不依赖之后的本机设置。
    lstg.var.__touch_unlimited=AndroidInput~=nil and setting.touchUnlimited==true
    lstg.var.__touch_always=AndroidInput~=nil and not BossRushDesktop
    lstg.var.__hp_scale_version=not practice and (group._name=='RogueTen' or group._name=='RogueTwo' or group._name=='RogueAffixed' or group._name=='RogueDuo' or group._name=='RogueChain') and 1 or nil
    lstg.var.__rogue_music_version=lstg.var.__hp_scale_version and 1 or nil
    lstg.var.__sequence_version=group.sequence_key and 1 or nil
    lstg.var.__sequence_system_version=group.sequence_key and not group.sequence_native and not projectPractice and SequenceResources and SequenceResources.VERSION or nil
    lstg.var.original_resources=nil -- 新录像初态只保存机体与系统版本，不能带入上一局的对象状态。
    if lstg.var.__sequence_system_version then lstg.var.__drops_version=0;lstg.var.upgrades=nil end
    if not group.sequence_key then lstg.var.original_resources=nil;lstg.var.sequence_player=nil end
    if not group.sequence_key then lstg.var.sequence_run=nil end
    if NativePlayers then
        NativePlayers.configure(not projectPractice and group.sequence_native and group.sequence_level,lstg.var.sequence_player,loadout)
    end
    lstg.var.is_practice = practice==true
    lstg.var.cheat = false--关卡练习和普通游玩都不给自机无敌
    stage.Set('save', group[1])
    stage.stages[group.title].save_replay = not (GameNet and GameNet.host()) and { group[1] } or nil
end

function stg.StartSaving()
    if not GameFeatures.resume then return end
    lstg.var.is_practice = false
    lstg.var.cheat = false--普通游玩不给自机无敌
    stage.Set('load to save')
    stage.stages[stage.groups["BossRush"].title].save_replay = {  }
    ext.saving.SaveManager:Refresh()
    local slot = ext.saving.SaveManager:GetRecord(1)
    for i = 1, #slot.stages do
        table.insert(stage.stages[stage.groups["BossRush"].title].save_replay, stage.groups["BossRush"][i])
    end
end

---@param sc_pr boolean @是否符卡练习（符卡练习时自机无敌）
function stg.PracticeStart(stagename, sc_pr, machine, loadout)
    local catalog=dofile('mod/original_practice.lua')
    if not catalog.canStart(stagename,sc_pr) then return false end
    lstg.var.__fixed_practice=true
    if RogueAffixes then RogueAffixes.reset() end
    lstg.var.__miss_protect_version=2
    lstg.var.__sequence_version,lstg.var.sequence_run=nil,nil
    lstg.var.sequence_practice_chapter=nil
    lstg.var.__sequence_system_version,lstg.var.original_resources,lstg.var.sequence_player=nil,nil,nil
    lstg.var.th38_route=nil
    lstg.var.theis_route=nil
    lstg.var.rogue_run=nil -- 从随机局返回后再练习，不继承上一局的阶段/血量倍率与资源显示。
    lstg.var.__drops_version=GameDrops.VERSION;lstg.var.upgrades=nil
    if GameNet then GameNet.newRound() end
    lstg.var.__touch_unlimited=AndroidInput~=nil and setting.touchUnlimited==true
    lstg.var.__touch_always=AndroidInput~=nil and not BossRushDesktop
    lstg.var.__hp_scale_version=nil
    lstg.var.__rogue_music_version=nil
    local practice=dofile('mod/practice_players.lua')
    local level=sc_pr and lstg.var.sc_group[1] or NativePlayers.practiceLevel(stagename)
    if not level then for _,entry in ipairs(catalog.stages) do
        if stagename==(entry.stageName or entry.code..'@BossRush') then level=entry.level;break end
    end end
    -- 录像在 stage.Set 前保存本次练习选择，单卡直接从注册项取得所属 Boss。
    lstg.var.__futari15_version=level==102 and 1 or nil
    if CavePractice and CavePractice.levels[level] then
        if sc_pr then
            local unit=_sc_pr_table[level][lstg.var.sc_group[2]]
            lstg.var.cave_key=unit.sc_group[1].card.cave_key or 'v15_216'
        elseif level==102 and not lstg.var.cave_key then
            lstg.var.cave_key='v15_216'
        end
        local chosen=assert(CavePractice.byKey[lstg.var.cave_key],'缺少虫姬练习选择')
        assert(chosen.level==level,'虫姬练习版本错误')
        lstg.var.__cave_version=CavePractice.version
    else
        lstg.var.cave_key,lstg.var.__cave_version=nil,nil
    end
    if level==101 then
        if sc_pr then
            local unit=_sc_pr_table[level][lstg.var.sc_group[2]]
            lstg.var.solo_key=unit.sc_group[1].card.solo_key
        end
        assert(SoloBoss.byKey[lstg.var.solo_key],'缺少单 Boss 战选择')
        lstg.var.__solo_version=SoloBoss.version
    else
        lstg.var.solo_key,lstg.var.__solo_version=nil,nil
    end
    if level==100 then
        lstg.var.__math_stage_version=StageTest.version
        if sc_pr then
            local unit=_sc_pr_table[level][lstg.var.sc_group[2]]
            lstg.var.math_stage_cards={unit.sc_group[1].card.math_index}
        end
    else
        lstg.var.__math_stage_version,lstg.var.math_stage_cards=nil,nil
    end
    local key=machine or practice.default(level,lstg.var.practice_player)
    practice.configure(level,key,loadout)
    lstg.var.is_practice = true
    lstg.var.cheat = sc_pr or false--先写 lstg.var，下一行 stage.Set 会把它一起存进录像
    stage.Set('save', stagename)
    stage.stages[stage.stages[stagename].group.title].save_replay = { stagename }
end

function stg.FinishStage()
    local self = stage.current_stage
    local group = self.group
    if self.number == group.number or lstg.var.is_practice then
        if SaveResume and not ext.replay.IsReplay() then SaveResume.clear() end
        if ext.replay.IsReplay() then
            ext.rep_over = true
            ext.pop_pause_menu = true
            lstg.tmpvar.pause_menu_text = { "再放送", "返回标题菜单" }
        else
            if lstg.var.is_practice then
                stage.group.ReturnToTitle(true, 0)
            else
                stage.group.ReturnToTitle(true, 1)
            end
        end
    else
        if ext.replay.IsReplay() then
            -- 载入关卡并执行录像
            stage.Set('load', ext.replay.GetReplayFilename(), ext.replay.GetReplayStageName(ext.replay.GetCurrentReplayIdx() + 1))
        else
            -- 载入关卡并开始保存录像
            stage.Set('save', group[self.number + 1], nil)
            if stage.stages[group.title].save_replay then
                table.insert(stage.stages[group.title].save_replay, group[self.number + 1])
            end
            if group == stage.groups["BossRush"] and not (GameNet and GameNet.host()) then
                ext.saving.Save(stage.stages[group.title].save_replay)
            end
        end
    end
end

function stg.FinishReplay()
    local self = stage.current_stage
    local group = self.group
    if ext.replay.IsReplay() then
        if self.number == group.number or lstg.var.is_practice then
            ext.rep_over = true
            ext.pop_pause_menu = true
            lstg.tmpvar.pause_menu_text = { "再放送", "返回标题菜单" }
        else
            -- 载入关卡并执行录像
            stage.Set('load', ext.replay.GetReplayFilename(), ext.replay.GetReplayStageName(ext.replay.GetCurrentReplayIdx() + 1))
        end
    end
end

function stg.GoToStage(number)
    local self = stage.current_stage
    local group = self.group
    number = number or self.number + 1
    if number > group.number or lstg.var.is_practice then
        if lstg.var.is_practice then
            stage.group.ReturnToTitle(true, 0)
        else
            stage.group.ReturnToTitle(true, 1)
        end
    else
        if ext.replay.IsReplay() then
            stage.Set('load', ext.replay.GetReplayFilename(), group[number])
        else
            stage.Set('save', group[number])
            if stage.stages[group.title].save_replay then
                table.insert(stage.stages[group.title].save_replay, group[number])
            end
        end
    end
end

function stg.FinishGroup()
    stage.group.ReturnToTitle(true, 1)
end

function stg.ReturnToTitle(save_rep, finish)
    local run=lstg.var.rogue_run
    if run and run.mode=='affixed' and not run.finished and not run.suspended and RogueTen
        and stage.current_stage.stage_name==RogueTen.modes.affixed.battle then
        RogueTen.suspend(stage.current_stage,save_rep);return
    end
    if GameNet and GameNet.host() then GameNet.finish(finish==1);save_rep=false end
    for _, v in pairs(EnumRes2('bgm')) do
        if GetMusicState(v) == "playing" then
            StopMusic(v)
        end
    end
    local title = stage.stages[stage.current_stage.group.title]
    title.finish = finish or 0
    if ext.replay.IsReplay() then
        title.save_replay = nil
    elseif not save_rep then
        title.save_replay = nil
        moveoverflag = true
    end
    stage.Set('none', stage.current_stage.group.title)
end






