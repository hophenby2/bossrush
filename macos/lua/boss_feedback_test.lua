-- 战记真实入场：雪莲华双Boss报幕/死亡圈与三原色原生伤害参数。
local T={}
function T.install()
    ext.Debugging=function()end
    GetInput=function()LoadSaveInputState({})end
    local frame,render=FrameFunc,RenderFunc
    local Titles=dofile('mod/rogue_titles.lua')
    local started,stageIndex,age=false,nil,0
    local report={names={},rings=0,sounds={}}
    local sound=PlaySound
    PlaySound=function(name,...)
        report.sounds[name]=(report.sounds[name] or 0)+1
        return sound(name,...)
    end
    local function orient(value)
        local settings=New(game_setting,function()end);settings.hide=true
        local orientation
        for _,m in ipairs(settings.menus)do for _,v in ipairs(m.setting_item)do
            if v.name=='desktopPortrait'then orientation=v end
        end end
        assert(orientation);cur_setting.desktopPortrait=value;orientation.otherfunction();object.RawDel(settings)
    end
    local killed=false
    function FrameFunc()
        AndroidFocus=function()end
        if IsValid(player)then player.protect=60000 end
        local result=frame()
        if not started and GameDebug.title and not GameDebug.title.locked and stage.current_stage.timer>90 then
            local filters=RogueTen.defaultFilters('affixed')
            filters.stages={TH38=true,TH40=true}
            local pool=RogueTen.buildPool(filters)
            local plan={}
            for _,bucket in ipairs(pool)do for _,e in ipairs(bucket.cards)do
                if e.cardId==38030 then plan[1]=e elseif e.cardId==68032 then plan[2]=e end
            end end
            assert(plan[1]and plan[2],'缺少专项卡池')
            RogueTen.drawStages=function()return plan end
            RogueAffixes.draw=function()return {'black_bullets','bomb_seal','player_fast','hp_less'}end
            plus.CreateDirectory('snapshot')
            assert(RogueTen.start('affixed',filters));started=true
        end
        local run=lstg.var.rogue_run;local s=run and run.affixes
        if s and run.encounter then
            if stageIndex~=run.current then stageIndex,age,killed=run.current,0,false end
            if s.active then age=age+1 end
            if s.active and age==150 then
                if run.current==1 then
                    assert(#RogueBossHUD.names()==2,'双Boss姓名不完整')
                    for _,b in ipairs(boss_group)do if IsValid(b)and b.is_combat then b.hp=0 end end
                    killed=true
                else
                    local meta=_editor_class.TH40.byId[68032]
                    assert(_editor_class.TH40.native.damageFactor(meta)==.6,'三原色仍是95%减伤')
                    report.armor=.4
                end
            end
            if run.current==2 and age>=180 then
                assert(report.landscape and report.portrait and report.death,'未覆盖报幕与副身体死亡血圈')
                assert(report.sounds.player_feedback_bomb_seal==2,'封印提示音没有每卡只播放一次')
                report.passed=true
                local f=assert(io.open('User/boss-feedback.json','wb'));f:write(Serialize(report));f:close()
                return true
            end
        end
        return result
    end
    function RenderFunc()
        render()
        local run=lstg.var.rogue_run;local s=run and run.affixes
        if not s or not run.card_title then return end
        if run.current==1 and not s.active then
            if s.age>=150 and not report.landscape then
                local rows=Titles.bossLayout(run)
                assert(rows and #rows==2 and rows[1].y==rows[2].y,'预告缺少双Boss横排')
                report.names={rows[1].text,rows[2].text}
                Snapshot('snapshot/boss-names-landscape.png');report.landscape=true
                orient(true)
            elseif s.age>=210 and not report.portrait then
                assert(AndroidPortrait.enabled(),'实际竖屏没有启用')
                Snapshot('snapshot/boss-names-portrait.png');report.portrait=true
            end
        elseif run.current==1 and killed and age>=151 and not report.death then
            for _,row in ipairs(RogueBossHUD.current)do
                local b=row.boss
                if b.is_exploding and b.__death_origins then
                    local hp=RogueBossHUD.rings[b]
                    local count=0;for _ in pairs(hp.sharedHPRings or {})do count=count+1 end
                    assert(count==#b.__death_origins and count==2,'副Boss死亡圈不完整')
                    report.rings=count
                    Snapshot('snapshot/boss-death-rings.png');report.death=true
                end
            end
        end
    end
end
return T
