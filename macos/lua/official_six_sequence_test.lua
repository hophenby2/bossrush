-- 沿正式顺序/关卡练习入口射击通关，记录原作每一阶段及章节间对象释放。
local T={}
function T.install()
    local file=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'))
    local request=DeSerialize(file:read('*a'));file:close()
    local report={run_id=request.run_id,source_fingerprint=request.source_fingerprint,
        key=request.key,machine=request.machine,diagnostic=true,chapters={},errors={}}
    local frames,started,finished,current,catalog=0,false,false,nil,nil
    local work,session,game
    local enemy16=dofile('mod/GAME/original/16/enemy_manager.lua')
    local function original(root)return game==16 and root.runtime or root.scene end
    local retired={}
    local function save()
        local f=assert(io.open('User/official-six-sequence.json','wb'));f:write(Serialize(report));f:close()
    end
    local function window()
        local w=assert(lstg.MacWindowState)()
        assert(not w.visible and not w.focused and w.activation_policy==2,'顺序检查窗口不是无头状态')
        return w
    end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    ext.Debugging=function()end;AndroidFocus=function()end
    SaveResume.INTERVAL=math.huge
    cc.Director:getInstance():setAnimationInterval(1/1000)
    local input,frame,render=GetInput,FrameFunc,RenderFunc
    function GetInput()
        input()
        if not started then return end
        KeyState.shoot=true;KeyState.spell=false;KeyState.slow=true
        KeyState.left,KeyState.right,KeyState.up,KeyState.down=false,false,false,false
        local m=session and session.active;local root=m and m.root
        if root and IsValid(root)and not root.stopped and not root.stopping then
            if game==16 then
                local runtime=root.runtime;local target
                for _,phase in ipairs(runtime.phase_history)do if not phase.finished then
                    local candidate=enemy16.find(runtime.manager,phase.enemy)
                    if candidate and candidate.id==phase.enemy and(not target or candidate.own_boss_id==0)then target=candidate end
                end end
                if target then local dx=target.final_pos.pos.x-runtime.player.pos.x;local dy=400-runtime.player.pos.y
                    KeyState.left,KeyState.right=dx< -1,dx>1;KeyState.up,KeyState.down=dy< -2,dy>2;KeyState.slow=math.abs(dx)<8
                end
                return
            end
            local actor=root.scene.boss_slots[0]
            if actor and not actor.done then
                local p=m.controller and m.controller.player or{x=player.x,y=224-player.y}
                local dx,dy=actor.world.position[1]-p.x,400-p.y
                KeyState.left,KeyState.right=dx< -1,dx>1
                KeyState.up,KeyState.down=dy< -2,dy>2
                KeyState.slow=math.abs(dx)<8
            end
        end
    end
    local function launch()
        game=tonumber(request.key:match('^th(%d+)_'))
        assert(game==11 or game==12 or game==16,'本检查覆盖TH11/12/16顺序入口')
        catalog=dofile('mod/GAME/original/'..game..'/catalog.lua')
        work=game==11 and TH44 or game==16 and TH46 or TH45;session=work.session;report.game=game
        local runChapter,stop=work.runChapter,session.stop
        function work.runChapter(scene,chapter)
            assert(not current,'上一个章节未完成')
            current={name=chapter.name,frames_started=frames}
            runChapter(scene,chapter)
            assert(current.stopped,'章节结束没有释放原始会话')
            current.frames=frames-current.frames_started;current.frames_started=nil
            report.chapters[#report.chapters+1]=current;current=nil;save()
        end
        function session.stop(m)
            m=m or session.active
            local root=m and m.root
            if current and root and IsValid(root)and not root.stopped and not root.stopping then
                assert(game==16 and root.runtime.complete or game~=16 and root.scene.transition==1,'原作章节结束请求之前就停止：'..current.name)
                assert(root.ticks>0 and root.draws>0,'章节没有实际更新和绘制')
                local completed,phases,attacks={},{},{}
                local chapter=current.name=='EX'and 7 or tonumber(current.name)
                for _,case in ipairs(catalog.cases)do
                    if case.chapter==chapter and case.kind~='road'and not case.script_phase then attacks[case.program]=true end
                end
                for _,p in ipairs(original(root).phase_history)do
                    phases[#phases+1]={program=p.program,finished=p.finished,reason=p.reason,attack=attacks[p.program]or false}
                    if p.finished then completed[p.program]=true end
                    -- TH11也记录BossDead等退场子程序；仅攻击阶段具有完整转段门。
                    assert(not attacks[p.program]or p.finished,'章节结束时仍有未完成的原作攻击：'..p.program)
                end
                for _,case in ipairs(catalog.cases)do
                    if game==12 and case.chapter==chapter and case.kind~='road'and not case.script_phase then
                        assert(completed[case.program],'连续章节没有完成阶段：'..case.program)
                    end
                end
                local proxies={}
                for _,rows in pairs(m.project_actors or{})do for _,o in pairs(rows)do proxies[#proxies+1]=o end end
                current.ticks,current.draws,current.phases=root.ticks,root.draws,phases
                stop(m)
                -- RawDel在引擎帧末回收；跨过完整更新后再核对真实对象身份。
                assert(root.stopped or root.stopping,'章节切换未停止原作执行体')
                retired[#retired+1]={object=root,frame=frames}
                for _,o in ipairs(proxies)do retired[#retired+1]={object=o,frame=frames}end
                current.stopped=true;return
            end
            return stop(m)
        end
        GameDebug.enabled=true
        assert(OriginalSequence.start(request.key,request.machine,nil,request.chapter))
        report.window=window();started=true;save()
    end
    local function oneFrame()
        if finished then return true end
        local ok,err=xpcall(function()
            if started then lstg.var.cheat=true end
            assert(not frame(),'顺序检查完成前游戏请求退出')
            frames=frames+1;assert(frames<=request.max_frames,'连续顺序流程超过逻辑帧上限')
            for i=#retired,1,-1 do local row=retired[i]
                if frames>=row.frame+2 then
                    assert(not IsValid(row.object),'章节切换经过帧末后仍遗留旧执行体或判定代理')
                    table.remove(retired,i)
                end
            end
            local scene=stage.current_stage
            if not started then
                if scene and scene.stage_name=='menu'and scene.timer>=90 then launch()end
                return
            end
            local run=lstg.var.sequence_run
            if frames%120==0 then
                local m=session.active;local root=m and m.root
                report.current={frames=frames,chapter=run and run.chapter_name,stage=scene and scene.stage_name,
                    ticks=root and root.ticks,phases=root and #original(root).phase_history}
                save()
            end
            if run and run.finished and scene and scene.stage_name=='menu'and scene.timer>=90 then
                assert(run.won,'连续顺序流程未通关')
                assert(#report.chapters==run.total and run.completed==run.total,'连续顺序章节数不完整')
                local hazards=0
                for _,group in ipairs({GROUP.ENEMY,GROUP.ENEMY_BULLET,GROUP.ENEMY_BULLET2,GROUP.INDES,GROUP.LASER})do
                    for _ in ObjList(group)do hazards=hazards+1 end
                end
                assert(hazards==0,'连续顺序返回标题后遗留敌机或子弹')
                report.frames,report.window,report.passed,report.finished=frames,window(),true,true
                report.current=nil;finished=true;save()
            end
        end,debug.traceback)
        if not ok then report.errors[#report.errors+1]=err;report.finished=true;report.passed=false;finished=true;save()end
        return finished
    end
    function FrameFunc()
        for _=1,request.steps_per_draw do if oneFrame()then return true end end
        return false
    end
    function RenderFunc()
        if finished then return end
        local ok,err=xpcall(function()
            render()
            local m=session and session.active;local root=m and m.root
            if current and request.capture and root and IsValid(root)and not root.stopped and not root.stopping and not current.captured and root.ticks>=600 then
                plus.CreateDirectory('snapshot');Snapshot('snapshot/sequence-'..current.name..'.png');current.captured=true
            end
        end,debug.traceback)
        if not ok then report.errors[#report.errors+1]=err;report.passed=false;report.finished=true;finished=true;save()end
    end
end
return T
