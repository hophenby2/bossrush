-- 实际无头进程推进TH04全部关卡/对话/绘制；保留正式入口与声音边界。
local T={}
function T.install()
    ext.Debugging=function()end;AndroidFocus=function()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local f=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(f:read('*a'));f:close()
    local E=dofile('mod/GAME/original/pc98/th04_engine.lua')
    local W=dofile('mod/GAME/original/pc98/th04_world.lua')
    local report={run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},renders=0,refreshes=0,game_frames=0,passed=false,finished=false,
        scope='两名原作自机的普通/Extra四条连续MAIN：真实资源、阻塞对话、HUD/标题/提示、全部对象池及实际Metal光栅显示；每个观察到的阶段保存640×400 GPU读回并与提交字节核对。显式关闭受弹消费、固定左右射击和两次Bomb。音频请求仅记录，不含正式练习、项目自机或六作验收。'}
    local plans={{0,1},{1,1},{0,4},{1,4}}
    local scene=stage.New('Official04SessionTest');local active,started,complete=false,false,false
    local current,engine,index,age,step,last,pending=nil,nil,0,0,0,'',nil
    local function save()local out=assert(io.open('User/official04-session.json','wb'));out:write(Serialize(report));out:close()end
    local function begin()
        index=index+1
        if index>#plans then report.passed,report.finished,complete=true,true,true;save();return end
        local character,rank=unpack(plans[index]);current={index=index,character=character,rank=rank,phases={},renders=0,refreshes=0,audio_requests=0}
        report.records[#report.records+1]=current;age,step,last,pending=0,0,'',nil
        engine=E.new({character=character,shot_type=0,stage=rank==4 and 6 or 0,rank=rank,turbo=true,seed=17,consume_player_hits=false},
            {audio=function()current.audio_requests=current.audio_requests+1 end})
    end
    function scene:init()
        ext.notUIdraw=true;report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        cc.Director:getInstance():setAnimationInterval(1/1000);plus.CreateDirectory('snapshot');begin();active=true;save()
    end
    function scene:frame()
        if not active or complete then return end
        if current.completed and not pending then
            local name=engine.name;E.stop(engine);assert(not CheckRes('tex',name),'TH04退出后画面纹理仍在资源池');begin();if complete then return end
        end
        if pending then return end
        for _=1,128 do
            local s,w=engine.session,engine.session.world
            local keys=32+(math.floor(step/240)%2==0 and 4 or 8)+((step==1024 or step==2048)and 16 or 0)
            if s.dialog then keys=s.script.status=='release'and 0 or 32 end
            E.refresh(engine,keys,step%600>=300);step=step+1;current.refreshes=current.refreshes+1;report.refreshes=report.refreshes+1
            local b=W.boss(w);local key=w.stage_id..':'..w.boss_name..':'..tostring(w.boss_active)..':'..b.phase..':'..tostring(s.dialog and s.dialog.kind)
            if key~=last then
                last=key;pending={key=key,game_frame=w.completed_frames,stage=w.stage_id,boss=w.boss_name,active=w.boss_active,phase=b.phase,dialog=s.dialog and s.dialog.kind or ''}
                current.phases[#current.phases+1]=pending
            end
            if s.complete then
                current.completed,current.result,current.game_frames=true,s.result,w.completed_frames
                report.game_frames=report.game_frames+w.completed_frames
            end
            assert(step<=250000,'TH04连续MAIN未完成');if pending or s.complete then break end
        end
    end
    function scene:render()
        if not active or complete or not engine then return end
        SetViewMode('ui');RenderClear(Color(255,0,0,0));local _,bytes=E.draw(engine)
        current.renders=current.renders+1;report.renders=report.renders+1
        if pending then
            local n=#current.phases;local prefix=string.format('snapshot/th04-session-%d-%03d',index,n)
            local image=assert(engine.pixels.texture:getTexture():newImage(false),'TH04 Metal画面读回失败')
            assert(image:saveToFile(AndroidPlatform.resolve(prefix..'.png')),'TH04 Metal画面保存失败')
            local f=assert(io.open(prefix..'.rgba','wb'));f:write(bytes);f:close()
            pending.screenshot,pending.expected=prefix..'.png',prefix..'.rgba';pending=nil;save()
        end
    end
    local frame,render=FrameFunc,RenderFunc
    local function fail(error)report.error=tostring(error);report.finished=true;complete=true;save()end
    FrameFunc=function()
        local ok,error=xpcall(function()
            if complete then return end;assert(not frame(),'TH04连续MAIN诊断提前退出');local s=stage.current_stage
            if not started and s and s.stage_name=='menu'and s.timer>=90 then started=true;stage.Set('none','Official04SessionTest')end
        end,debug.traceback)
        if not ok then fail(error)end;return complete
    end
    RenderFunc=function()if not complete then local ok,error=xpcall(render,debug.traceback);if not ok then fail(error)end end end
end
return T
