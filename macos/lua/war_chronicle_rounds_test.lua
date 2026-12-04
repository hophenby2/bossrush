-- 隔离用户目录，检查真实菜单、里周目黑屏、录像保存界面及跨进程一次性续玩。
local T={}
function T.install()
    local frame,render,create=FrameFunc,RenderFunc,New
    local restart=os.getenv('BOSSRUSH_MAC_TEST_CASE')=='restart'
    local missed=os.getenv('BOSSRUSH_MAC_TEST_CASE')=='miss-resume'
    local phase,age=0,0
    local saver
    local report={restart=restart,intro_frames=0,savers=0}
    local point
    function New(cls,...)
        local o=create(cls,...)
        if cls==replay_saver then saver=o;report.savers=report.savers+1 end
        return o
    end
    ext.Debugging=function()end;AndroidFocus=function()end
    local function nextPhase(n)phase=n;age=0 end
    local function title()
        local o=GameDebug.title
        return stage.current_stage and stage.current_stage.stage_name=='menu' and IsValid(o) and not o.locked and o.alpha>=.99 and o
    end
    local function has(o,text)
        for _,label in ipairs(o.text)do if label==text then return true end end
        return false
    end
    local function orient(value)
        local o=New(game_setting,function()end);o.hide=true
        for _,m in ipairs(o.menus)do for _,v in ipairs(m.setting_item)do
            if v.name=='desktopPortrait'then cur_setting.desktopPortrait=value;v.otherfunction()end
        end end
        object.RawDel(o)
    end
    function FrameFunc()
        if IsValid(player)then player.protect=60000 end
        local done=frame();age=age+1
        local scene,run=stage.current_stage,lstg.var.rogue_run
        local atTitle=title()
        if restart then
            if phase==0 and RogueTen and scene.stage_name==RogueTen.modes.affixed.result and scene.timer>60 then
                assert(run.interrupted and run.no_replay and not WarChronicleSave.available(),'重启后没有结算已消费的续玩点')
                assert(not WarChronicleSave.interrupted(),'异常结算标记没有一次性清除')
                Snapshot('snapshot/war-interrupted-result.png')
                RogueTen.confirmResult(scene);nextPhase(1)
            elseif phase==1 and atTitle then
                assert(has(atTitle,'开启新游戏')and not has(atTitle,'继续游戏'),'消费点闪退后仍提供继续')
                assert(report.savers==0,'异常退出误弹录像保存')
                report.passed=true
                local f=assert(io.open('User/war-rounds-restart.json','wb'));f:write(Serialize(report));f:close()
                return true
            end
        elseif phase==0 and atTitle then
            assert(has(atTitle,'开启新游戏')and not has(atTitle,'继续游戏'),'新档菜单入口错误')
            plus.CreateDirectory('snapshot')
            local filters=RogueTen.defaultFilters('affixed');filters.stages={TH31=true}
            scoredata.rogue_affixed_filters=filters;scoredata.rogue_affixed_survival_configured=true
            local entry=RogueTen.drawStages(12345,filters)[missed and 2 or 38]
            scoredata.war_chronicle_checkpoint={version=1,state='ready',pending=false,position=missed and '1:R:2' or '1:R:38',
                card={key=entry.key,name=entry.title},tags={'hp_more'},life=missed and 4 or 9,bombs=8,
                gauge=GameDrops.BOMB_FRAMES*5000,misses=missed and 2 or 0,bombUses=missed and 3 or 0}
            SaveScoreData();assert(RogueTen.continueGame());nextPhase(1)
        elseif phase==1 and scene.stage_name==RogueTen.modes.affixed.battle and run.affixes and run.affixes.active then
            assert(run.current==(missed and 2 or 38) and not WarChronicleSave.available(),'真实读档没有消费正确位置')
            assert(lstg.var.dead==(missed and 2 or 0) and GameDrops.bombState(1)>=8,'框架初始化覆盖了读档残雷')
            if missed then
                assert(run.affix_bombs==3 and ui.RunHUD.spareLives()==4,'实际引擎没有恢复累计Bomb或真实残机')
                report.passed=true;report.misses=lstg.var.dead;report.bombs_used=run.affix_bombs
                local f=assert(io.open('User/war-rounds-miss.json','wb'));f:write(Serialize(report));f:close()
                return true
            end
            for _,b in ipairs(boss_group)do if IsValid(b)then object.RawDel(b)end end
            nextPhase(2)
        elseif phase==2 and run.endless_choice then
            local q=run.endless_choice
            assert(#q.choices==3 and q.choices[3][1].text=='round2','通关选择肢未更新')
            q.answer=3;nextPhase(3)
        elseif phase==3 then
            if run.special_intro then
                report.intro_frames=report.intro_frames+1
                if run.special_intro.age>=100 and not report.landscape then
                    Snapshot('snapshot/war-special-landscape.png');report.landscape=true
                end
                if run.special_intro.age>=112 and not report.oriented then orient(true);report.oriented=true end
                if run.special_intro.age>=136 and not report.portrait then
                    Snapshot('snapshot/war-special-portrait.png');report.portrait=true
                end
            elseif run.round==2 and run.current==39 and run.affixes and run.affixes.active then
                assert(run.special_round and report.intro_frames>=136,'NMNB里周目未完整播放逐字与闪烁')
                local bad,calamity=0,0
                for _,id in ipairs(run.affixes.rows)do
                    if RogueAffixes.terms[id].kind=='negative'then bad=bad+1 else calamity=calamity+1 end
                end
                assert(bad==3 and calamity==1,'里周目词条分布错误')
                stage.group.ReturnToTitle(false,0);nextPhase(4)
            end
        elseif phase==4 and scene.stage_name==RogueTen.modes.affixed.result and scene.timer>60 then
            assert(run.exit_reason=='quit' and WarChronicleSave.available(),'主动退出没有先结算并保留新点')
            RogueTen.confirmResult(scene);nextPhase(5)
        elseif phase==5 and saver and IsValid(saver) and not saver.locked and saver.alpha>=.99 then
            Snapshot('snapshot/war-replay-save.png');nextPhase(6)
        elseif phase==6 and age>15 then
            saver.exitCallback();nextPhase(7)
        elseif phase==7 and atTitle then
            assert(has(atTitle,'继续游戏')and has(atTitle,'开启新游戏'),'未读续玩点没有出现在最上方菜单')
            assert(atTitle.text[1]=='继续游戏','继续游戏不是第一项')
            point=WarChronicleSave.copy(WarChronicleSave.peek())
            assert(point.position=='S2:R:1','里周目位置未保存')
            atTitle.func[1]();nextPhase(8)
        elseif phase==8 and scene.stage_name==RogueTen.modes.affixed.battle and run.affixes and run.affixes.active then
            assert(run.current==39 and run.special_round and not WarChronicleSave.available(),'里周目读档或消费失败')
            assert(run.encounter.key==point.card.key and table.concat(run.affixes.rows,',')==table.concat(point.tags,','),'里周目卡名/词条不一致')
            report.passed=true;report.position=point.position
            local f=assert(io.open('User/war-rounds.json','wb'));f:write(Serialize(report));f:close()
            -- 直接停止程序，不经过战斗退出/结算，第二个进程验证异常退出的状态。
            return true
        end
        assert(age<12000,'战记原生流程超时，阶段 '..phase)
        return done
    end
end
return T
