-- 显式 math-stage：真实练习菜单、题材/批次连打、单卡重试及退出清场；隔离玩家数据。
local T={}
function T.install()
    local frame,render=FrameFunc,RenderFunc
    local model=dofile('mod/GAME/stagetest_patterns.lua')
    local total=#model.catalog
    local requested=os.getenv('BOSSRUSH_STAGE_BATCH')
    local batch=requested=='new' and 3 or tonumber(requested)
    assert(batch==nil or batch==2 or batch==3,'未知原创批次')
    local selected={}
    for i,card in ipairs(model.catalog) do
        if not batch or card.batch==batch then selected[#selected+1]=i end
    end
    local first,last=selected[1],selected[#selected]
    local caseCount=#selected
    local themeCount=0
    for _,card in ipairs(model.catalog) do
        if card.theme==model.catalog[first].theme then themeCount=themeCount+1 end
    end
    local title=model.TITLE
    local menuTitle=title..' · 选择关卡'
    local phase,age='boot',0
    local previous,pending,stageView,spellView
    local menus={}
    local new=New
    New=function(cls,...)
        local o=new(cls,...)
        if cls==main_menu then menus[o.title]=o
        elseif cls==stage_select then stageView=o
        elseif cls==sc_pr_menu then spellView=o end
        return o
    end
    local captures,results,second={},{},{}
    local shotAt={210,236,220,260,280,224,300,230,280,220,260,250,240,240,250,240,230,260,180,250,260,240}
    SaveSpellCardData=function()end
    ext.Debugging=function()end
    GetLastKey=function()return KEY.NULL end
    GetMouseState=function()return false end
    local function clean(ctx)
        assert(not ctx.active and next(ctx.live)==nil and #ctx.state.pending==0,'退出或重试未清场')
    end
    local function titleChoice(text)
        for i,label in ipairs(GameDebug.title.text) do
            assert(label~=title,'独立标题入口未移除')
            if label==text then GameDebug.title.func[i]();return end
        end
        error('标题缺少入口：'..text)
    end
    local function stageChoice()
        for pos,entry in ipairs(stageView.stage_selects) do if entry.id==100 then
            assert(stageView.stage_count==13,'关卡目录未保留十二作和实验场')
            stageView.pos=pos;stageView.choose_func(pos);return
        end end
        error('关卡练习缺少实验场')
    end
    local function finish()
        local f=assert(io.open('User/math-stage.json','wb'))
        f:write(Serialize({passed=true,cases=results,restart=true,single=true,cleanup=true,
            stage_menu=true,theme_menu=true,spell_menu=true,spell_restart=true,replay_header=true}));f:close()
        lstg.SystemLog('MATH_STAGE: 关卡/符卡练习、所选符卡、重试、录像标记与清场通过')
        return true
    end
    function FrameFunc()
        AndroidFocus=function()end
        for _=1,8 do
            age=age+1
            AndroidInput.keys={};AndroidInput.toggles={}
            if IsValid(player) then player.protect=600 end
            local quit=frame()
            local scene=stage.current_stage
            local atTitle=scene.stage_name=='menu' and scene.timer>90 and GameDebug.title and not GameDebug.title.locked
            if phase=='boot' and atTitle then
                if not GameDebug.enabled then GameDebug.enabled=true;GameDebug.title.on_debug_unlocked() end
                plus.CreateDirectory('snapshot')
                titleChoice('关卡练习');phase='stage-grid-theme'
            elseif phase=='stage-grid-theme' and stageView and not stageView.locked then
                stageChoice();phase='stage-theme'
            elseif phase=='stage-theme' and menus[menuTitle] and not menus[menuTitle].locked then
                local root=menus[menuTitle]
                assert(#root.text==#model.chapters()+1,'关卡练习目录不完整')
                pending='snapshot/math-stage-practice-menu.png'
                local themeName=model.themes[model.catalog[first].theme].name
                for i,text in ipairs(root.text) do if text==themeName then root.func[i]();phase='theme-player';break end end
                assert(phase=='theme-player','没有找到题材入口');break
            elseif phase=='theme-player' and menus['选择练习机体'] and not menus['选择练习机体'].locked then
                menus['选择练习机体'].func[1]();phase='theme-run'
            elseif phase=='theme-run' and scene.stage_name==StageTest.stageName and scene.math_context and scene.math_context.state.t>=60 then
                assert(scene.math_context.state.index==first and #lstg.var.math_stage_cards==themeCount,'题材选择未生效')
                assert(lstg.var.practice_player:match('^project:'),'没有使用项目机体')
                assert(lstg.var.power==400 and scene.math_boss.maxhp==500,'满火力或500HP未生效')
                previous=scene.math_context;stage.group.ReturnToTitle(false,0);phase='boot-all'
            elseif phase=='boot-all' and atTitle then
                clean(previous);previous=nil
                titleChoice('关卡练习');phase='stage-grid-all'
            elseif phase=='stage-grid-all' and stageView and not stageView.locked then
                stageChoice();phase='stage-all'
            elseif phase=='stage-all' and menus[menuTitle] and not menus[menuTitle].locked then
                local key=batch and 'math:batch:'..batch or 'math:all'
                for i,chapter in ipairs(model.chapters()) do if chapter.key==key then menus[menuTitle].func[i]();phase='all-player';break end end
                assert(phase=='all-player','未找到批次菜单')
            elseif phase=='all-player' and menus['选择练习机体'] and not menus['选择练习机体'].locked then
                menus['选择练习机体'].func[1]();phase='all'
            elseif phase=='all' and scene.stage_name==StageTest.stageName then
                assert(#lstg.var.math_stage_cards==caseCount,'全部连打选择未生效')
                local ctx=scene.math_context
                if ctx and ctx.active then
                    if ctx~=previous then if previous then clean(previous) end;previous=ctx end
                    local state=ctx.state;local index=state.index
                    if state.t>=shotAt[index] and not captures[index] then
                        assert(state.spawned>0,'未发弹：'..index)
                        local count=0
                        local styles,minDiameter,maxDiameter={},math.huge,0
                        for b in pairs(ctx.live) do
                            assert(IsValid(b) and b.class==StageTest.bullet and b.vx==0 and b.vy==0,'弹体重复积分或无效引用')
                            assert(b.group==GROUP.ENEMY_BULLET,'普通Bomb不能清除弹体')
                            count=count+1
                            if index>=19 then
                                local p=model.appearance(b.math_spec)
                                assert(math.abs(b.hscale-p.scale)<.00001 and math.abs(b.a-p.a)<.00001 and math.abs(b.b-p.b)<.00001,'显示与判定缩放不匹配')
                                assert(math.abs(b.layer-LAYER.ENEMY_BULLET-p.layer)<.0001,'尺寸图层未生效')
                                styles[b.math_spec.style]=(styles[b.math_spec.style] or 0)+1
                                minDiameter=math.min(minDiameter,p.diameter);maxDiameter=math.max(maxDiameter,p.diameter)
                            end
                        end
                        if index>=19 then
                            local n=0;for _ in pairs(styles) do n=n+1 end
                            assert(n>=3 and maxDiameter/minDiameter>2,'未显示混合弹型与尺寸层次')
                        end
                        assert(count>0,'屏内没有数学弹体：'..index)
                        captures[index]=true
                        results[#results+1]={index=index,frame=state.t,spawned=state.spawned,live=count,styles=styles,min_diameter=index>=19 and minDiameter or false,max_diameter=maxDiameter}
                        pending=('snapshot/math-stage-%02d.png'):format(index);break
                    end
                    if state.t>=520 and not second[index] then
                        second[index]=true
                        pending=('snapshot/math-stage-overlap-%02d.png'):format(index);break
                    end
                    if state.t>=900 then
                        if index==last then stage.Restart();phase='restart'
                        else scene.math_boss.hp=0 end
                    end
                end
            elseif phase=='restart' and scene.stage_name==StageTest.stageName then
                local ctx=scene.math_context
                if ctx and ctx~=previous and ctx.state.t>=30 then
                    assert(ctx.state.index==first and lstg.var.math_stage_cards[caseCount]==last,'连打重试没有保留选择')
                    clean(previous);previous=ctx
                    stage.group.ReturnToTitle(false,0);phase='boot-spell'
                end
            elseif phase=='boot-spell' and atTitle then
                clean(previous);titleChoice('符卡练习');phase='spell-bank'
            elseif phase=='spell-bank' and spellView and not spellView.locked then
                local tab
                for i,title in ipairs(spellView.difficulty) do if title==model.TITLE then tab=i;break end end
                assert(tab and #spellView.spells[tab]==total,'符卡练习目录不完整')
                spellView:adddiffpos(tab-spellView.diffpos,1)
                spellView.pos=last
                pending='snapshot/math-spell-practice-menu.png'
                phase='spell-choose';break
            elseif phase=='spell-choose' then
                spellView:yes();phase='spell-player'
            elseif phase=='spell-player' and menus['选择练习机体'] and not menus['选择练习机体'].locked then
                menus['选择练习机体'].func[1]();phase='spell-run'
            elseif phase=='spell-run' and scene.stage_name=='Spell Practice@Spell Practice' and scene.math_context and scene.math_context.state.t>=100 then
                local ctx=scene.math_context
                assert(scene.level==100 and ctx.state.index==last and #lstg.var.math_stage_cards==1,'单卡练习选卡不匹配')
                assert(lstg.var.math_stage_cards[1]==last and lstg.var.cheat and lstg.var.power==400,'单卡状态未准备')
                assert(IsValid(scene.math_background),'单卡背景未准备')
                assert(GameContent.supportsRecord({stageName=scene.stage_name,stageExtendInfo=Serialize(lstg.var)}),'单卡录像标记不支持')
                previous=ctx;stage.Restart();phase='spell-restart'
            elseif phase=='spell-restart' and scene.stage_name=='Spell Practice@Spell Practice' then
                local ctx=scene.math_context
                if ctx and ctx~=previous and ctx.state.t>=80 then
                    clean(previous);assert(ctx.state.index==last,'单卡重试丢失选择')
                    previous=ctx;scene.math_boss.hp=0;phase='spell-clear'
                end
            elseif phase=='spell-clear' and lstg.tmpvar.pause_menu_text and lstg.tmpvar.pause_menu_text[1]=='重新开始'
                and not ext.pause_menu:IsKilled() and not ext.pause_menu.lock and ext.pause_menu.t<1 then
                clean(previous)
                ext.PushPauseMenuOrder('返回标题菜单');ext.pause_menu:FlyOut();phase='finish'
            elseif phase=='finish' and atTitle then
                clean(previous);assert(#results==caseCount,'没有覆盖所选批次')
                return finish()
            end
            assert(age<34000,'数学试验关超时：'..phase)
            if quit then return true end
        end
    end
    function RenderFunc()
        render()
        if pending then Snapshot(pending);pending=nil end
    end
end
return T
