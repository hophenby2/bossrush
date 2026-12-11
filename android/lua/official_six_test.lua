-- 由tools/official-six/export_android_diagnostics.py生成，来源macos/lua/official_six_test.lua；实际安卓运行，不伪造Mac窗口状态。
-- 实际练习入口的无头验收。列表、初始化、绘制、结束和跨关清场均从真实运行时观测。
local T={}
function T.install()
    local input=assert(io.open('User/official-six-request.json','rb'))
    local request=DeSerialize(input:read('*a'));input:close()
    assert(type(request.run_id)=='string' and request.run_id~='','缺少本次运行编号')
    local report={schema=1,run_id=request.run_id,source_fingerprint=request.source_fingerprint,
        diagnostic=request.diagnostic==true,expected={},records={},errors={},missing={},inventory={}}
    local complete=false
    GetLastKey=function() return KEY.NULL end
    GetMouseState=function() return false end
    ext.Debugging=function() end
    AndroidFocus=function() end
    -- 每帧仍走正常更新和绘制，只取消显示器刷新率对无头批次的限速。
    if request.fast then cc.Director:getInstance():setAnimationInterval(1/1000) end
    local current,queue,cursor=nil,{},0
    local enemy16
    local function save()
        local f=assert(io.open('User/official-six-result.json','wb'))
        f:write(Serialize(report));f:close()
    end
    local function fail(err)
        report.errors[#report.errors+1]={case=current and current.key,error=tostring(err)}
        report.passed=false;report.finished=true;complete=true;save()
    end
    local function window()return AndroidSixValidation.state()end
    local function kind(card,row)
        if card.phase_kind=='road' or row.role=='road' then return 'road' end
        return card.is_sc and 'spell' or 'nonspell'
    end
    local function collect()
        report.window=window()
        for _,work in ipairs(request.works) do
            local actual=GameContent.ports[work.level]
            local enabled=GameContent.levels[work.level] and _editor_class[work.code]~=nil
            if not enabled then
                report.missing[#report.missing+1]={game=work.game,error='作品尚未登记到实际内容入口'}
            else
                local ok,rows=pcall(OriginalStageFlow.units,work.level)
                if not ok then error(rows) end
                assert(#rows>0,'作品没有可运行条目：'..work.game)
                local expected,seen={},{}
                if not report.diagnostic or request.strict_manifest then
                    local manifest=actual and actual.validation_manifest
                    assert(manifest and manifest.game==work.game and manifest.complete==true,
                        '缺少从原作整理的完整阶段清单：'..work.game)
                    for _,phase in ipairs(manifest.cases) do
                        assert(not expected[phase.id],'来源清单重复条目：'..phase.id)
                        assert(phase.source and phase.kind,'来源条目缺少出处或类型')
                        expected[phase.id]=phase
                    end
                end
                local count={game=work.game,road=0,spell=0,nonspell=0,total=0}
                for _,row in ipairs(rows) do
                    local unit=row.unit
                    local card=unit.sc_group[1].card
                    local id=assert(card.card_id,'练习条目缺少稳定ID')
                    assert(not seen[id],'运行时重复条目：'..id);seen[id]=true
                    local role=kind(card,row)
                    count[role]=count[role]+1;count.total=count.total+1
                    if not report.diagnostic or request.strict_manifest then
                        assert(expected[id] and expected[id].kind==role,'来源与运行时条目不一致：'..id)
                    end
                    if not request.case_id or request.case_id==id then
                        local source_case=card.original11_case or card.original12_case or card.original16_case or card.original02_case or card.original04_case or card.original05_case
                        for _,mode in ipairs(request.modes) do
                            local key=work.game..'/'..id..'/'..mode
                            local entry={key=key,game=work.game,level=work.level,index=row.index,id=id,
                                kind=role,title=unit.CardName,mode=mode,unit=unit,frames=0,renders=0,
                                survival=source_case and(source_case.survival or source_case.script_phase)or not source_case and report.diagnostic and card.t1==card.t3 or expected[id] and expected[id].survival,
                                no_timeout=source_case and source_case.no_timeout,
                                components={},objects=setmetatable({},{__mode='k'})}
                            queue[#queue+1]=entry
                            report.expected[#report.expected+1]={key=key,game=work.game,id=id,kind=role,mode=mode}
                        end
                    end
                end
                for id in pairs(expected) do assert(seen[id],'原作阶段未接入练习：'..id) end
                assert(count.road>0 and count.nonspell>0,'缺少道中或非符：'..work.game)
                if work.game>=6 then assert(count.spell>0,'缺少符卡：'..work.game) end
                report.inventory[#report.inventory+1]=count
            end
        end
        report.planned=#queue
        save()
        if #report.missing>0 then fail('移植未完成，不能开始全量验收');return end
        assert(#queue>0,'没有匹配的测试条目')
    end
    local hostHUD=ui.RunHUD.draw
    ui.RunHUD.draw=function(...)
        assert(not(TH49 and TH49.hud.active()),'怪绮谈原生HUD上重复绘制项目默认HUD')
        return hostHUD(...)
    end
    local wrapped=setmetatable({},{__mode='k'})
    local function installCard(card)
        if wrapped[card] then return end
        wrapped[card]=true
        local init,del=card.init,card.del
        card.init=function(o)
            if current then
                current.objects[o]=true
                current.components[#current.components+1]={object=o,initialized=true,ended=false}
            end
            local result=init and init(o)
            if current and(current.game==4 or current.game==2 or current.game==5)then
                local root=assert(current.game==2 and o.original02_root or current.game==5 and o.original05_root or o.original04_root);root.options.manual=true
                current.first_render_root=root
            end
            return result
        end
        card.del=function(o)
            local source_reason
            if current and current.game==11 then
                local root=assert(o.original11_root,'地灵殿阶段未建立原始执行体')
                local ended,reason=TH44.session.finished(root)
                assert(ended,'宿主在原始攻击结束前完成：'..current.key)
                source_reason=reason
            elseif current and current.game==12 and not(current.hit and current.hit.practice_failed)then
                local root=assert(o.original12_root,'星莲船阶段未建立原始执行体')
                local ended,reason=TH45.session.finished(root)
                assert(ended,'宿主在原始攻击结束前完成：'..current.key)
                source_reason=reason
            elseif current and current.game==16 then
                local root=assert(o.original16_root,'天空璋阶段未建立原始执行体')
                local ended,reason=TH46.session.finished(root)
                assert(ended,'宿主在原始攻击结束前完成：'..current.key)
                source_reason=reason
            elseif current and current.game==2 then
                local root=assert(o.original02_root,'封魔录阶段未建立原始执行体')
                local ended,reason=TH47.session.finished(root);assert(ended,'宿主在原始攻击结束前完成：'..current.key);source_reason=reason
                assert(root.renders>0,'封魔录原作执行体未实际绘制：'..current.key);current.source_draws=(current.source_draws or 0)+root.renders
            elseif current and current.game==4 then
                local root=assert(o.original04_root,'幻想乡阶段未建立原始执行体')
                local ended,reason=TH48.session.finished(root)
                assert(ended,'宿主在原始攻击结束前完成：'..current.key);source_reason=reason
                assert(root.renders>0,'幻想乡原作执行体未实际绘制：'..current.key)
                current.source_draws=(current.source_draws or 0)+root.renders
            elseif current and current.game==5 then
                local root=assert(o.original05_root,'怪绮谈阶段未建立原始执行体')
                local ended,reason=TH49.session.finished(root);assert(ended,'宿主在原始攻击结束前完成：'..current.key);source_reason=reason
                assert(root.renders>0,'怪绮谈原作执行体未实际绘制：'..current.key);current.source_draws=(current.source_draws or 0)+root.renders
            elseif current and current.hit and current.hit.practice_failed then
                source_reason='hit'
            end
            local result=del and del(o)
            if current and current.objects[o] then
                for _,c in ipairs(current.components) do if c.object==o then
                    assert(not c.ended,'同一阶段重复执行结束回调：'..current.key)
                    c.ended=true;c.reason=source_reason=='hit'and'hit'or o.timeout and 'timeout' or 'defeat';c.source_reason=source_reason
                end end
            end
            return result
        end
    end
    local function allEnded()
        if not current or #current.components~=#current.unit.sc_group then return false end
        for _,c in ipairs(current.components) do if not c.ended then return false end end
        return true
    end
    local function hazards()
        local n,seen=0,{}
        for _,group in pairs({GROUP.ENEMY,GROUP.ENEMY_BULLET,GROUP.ENEMY_BULLET2,GROUP.INDES,GROUP.LASER}) do
            if not seen[group] then
                seen[group]=true
                for _ in ObjList(group) do n=n+1 end
            end
        end
        return n
    end
    local function nextCase()
        cursor=cursor+1;current=queue[cursor]
        if not current then
            assert(#report.records==#report.expected,'完成条目数与预期不同')
            report.window=window();report.passed=true;report.finished=true;complete=true;save();return
        end
        for _,part in ipairs(current.unit.sc_group) do installCard(part.card) end
        local choices=dofile('mod/practice_players.lua')
        local machine=request.machine and choices.resolve(current.level,request.machine).key or choices.default(current.level)
        report.current={key=current.key,id=current.id,game=current.game,mode=current.mode,frames=0,machine=machine}
        save()
        math.randomseed(request.seed);ran:Seed(request.seed)
        lstg.var.sc_index,lstg.var.sc_group=current.index,{current.level,current.index}
        stage.group.PracticeStart('Spell Practice@Spell Practice',true,machine)
    end
    local getInput=GetInput
    function GetInput()
        getInput()
        if current then
            KeyState.shoot=current.mode=='defeat';KeyState.spell=false
            KeyState.slow=math.floor(current.frames/240)%2==1
            KeyState.left=false;KeyState.right=false;KeyState.up=false;KeyState.down=false
            if current.no_timeout and current.mode=='timeout'then
                local m=TH47.session.active;local root=m and m.root
                if root and IsValid(root)and not root.stopped then
                    local s=root.session;current.no_timeout_window=s.world.completed_frames-s.practice_start_frame
                    -- 原Rika没有计时出口：观察6000原帧后用真实自机击破，明确记录为无超时分支。
                    KeyState.shoot=current.no_timeout_window>=6000
                end
            end
            if(current.game==11 or current.game==12)and current.mode=='defeat'then
                local work=current.game==11 and TH44 or TH45
                local session=work and work.session.active
                local root=session and session.root
                local control=session and session.controller
                if root and IsValid(root)then
                    local target=root.scene.boss_slots[0]
                    if target and not target.done then
                        local px=control and control.player.x or player and player.x
                        local py=control and control.player.y or player and 224-player.y
                        local dx=target.world.position[1]-assert(px)
                        KeyState.left=dx< -1;KeyState.right=dx>1;KeyState.slow=math.abs(dx)<8
                        -- 保持在敌机下方；人工太阳的原始吸引会把静止自机拉过Boss。
                        local dy=400-assert(py)
                        KeyState.up=dy< -2;KeyState.down=dy>2
                    end
                end
            end
            if current.game==16 and current.mode=='defeat'then
                local session=TH46.session.active;local root=session and session.root
                if root and IsValid(root)then
                    local runtime=root.runtime
                    enemy16=enemy16 or dofile('mod/GAME/original/16/enemy_manager.lua')
                    local target
                    -- 五面副Boss符卡的主槽仍存在于另一侧，但不承担所选攻击。
                    -- 依据正式入口记录的活动阶段瞄准，避免把检查器的脱靶误报成移植失败。
                    for _,phase in ipairs(runtime.selected_phases or runtime.phase_history)do
                        if not phase.finished then
                            local candidate=enemy16.find(runtime.manager,phase.enemy)
                            if candidate and candidate.id==phase.enemy then
                                if not target or candidate.own_boss_id==0 then target=candidate end
                            end
                        end
                    end
                    if target then
                        local dx=target.final_pos.pos.x-runtime.player.pos.x
                        KeyState.left=dx< -1;KeyState.right=dx>1;KeyState.slow=math.abs(dx)<8
                        local dy=400-runtime.player.pos.y;KeyState.up=dy< -2;KeyState.down=dy>2
                    end
                end
            end
            if current.game==4 and current.mode=='defeat'then
                local m=TH48.session.active;local root=m and m.root
                if root and IsValid(root)then
                    local w=root.session.world;local b=w.midboss.actor.active and w.midboss.actor or(w.boss_name=='orange'and w.actor or w.actor.boss)
                    local dx=b.x-w.movement.x;KeyState.left=dx< -16;KeyState.right=dx>16;KeyState.slow=math.abs(dx)<128
                    local dy=math.min(5632,b.y+1536)-w.movement.y;KeyState.up=dy< -32;KeyState.down=dy>32
                end
            end
            if current.game==5 and current.mode=='defeat'then
                local m=TH49.session.active;local root=m and m.root
                if root and IsValid(root)then
                    local s,w=root.session,root.session.world
                    if w.pending then KeyState.shoot=s.dialog.wait and s.dialog.wait.kind=='press'
                    else
                        local b=w.c.midboss_active~=0 and w.midboss or w.boss
                        local dx=b.x-w.player.x;KeyState.left=dx< -16;KeyState.right=dx>16;KeyState.slow=math.abs(dx)<128
                        local dy=math.min(5632,b.y+1536)-w.player.y;KeyState.up=dy< -32;KeyState.down=dy>32
                    end
                end
            end
            if current.game==2 and KeyState.shoot then
                local m=TH47.session.active;local root=m and m.root
                if root and IsValid(root)and root.session.world.initialized then
                    local w=root.session.world;local x=w.common.shot_target_left
                    if x and x>=32 and x<416 then
                        local px=m.project and player.x+224 or w.player.x+16;local dx=x-px
                        KeyState.left=dx< -2;KeyState.right=dx>2;KeyState.slow=math.abs(dx)<8
                    end
                end
            end
            if request.exercise_bomb and not current.bomb then
                local session=TH45 and TH45.session.active
                local root=session and session.root
                if root and IsValid(root)and not root.stopped and root.ticks>=180 and root.runtime.scene.bullets.count>=30 then
                    local stock=lstg.var.upgrades.players[GameDrops.slot(player)]
                    current.bomb={key_frame=current.frames,stock_before=stock.bombs,tracked={},cleared=0}
                    for _,b in pairs(root.runtime.scene.bullets.slots)do
                        if b.state==1 or b.state==2 then current.bomb.tracked[b]=true end
                    end
                    KeyState.spell=true
                end
            end
            if request.exercise_hit and(not current.hit or not current.hit.contacted)then
                local session=TH45 and TH45.session.active;local root=session and session.root
                if root and IsValid(root)and not root.stopped and root.ticks>=180 then
                    local check=current.hit
                    if not check then
                        for _,b in pairs(root.scene.bullets.slots)do
                            if b.state==1 and b.age>=8 and math.abs(b.x)<170 and b.y>30 and b.y<400 then
                                check={key_frame=current.frames,bullet=b,misses_before=lstg.var.dead or 0,
                                    lives_before=ui.RunHUD.lives()};current.hit=check;break
                            end
                        end
                    end
                    if check then
                        assert(current.frames-check.key_frame<30,'未从实际原作子弹收到受击')
                        local b=check.bullet;local scale=root.scene.scale
                        player.x,player.y=b.x+b.vx*scale,224-b.y-b.vy*scale
                        player.protect=0;lstg.var.cheat=false;cheat=false
                        KeyState.left,KeyState.right,KeyState.up,KeyState.down=false,false,false,false
                    end
                end
            end
        end
    end
    if SaveResume then SaveResume.INTERVAL=math.huge end
    local frame,render=FrameFunc,RenderFunc
    local ready=false
    local function oneFrame()
        if complete then return true end
        local ok,err=xpcall(function()
            if player and IsValid(player) then
                local native=current and(current.game==11 or current.game==12 or current.game==16)
                -- TH11太阳与TH12部分符卡把保护计入减伤；练习作弊已经独立生效，不能额外续保护。
                if not native then player.protect=600 end
            end
            if frame() then error('游戏在验收完成前请求退出') end
            local scene=stage.current_stage
            if current and current.bomb then
                local check=current.bomb
                local session=TH45.session.active;local root=session and session.root
                local bomb=player and IsValid(player)and player._original_bomb
                if root and IsValid(root)and not root.stopped and bomb and IsValid(bomb)and bomb.colli then
                    local runtime=root.runtime
                    check.seen=true;check.source_active=check.source_active or runtime.controller.special_active
                    check.stock_after=lstg.var.upgrades.players[GameDrops.slot(player)].bombs
                    check.invalidated=require('bit').band(runtime.spell.flags,2)==0
                    for b in pairs(check.tracked)do
                        if b.state==3 then check.cleared=check.cleared+1;check.tracked[b]=nil end
                    end
                end
            end
            if current and current.hit then
                local check=current.hit
                if not check.contacted and player and IsValid(player)and player.death>90 then
                    check.contacted=true;check.death_frame=current.frames
                    local session=TH45.session.active
                    check.invalidated=require('bit').band(session.root.runtime.spell.flags,2)==0
                    current.hit_root=session.root
                    lstg.var.cheat=true;cheat=true
                end
                if check.contacted and not check.committed and(lstg.var.dead or 0)>check.misses_before then
                    check.misses_after=lstg.var.dead;check.lives_after=ui.RunHUD.lives()
                    assert(check.misses_after==check.misses_before+1,'原作子弹使项目Miss重复或漏计')
                    assert(check.lives_after==check.lives_before-1,'原作子弹受击没有扣除一次项目残机')
                    assert(check.invalidated,'原作子弹受击未使符卡取得失效')
                    check.committed=true;check.bullet=nil
                end
            end
            -- 加载队列在前几帧才执行作品脚本；到标题就绪后读取实际注册表。
            if not ready then
                if not scene or scene.stage_name~='menu' or scene.timer<90 then return end
                collect();ready=true;if complete then return end
            end
            if current then
                current.frames=current.frames+1
                assert(current.frames<=request.max_case_frames,'条目超过运行上限：'..current.key)
                if scene and scene.stage_name=='Spell Practice@Spell Practice' then current.entered=true end
                if current.frames%120==0 then
                    report.current.frames=current.frames
                    report.current.stage=scene and scene.stage_name
                    report.current.components={}
                    for _,component in ipairs(current.components)do
                        report.current.components[#report.current.components+1]={initialized=component.initialized,ended=component.ended,reason=component.reason,valid=IsValid(component.object)}
                    end
                    report.current.loading=ui.ResourceLoading and ui.ResourceLoading.state and {done=ui.ResourceLoading.state.done,presented=ui.ResourceLoading.state.presented,initialized=ui.ResourceLoading.state.initialized,prepared=ui.ResourceLoading.state.prepared}or false
                    report.current.timeslow=lstg.var.timeslow
                    if current.game==11 and TH44.session.active then
                        local session=TH44.session.active;local root=session.root
                        local control=session.controller
                        report.current.root_present=root~=nil
                        if root then
                            report.current.original={ticks=root.ticks,draws=root.draws,selected=root.selected_phase and root.selected_phase.program,
                                phase_ended=root.selected_phase and root.selected_phase.finished,phase_reason=root.selected_phase and root.selected_phase.reason,
                                lives=control and control.lives,mode=control and control.mode,protection=control and control.status.current,
                                same_player=control and player==control.carrier,player_valid=control and IsValid(control.carrier),
                                pause_text=lstg.tmpvar.pause_menu_text,failed=lstg.tmpvar.stage_failure_started}
                        end
                    end
                    save()
                end
                if current.entered and not allEnded()and not ext.pause_menu:IsKilled()then
                    if request.exercise_hit and current.hit and current.hit.committed then
                        assert(lstg.tmpvar.death,'受击后未进入正式符卡练习失败菜单')
                        current.hit.practice_failed=true
                    else error('阶段尚未结束就弹出暂停菜单：'..Serialize(report.current))end
                end
                -- 按真实练习流程等待结束菜单，再选择正常返回标题动作。
                if(allEnded()or current.hit and current.hit.practice_failed)and not current.returning and not ext.pause_menu:IsKilled() then
                    current.returning=true
                    ext.PushPauseMenuOrder('返回标题菜单');ext.pause_menu:FlyOut()
                end
                if current.entered and scene and scene.stage_name=='menu' and scene.timer>=90 then
                    local intentional_hit=request.exercise_hit and current.hit and current.hit.practice_failed
                    assert(allEnded()or intentional_hit,'练习提前返回标题：'..current.key)
                    if intentional_hit then
                        assert(not IsValid(current.hit_root),'受击退出后仍遗留原作执行体')
                        for _,component in ipairs(current.components)do assert(not IsValid(component.object),'受击退出后仍遗留阶段宿主')end
                    end
                    assert(current.renders>0,'练习未执行实际绘制：'..current.key)
                    if current.mode=='defeat' and current.kind~='road' and not current.survival then
                        for _,c in ipairs(current.components) do assert(c.reason=='defeat','击破模式实际超时：'..current.key) end
                    end
                    if current.mode=='timeout' and current.kind~='road'and not intentional_hit then
                        for _,c in ipairs(current.components)do
                            if current.no_timeout then assert(current.no_timeout_window>=6000 and c.source_reason=='defeat','无超时攻击未完成观察和真实击破：'..current.key)
                            else assert(c.reason=='timeout','超时模式未沿原始超时结束：'..current.key)end
                        end
                    end
                    local remaining=hazards()
                    assert(remaining==0,'返回标题后仍有敌机或弹幕残留：'..remaining)
                    local bomb=current.bomb
                    if request.exercise_bomb then
                        assert(bomb and bomb.seen and bomb.source_active,'真实放雷按键未建立项目雷与原作活动状态')
                        assert(bomb.stock_after<=bomb.stock_before-1,'真实放雷未扣除项目库存')
                        assert(bomb.invalidated,'放雷未使原作符卡取得失效')
                        assert(bomb.cleared>=5,'放雷窗口未观察到至少五颗原作子弹进入消弹状态')
                    end
                    local hit=current.hit
                    if request.exercise_hit then assert(hit and hit.contacted and hit.committed,'原作子弹受击没有完成项目死亡结算')end
                    report.records[#report.records+1]={key=current.key,game=current.game,id=current.id,
                        kind=current.kind,mode=current.mode,frames=current.frames,renders=current.renders,
                        source_draws=current.source_draws,
                        initialized=#current.components,ended=#current.components,remaining=remaining,passed=true,
                        captured_source=current.captured_source,
                        no_timeout=current.no_timeout,no_timeout_window=current.no_timeout_window,
                        boundary=current.no_timeout and current.mode=='timeout'and'observed_endless_then_defeat'or nil,
                        exit_reason=intentional_hit and'hit'or nil,phase_completed=not intentional_hit,
                        hit=hit,bomb=bomb and{key_frame=bomb.key_frame,seen=bomb.seen,source_active=bomb.source_active,
                            stock_before=bomb.stock_before,stock_after=bomb.stock_after,invalidated=bomb.invalidated,cleared=bomb.cleared}}
                    -- 队列只保留待跑条目；历史条目的objects/components会继续引用完整原作世界。
                    -- 报告已保存所需标量，释放它们，避免长批次在安卓累积数GB内存。
                    queue[cursor]=false
                    report.current=nil;save();current=nil;nextCase()
                end
            elseif scene and scene.stage_name=='menu' and scene.timer>=90 then nextCase() end
        end,debug.traceback)
        if not ok then fail(err) end
        return complete
    end
    function FrameFunc()
        for _=1,request.steps_per_draw or 1 do if oneFrame()then return true end end
        return false
    end
    function RenderFunc()
        if complete then return end
        local ok,err=xpcall(function()
            render()
            if current and stage.current_stage and stage.current_stage.stage_name=='Spell Practice@Spell Practice' then
                current.renders=current.renders+1
                local pc98=(current.game==4 or current.game==2 or current.game==5)and current.first_render_root
                local pc98_ready=pc98 and IsValid(pc98)and not pc98.stopped and pc98.renders>0
                -- 首次实际绘制后才放行原作时钟，快速击破阶段也必须经过原生GPU绘制。
                if pc98_ready then pc98.options.manual=false end
                local pc98_capture=pc98_ready and pc98.ticks>=180
                if request.capture and not current.captured and not allEnded()and not(ui.ResourceLoading and ui.ResourceLoading.state)and mask_fader.time<=0 and(pc98_capture or current.game~=4 and current.game~=2 and current.game~=5 and current.frames>=600)then
                    if current.game==2 then
                        local m=TH47.session.active;local s=pc98.session
                        current.captured_source={ticks=pc98.ticks,draws=pc98.renders,source_frames=s.world.completed_frames,project=m.project==true,
                            player_x=player.x,player_y=player.y,player_hidden=player.hide,player_dialog=player.dialog,source_dialog=m.project_dialog,
                            hud_active=TH47.hud.active(),mid_row=s.world.context.midboss_tile_row,tile_rows=s.world.clock.rows,
                            world={lstg.world.scrl,lstg.world.scrr,lstg.world.scrb,lstg.world.scrt}}
                        if m.project then assert(not player.hide,'封魔录项目自机在正常攻击中仍被隐藏')end
                    end
                    if current.game==12 and TH45.session.active and TH45.session.active.root then
                        local session=TH45.session.active;local root=session.root;local runtime=root.runtime;local layers={}
                        for vm in pairs(runtime.scene.animation_nodes)do if vm.visible and not vm.native_deleted then
                            local key=tostring(vm.render_layer);layers[key]=(layers[key]or 0)+1
                        end end
                        current.captured_source={ticks=root.ticks,draws=root.draws,clock=session.hud.seconds,
                            hud_active=not not TH45.hud.active(),scene_level=stage.current_stage.level,layers=layers,
                            world={lstg.world.scrl,lstg.world.scrr,lstg.world.scrb,lstg.world.scrt},
                            bullets=runtime.scene.bullets.count,stage_visible=runtime.stage_visible}
                    end
                    plus.CreateDirectory('snapshot')
                    Snapshot('snapshot/official-six-'..current.game..'-'..current.id..'-'..current.mode..'.png')
                    current.captured=true
                end
            end
        end,debug.traceback)
        if not ok then fail(err) end
    end
end
return T
