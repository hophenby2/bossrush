-- TH02实际无头Metal连续路线；完整原绘制、对话和奖金，受弹由诊断保命。
local T={}
function T.install()
    ext.Debugging=function()end;AndroidFocus=function()end;GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local f=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(f:read('*a'));f:close()
    local E=dofile('mod/GAME/original/pc98/th02_engine.lua')
    local report={run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},renders=0,refreshes=0,game_frames=0,passed=false,finished=false,
        scope='三型原作自机×普通/Extra六条连续TH02 MAIN。完整包内图像、双页VRAM/滚动、原对话/奖金和各池；记录每个观察到的Boss阶段并逐字节核对640×400 Metal纹理读回。诊断将原无敌计数设为200，射击按原按键脉冲，两次原Bomb。音频仅记录请求；尚非正式逐卡/项目自机验收。'}
    local plans={};for kind=0,2 do plans[#plans+1]={kind,3};plans[#plans+1]={kind,4}end
    local scene=stage.New('Official02SessionTest');local active,started,complete=false,false,false
    local engine,current,index,step,last,pending=nil,nil,0,0,'',nil
    local function save()local out=assert(io.open('User/official02-session.json','wb'));out:write(Serialize(report));out:close()end
    local function begin()
        index=index+1;if index>#plans then report.passed,report.finished,complete=true,true,true;save();return end
        local kind,rank=unpack(plans[index]);current={index=index,shot_type=kind,rank=rank,phases={},renders=0,refreshes=0,audio_requests=0};report.records[#report.records+1]=current;step,last,pending=0,'',nil
        engine=E.new({shot_type=kind,stage=rank==4 and 5 or 0,rank=rank,seed=12345,lives=3,bombs=3,start_lives=3,start_bombs=3,power=80,repair_unowned_lines=true,repair_bombs_last_frame=true},
            {audio=function()current.audio_requests=current.audio_requests+1 end})
    end
    function scene:init()
        ext.notUIdraw=true;report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        cc.Director:getInstance():setAnimationInterval(1/1000);plus.CreateDirectory('snapshot');begin();active=true;save()
    end
    function scene:frame()
        if not active or complete then return end
        if current.completed and not pending then local name=engine.name;E.stop(engine);assert(not CheckRes('tex',name),'TH02画面纹理未释放');begin();if complete then return end end
        if pending then return end
        for _=1,128 do
            local s,w=engine.session,engine.session.world;w.player.invincibility=200
            local keys=step%16>=8 and 16 or 0
            if w.context.stage_id==0 and(w.completed_frames==1024 or w.completed_frames==2048)then keys=keys+32 end
            E.refresh(engine,keys);step=step+1;current.refreshes=current.refreshes+1;report.refreshes=report.refreshes+1
            local id=w.context.stage_id
            local actor=({w.actors.rika,w.actors.meira,w.actors.stones,w.actors.marisa,w.actors.mima,w.actors.sigma})[id+1]
            local phase=id==4 and actor.word_26c68 or actor.phase or 0
            local pattern=id==4 and actor.word_26c6a or actor.pattern or 0
            local key=table.concat({id,tostring(w.boss_active),tostring(w.mid_active),phase,pattern,tostring(s.in_dialog),tostring(s.in_bonus)},':')
            if key~=last then last=key;pending={key=key,game_frame=w.completed_frames,stage=id,boss=w.boss_active,midboss=w.mid_active,phase=phase,pattern=pattern,dialog=s.in_dialog,bonus=s.in_bonus};current.phases[#current.phases+1]=pending end
            if s.complete then current.completed,current.result,current.game_frames=true,s.result,w.completed_frames;report.game_frames=report.game_frames+w.completed_frames end
            assert(step<=400000,'TH02连续MAIN未完成');assert(not w.game_over,'TH02诊断自机意外GameOver');if pending or s.complete then break end
        end
    end
    function scene:render()
        if not active or complete or not engine then return end
        SetViewMode('ui');RenderClear(Color(255,0,0,0));local bytes=E.draw(engine);current.renders=current.renders+1;report.renders=report.renders+1
        if pending then local prefix=string.format('snapshot/th02-session-%d-%03d',index,#current.phases)
            local image=assert(engine.pixels.texture:getTexture():newImage(false),'TH02 Metal画面读回失败');assert(image:saveToFile(AndroidPlatform.resolve(prefix..'.png')))
            local f=assert(io.open(prefix..'.rgba','wb'));f:write(bytes);f:close();pending.screenshot,pending.expected=prefix..'.png',prefix..'.rgba';pending=nil;save()
        end
    end
    local frame,render=FrameFunc,RenderFunc
    local function fail(error)report.error=tostring(error);report.finished=true;complete=true;save()end
    FrameFunc=function()local ok,error=xpcall(function()
        if complete then return end;assert(not frame(),'TH02诊断提前退出');local s=stage.current_stage
        if not started and s and s.stage_name=='menu'and s.timer>=90 then started=true;stage.Set('none','Official02SessionTest')end
    end,debug.traceback);if not ok then fail(error)end;return complete end
    RenderFunc=function()if not complete then local ok,error=xpcall(render,debug.traceback);if not ok then fail(error)end end end
end
return T
