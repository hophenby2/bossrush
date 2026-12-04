-- 固定跨作实战路线采样绘制相邻关系；相同种子用于合图前后对照。
local T={}
function T.install()
    ext.Debugging=function()end
    GetInput=function()LoadSaveInputState({})end
    local time=os.time;os.time=function(v)return v and time(v)or 27319 end
    PlaySound=function()end;lstg.PlaySound=PlaySound
    local frame,render=FrameFunc,RenderFunc
    local started,previous,age=false,nil,0
    local report={cases={},seed=27319,atlas=next(AndroidPlatform.atlases or {})~=nil}
    local plan={}
    local function save()
        if AtlasUsageTrace then AtlasUsageTrace.scenes=report.cases;AtlasUsageTrace.save('User/atlas-usage-trace.json')end
        local f=assert(io.open('User/atlas-usage-run.json','wb'));f:write(Serialize(report));f:close()
    end
    local function start()
        local filters=RogueTen.defaultFilters();filters.rules.enhanced=false
        local pool=RogueTen.buildPool(filters)
        local ids={}
        for _,bucket in ipairs(pool)do
            for _,stageNumber in ipairs({1,4,6})do
                local chosen
                for _,e in ipairs(bucket.cards)do if e.kind=='boss'and e.spell and not e.survival and e.stage==stageNumber then chosen=e;break end end
                if chosen and not ids[chosen.cardId]then plan[#plan+1]=chosen;ids[chosen.cardId]=true end
            end
            if bucket.code=='TH42'then
                for _,e in ipairs(bucket.cards)do if e.spell and not e.survival then plan[#plan+1]=e;break end end
            end
        end
        assert(#plan>=28,'跨作采样不足')
        RogueTen.draw=function()return plan end
        lstg.var.player_name,lstg.var.rep_player='reimu_player','Reimu'
        assert(RogueTen.start('single',filters))
        plus.CreateDirectory('snapshot')
    end
    local function step()
        AndroidFocus=function()end
        AndroidInput.keys[setting.keys.shoot]=started
        if IsValid(player)then player.protect=60000 end
        local result=frame()
        if not started and GameDebug.title and not GameDebug.title.locked and stage.current_stage.timer>90 then started=true;start()end
        local run=lstg.var.rogue_run;local e=run and run.encounter
        if e and not run.preparing then
            if previous~=e then
                if previous then save()end
                previous,age=e,0
                report.cases[#report.cases+1]={key=e.key,id=e.cardId,draws={},logic={},render={}}
            end
            age=age+1
            if age>=600 then
                if run.current==#plan then report.passed=true;save();return true end
                for _,b in ipairs(boss_group)do if IsValid(b)then b.hp=0 end end
                local work=GameContent.ports[e.level]
                if e.level==39 and work then for _,b in ipairs(work.source.boss.GetBossTable())do if IsValid(b)then b.hp=0 end end end
                if e.level==40 and work then local root=work.source.runtime and work.source.runtime.boss;if root then root.countdown=0 end end
            end
            assert(age<5000,'卡片退出超时：'..e.key)
        end
        return result
    end
    function FrameFunc()
        for _=1,4 do
            local t=lstg.AndroidClock();local done=step();local elapsed=(lstg.AndroidClock()-t)*1000
            if previous and age>=300 and age<=580 then
                local c=report.cases[#report.cases];c.logic[#c.logic+1]=elapsed
            end
            if done then return true end
        end
    end
    function RenderFunc()
        local t=lstg.AndroidClock();render();local elapsed=(lstg.AndroidClock()-t)*1000
        if previous and age>=300 and age<=580 then
            local c=report.cases[#report.cases];c.render[#c.render+1]=elapsed
            local draws=lstg.AndroidDrawCounts();c.draws[#c.draws+1]=draws
            if not c.snapshot then Snapshot('snapshot/atlas-scene-'..previous.source..'-'..previous.cardId..'.png');c.snapshot=true end
        end
    end
end
return T
