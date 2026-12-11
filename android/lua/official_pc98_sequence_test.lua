-- 由tools/official-six/export_android_diagnostics.py生成，来源macos/lua/official_pc98_sequence_test.lua；实际安卓运行，不伪造Mac窗口状态。
-- TH02/TH04/TH05正式顺序入口：普通章节保留同一MAIN，结尾与单章退出必须释放执行体。
local T={}
function T.install()
    local file=assert(io.open('User/official-six-request.json','rb'));local request=DeSerialize(file:read('*a'));file:close()
    local game=assert(tonumber(request.key:match('^th(%d+)_')));assert(game==2 or game==4 or game==5)
    local report={run_id=request.run_id,source_fingerprint=request.source_fingerprint,key=request.key,machine=request.machine,game=game,chapters={},errors={},diagnostic=true}
    local frames,started,finished=0,false,false;local work,session,current,last_root;local roots={}
    local input,frame,render=GetInput,FrameFunc,RenderFunc
    local function save()local f=assert(io.open('User/official-pc98-sequence.json','wb'));f:write(Serialize(report));f:close()end
    local function window()return AndroidSixValidation.state()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end;ext.Debugging=function()end;AndroidFocus=function()end
    SaveResume.INTERVAL=math.huge;cc.Director:getInstance():setAnimationInterval(1/1000)
    function GetInput()
        input();if not started then return end
        KeyState.shoot=game~=2 or frames%16>=8;KeyState.spell=false;KeyState.slow=true;KeyState.left,KeyState.right,KeyState.up,KeyState.down=false,false,false,false
        local m=session and session.active;local root=m and m.root;if not root or not IsValid(root)or root.stopped then return end
        local s,w=root.session,root.session.world
        if game==2 then
            if s.in_dialog or s.in_bonus or s.in_key_delay then return end
            local x=w.common.shot_target_left;if x and x>=32 and x<416 then local px=m.project and player.x+224 or w.player.x+16;KeyState.left,KeyState.right=x-px< -2,x-px>2 end
        elseif game==5 then
            if w.pending then KeyState.shoot=s.dialog.wait and s.dialog.wait.kind=='press';return end
            local b=w.c.midboss_active~=0 and w.midboss or w.boss
            local dx=b.x-w.player.x;KeyState.left,KeyState.right=dx< -32,dx>32
        else
            if s.dialog then KeyState.shoot=s.script.status~='release';return end
            local b=w.midboss.actor.active and w.midboss.actor or(w.boss_name=='orange'and w.actor or w.actor.boss)
            local dx=b.x-w.movement.x;KeyState.left,KeyState.right=dx< -16,dx>16
        end
    end
    local function launch()
        work=game==2 and TH47 or game==5 and TH49 or TH48;session=work.session
        local runChapter,stop=work.runChapter,session.stop
        session.stop=function(m)
            m=m or session.active;local root=m and m.root
            if current and root and IsValid(root)and not root.stopped then
                current.root=root;local w=root.session.world;current.source_stage=game==2 and w.clock.stage or game==5 and w.c.stage_id or w.stage_id
            end
            return stop(m)
        end
        work.runChapter=function(scene,chapter)
            assert(not current);current={name=chapter.name,started=frames,phases={}};local before_root=session.active and session.active.root
            local before_ticks,before_draws=before_root and before_root.ticks or 0,before_root and before_root.renders or 0
            runChapter(scene,chapter)
            local root=current.root or session.active and session.active.root;assert(root,'PC-98章节没有执行体')
            local w=root.session.world;local id=chapter.name=='EX'and(game==2 and 5 or 6)or tonumber(chapter.name)-1
            local actual_stage=w and(game==2 and w.clock.stage or game==5 and w.c.stage_id or w.stage_id)or current.source_stage
            assert(actual_stage==id,'PC-98章节原作关卡不符')
            local same=before_root==root
            if last_root and id>0 and chapter.name~='EX'then assert(root==last_root,'普通章节丢失连续MAIN')end
            current.same_root=same;current.root_name=root.name;current.ticks=root.ticks-(same and before_ticks or 0);current.draws=root.renders-(same and before_draws or 0)
            current.stopped=root.stopped==true;current.held=not current.stopped and w.next_stage_requested==true
            assert(current.ticks>0 and current.draws>0 and(current.stopped or current.held),'PC-98章节缺少更新/绘制/原交接')
            current.frames=frames-current.started;current.started,current.root=nil,nil;report.chapters[#report.chapters+1]=current
            roots[root]=true;last_root=root;current=nil;save()
        end
        GameDebug.enabled=true;assert(OriginalSequence.start(request.key,request.machine,nil,request.chapter));report.window=window();started=true;save()
    end
    local function one()
        if finished then return true end
        local ok,error=xpcall(function()
            if started then lstg.var.cheat=true end;assert(not frame(),'PC-98顺序检查提前退出');frames=frames+1;assert(frames<600000,'PC-98顺序检查超限')
            local scene=stage.current_stage
            if not started then if scene and scene.stage_name=='menu'and scene.timer>=90 then launch()end;return end
            if current then local m=session.active;local root=m and m.root
                if root and IsValid(root)and not root.stopped then current.root=root
                    local w=root.session.world;local id=game==2 and w.context.stage_id or game==5 and w.c.stage_id or w.stage_id
                    if id then
                        local key=game==5 and(id..':'..w.boss_name..':'..w.boss.phase)or game==2 and(id..':'..tostring(w.boss_active)..':'..w.common.killed)or(id..':'..w.boss_name..':'..tostring(w.boss_active))
                        if current.last~=key then current.last=key;current.phases[#current.phases+1]={key=key,frame=w.completed_frames}end
                    end
                end
            end
            local run=lstg.var.sequence_run
            if frames%120==0 then report.current={frames=frames,chapter=run and run.chapter_name};save()end
            if run and run.finished and scene and scene.stage_name=='menu'and scene.timer>=90 then
                assert(run.won and #report.chapters==run.total and run.completed==run.total,'PC-98顺序未完整结束')
                for root in pairs(roots)do assert(not IsValid(root),'PC-98返回标题后残留执行体')end
                for _,group in ipairs({GROUP.ENEMY,GROUP.ENEMY_BULLET,GROUP.ENEMY_BULLET2,GROUP.INDES,GROUP.LASER})do for _ in ObjList(group)do error('PC-98返回标题后残留敌机/弹幕')end end
                report.current=nil;report.frames,report.window,report.passed,report.finished=frames,window(),true,true;finished=true;save()
            end
        end,debug.traceback)
        if not ok then report.errors[#report.errors+1]=error;report.finished,report.passed,finished=true,false,true;save()end;return finished
    end
    FrameFunc=function()for _=1,request.steps_per_draw do if one()then return true end end;return false end
    RenderFunc=function()if finished then return end;local ok,error=xpcall(function()
        render();local root=current and current.root
        -- 普通章节复用同一MAIN；累计ticks不能代表本章已显示，避免在换关黑场截图。
        if request.capture and root and IsValid(root)and not root.stopped and not current.captured
            and frames-current.started>=600 and not(ui.ResourceLoading and ui.ResourceLoading.state)and mask_fader.time<=0
            then plus.CreateDirectory('snapshot');Snapshot('snapshot/pc98-sequence-'..current.name..'.png');current.captured=true end
    end,debug.traceback);if not ok then report.errors[#report.errors+1]=error;report.finished,report.passed,finished=true,false,true;save()end end
end
return T
