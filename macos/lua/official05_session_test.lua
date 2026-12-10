-- 无头Metal直接运行怪绮谈MAIN；真实TX2/素材/双页和四机体雷，保留各阶段GPU读回。
local T={}
function T.install()
    ext.Debugging=function()end;AndroidFocus=function()end;GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local f=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(f:read('*a'));f:close()
    local E=dofile('mod/GAME/original/pc98/th05_engine.lua')
    local report={run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},renders=0,refreshes=0,game_frames=0,passed=false,finished=false,
        scope='四原作机体的普通/Extra八条MAIN，实际TX2、原素材、双页光栅、各阶段和雷的GPU读回。固定无敌及左右射击；音频仅记录请求，不能代替正式练习、项目机体或六作验收。'}
    local plans=request.plans or{{0,1},{1,1},{2,1},{3,1},{0,4},{1,4},{2,4},{3,4}}
    local scene=stage.New('Official05SessionTest');local started,complete=false,false;local engine,current,index,step,last,pending=nil,nil,0,0,'',nil
    local function save()local out=assert(io.open('User/official05-session.json','wb'));out:write(Serialize(report));out:close()end
    local function begin()
        index=index+1;if index>#plans then report.passed,report.finished,complete=true,true,true;save();return end
        local character,rank=unpack(plans[index]);current={index=index,character=character,rank=rank,phases={},renders=0,refreshes=0,audio_requests=0,bombs={}}
        report.records[#report.records+1]=current;step,last,pending=0,'',nil
        engine=E.new({character=character,stage=rank==4 and 6 or 0,rank=rank,seed=17},{before_player=function(w)w.player.invincibility=203 end,audio=function()current.audio_requests=current.audio_requests+1 end})
    end
    function scene:init()
        ext.notUIdraw=true;report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        cc.Director:getInstance():setAnimationInterval(1/1000);plus.CreateDirectory('snapshot');begin();save()
    end
    function scene:frame()
        if complete then return end
        if current.completed and not pending then local name=engine.name;E.stop(engine);assert(not CheckRes('tex',name),'TH05退出后遗留画面纹理');begin();if complete then return end end
        if pending then return end
        for _=1,128 do
            local s,w=engine.session,engine.session.world
            local keys=32+(math.floor(step/240)%2==0 and 4 or 8)+((step==1024 or step==2048)and 16 or 0)
            if w.pending then keys=s.dialog.wait and s.dialog.wait.kind=='press'and 32 or 0 end
            E.refresh(engine,keys,step%600>=300);step=step+1;current.refreshes=current.refreshes+1;report.refreshes=report.refreshes+1
            if w.bomb.active~=0 then current.bombs[w.c.stage_id..':'..w.bomb.frame]=true end
            local key=w.c.stage_id..':'..w.boss_name..':'..w.boss.phase..':'..tostring(w.pending~=nil)..':'..(w.bomb.active~=0 and math.floor(w.bomb.frame/32)or'-')
            if key~=last then last=key;pending={key=key,game_frame=w.completed_frames,stage=w.c.stage_id,boss=w.boss_name,active=w.c.boss_update~=w.c.null_far,phase=w.boss.phase,dialog=w.pending~=nil};current.phases[#current.phases+1]=pending end
            if s.complete then current.completed,current.result,current.game_frames=true,s.result,w.completed_frames;report.game_frames=report.game_frames+w.completed_frames end
            assert(step<=400000,'TH05连续MAIN未完成');if pending or s.complete then break end
        end
    end
    function scene:render()
        if complete or not engine then return end
        SetViewMode('ui');RenderClear(Color(255,0,0,0));local bytes=E.draw(engine);current.renders=current.renders+1;report.renders=report.renders+1
        if pending then
            local prefix=string.format('snapshot/th05-session-%d-%03d',index,#current.phases)
            local image=assert(engine.pixels.texture:getTexture():newImage(false));assert(image:saveToFile(AndroidPlatform.resolve(prefix..'.png')))
            local f=assert(io.open(prefix..'.rgba','wb'));f:write(bytes);f:close();pending.screenshot,pending.expected=prefix..'.png',prefix..'.rgba';pending=nil;save()
        end
    end
    local frame,render=FrameFunc,RenderFunc
    local function fail(error)report.error=tostring(error);report.finished=true;complete=true;save()end
    FrameFunc=function()
        local ok,error=xpcall(function()if complete then return end;assert(not frame(),'TH05诊断提前退出');local s=stage.current_stage;if not started and s and s.stage_name=='menu'and s.timer>=90 then started=true;stage.Set('none','Official05SessionTest')end end,debug.traceback)
        if not ok then fail(error)end;return complete
    end
    RenderFunc=function()if not complete then local ok,error=xpcall(render,debug.traceback);if not ok then fail(error)end end end
end
return T
