-- TH16完整关卡管理器联调；保留诊断无敌和固定输入，HUD/对话/动态文字仍为明确边界。
local Test={}
function Test.install()
    ext.Debugging=function()end;AndroidFocus=function()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local input=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(input:read('*a'));input:close()
    local E=dofile('mod/GAME/original/16/engine.lua');local T=dofile('mod/GAME/original/16/timer.lua')
    local report={diagnostic=true,run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},frames=0,renders=0,passed=false,finished=false,
        scope='真实TH16关卡ECL/STD、四机体之一、射击/伤害/碰撞/擦弹/物品/资源/Bomb/季节/声音、原始HUD/数字/名字纹理、绘制顺序/屏幕采样；固定输入与诊断无敌，对话跳过，符卡名使用项目字体，不是完整六作验收。'}
    local scene=stage.New('Official16SessionTest');local engine,current,started,done;local chapters=request.chapters or{1,2,3,4,5,6,7};local index=0
    local function save()local file=assert(io.open('User/official16-session.json','wb'));file:write(Serialize(report));file:close()end
    local function begin()
        index=index+1;local chapter=assert(chapters[index]);current={chapter=chapter,season=chapter==7 and 4 or request.season or 0,frames=0,renders=0,events={},transitions={},spells={},screenshots={},modes={},captured={}}
        local services={event=function(name,e,m,...)
            current.events[name]=(current.events[name]or 0)+1
            if name=='transition'then local a,sub,why=...;current.transitions[#current.transitions+1]={frame=m.frames,enemy=a.id,name=sub,reason=why}
            elseif name=='record_attempt'then local id,name=...;current.spells[#current.spells+1]={frame=m.frames,id=id,name=name};lstg.SystemLog('OFFICIAL16_SESSION_SPELL '..chapter..' '..id..' '..m.frames)
            elseif name=='dialogue'then return nil end
        end}
        engine=E.new(chapter,{difficulty=chapter==7 and 4 or 3,character=request.character or 0,season=current.season,power=400,
            season_power=1140,volume=20},services)
        local draw=engine.runtime.animations.host.draw
        engine.runtime.animations.host.draw=function(v)
            local mode=require('bit').band(require('bit').rshift(v.flags_lo,25),31);current.modes[tostring(mode)]=(current.modes[tostring(mode)]or 0)+1;return draw(v)
        end
        E.start(engine);save()
    end
    function scene:init()
        ext.notUIdraw=true;report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        cc.Director:getInstance():setAnimationInterval(1/1000);plus.CreateDirectory('snapshot');begin()
    end
    function scene:frame()
        if not engine or done then return end
        local m=engine.runtime;T.set(m.player.iframes,1000000)
        local n=current.frames+1
        E.step(engine,{shot=not request.no_shot,slow=true,bomb_pressed=n==1200,release_pressed=n==2400})
        current.frames=n;report.frames=report.frames+1
        local finish=request.full and m.complete or not request.full and n>=(request.frames or 3600)
        if finish then
            current.completed=m.complete;current.emitted=m.bullets.emitted;current.items=m.items.total_items_created;current.score=m.world.score;current.graze=m.world.graze;current.sounds=m.audio.played
            current.submissions=engine.submissions;E.stop(engine);current.remaining_animations=m.animations.owned;current.remaining_items=m.items.count
            assert(not m.manager.first and m.lasers.count==0 and m.animations.owned==0 and m.items.count==0,'TH16会话未回收')
            current.captured=nil;report.records[#report.records+1]=current;save()
            if index==#chapters then report.passed,report.finished=true,true;done=true;save()else begin()end
        end
        assert(n<(request.max_frames or 120000),'TH16完整关卡未走到原始结束指令')
    end
    function scene:render()
        if not engine or done then return end
        E.render(engine);current.renders=current.renders+1;report.renders=report.renders+1
        local key=current.frames>=600 and 'road' or nil
        if #current.spells>0 then key='spell-'..current.spells[#current.spells].id end
        if key and not current.captured[key]then
            local path=string.format('snapshot/th16-session-%d-%s.png',current.chapter,key);Snapshot(path)
            current.captured[key]=true;current.screenshots[#current.screenshots+1]={path=path,frame=current.frames,key=key};save()
        end
    end
    local frame,render=FrameFunc,RenderFunc
    local function fail(message)report.error=tostring(message);report.finished=true;done=true;save()end
    FrameFunc=function()
        for _=1,request.steps_per_draw or 4 do
            if done then return true end
            local ok,message=xpcall(function()
                assert(not frame(),'TH16关卡诊断提前退出');local s=stage.current_stage
                if not started and s and s.stage_name=='menu'and s.timer>=90 then started=true;stage.Set('none','Official16SessionTest')end
            end,debug.traceback)
            if not ok then fail(message);return true end
        end;return done
    end
    RenderFunc=function()if not done then local ok,message=xpcall(render,debug.traceback);if not ok then fail(message)end end end
end
return Test
