-- 原始PCM双声道和18首原始BGM的实际音频后端检查，隔离用户数据。
local Test={}
function Test.install()
    ext.Debugging=function()end;AndroidFocus=function()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local file=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(file:read('*a'));file:close()
    local A=dofile('mod/GAME/original/16/audio.lua');local E=dofile('mod/GAME/original/16/audio_engine.lua')
    local backend=E.new();local queue=A.new(backend)
    local report={run_id=request.run_id,source_fingerprint=request.source_fingerprint,sounds={},music={},passed=false,finished=false,
        scope='78个原始声音编号的双PCM实际启动/声像/循环标志/停止，以及18首原始BGM实际解码播放和停止；不证明声音设备输出或关卡调度。'}
    local scene=stage.New('Official16AudioTest');local started,done=false,false;local index,age=0,0;local tracks={}
    for name in pairs(A.data.music)do tracks[#tracks+1]=name end;table.sort(tracks);assert(#tracks==18)
    local function save()local out=assert(io.open('User/official16-audio.json','wb'));out:write(Serialize(report));out:close()end
    function scene:init()
        ext.notUIdraw=true
        report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        cc.Director:getInstance():setAnimationInterval(1/1000)
    end
    function scene:frame()
        if done then return end
        if age==0 then
            if index<78 then
                A.queue(queue,index,96);A.flush(queue,true,75)
                local row={id=index,channels={}}
                for side=1,2 do
                    local source=assert(FindResSound('original16_sound_'..index..'_'..side)):getSource()
                    assert(source:isPlaying(),'TH16 PCM未播放：'..index..'/'..side)
                    local looping=require('bit').band(A.data.sounds[index].flags,1)~=0
                    assert(source:isLooping()==looping,'TH16 PCM循环标志错误')
                    row.channels[side]={playing=source:isPlaying(),looping=source:isLooping(),time=source:getTime()}
                end
                report.sounds[#report.sounds+1]=row
            else
                local name=assert(tracks[index-77]);backend.play_music(name,A.data.music[name])
                local state=GetMusicState('original16_music_'..name);assert(state=='playing','TH16 BGM未播放：'..name..' '..tostring(state))
                report.music[#report.music+1]={name=name,state=state}
            end
        end
        age=age+1
        if age>=8 then
            if index<78 then
                A.pan(queue,index,-750);A.stop_sound(queue,index);A.flush(queue,true,75)
                assert(not backend.is_playing(index),'TH16 PCM未停止：'..index)
            else
                local name=tracks[index-77];local resource=assert(FindResMusic('original16_music_'..name));local source=resource:getSource()
                backend.stop_music(name)
                local state=GetMusicState('original16_music_'..name)
                -- LuaSTG-x的isStopped只表示自然播完；主动stop后可能报告paused。
                assert(not source:isPlaying()and source:getTime()==0,'TH16 BGM未停止/归零：'..name..' '..tostring(state))
                local row=report.music[#report.music];row.after_stop=state;row.stopped=true;row.position_after_stop=source:getTime()
            end
            index=index+1;age=0;save()
            if index==96 then A.stop(queue);done=true;report.passed,report.finished=true,true;save();lstg.SystemLog('OFFICIAL16_AUDIO_PASS')end
        end
    end
    function scene:render()SetViewMode('ui')end
    local frame,render=FrameFunc,RenderFunc
    local function fail(message)report.error=tostring(message);report.finished=true;done=true;save()end
    FrameFunc=function()
        if done then return true end
        local ok,message=xpcall(function()
            assert(not frame(),'TH16音频诊断提前退出');local s=stage.current_stage
            if not started and s and s.stage_name=='menu'and s.timer>=90 then started=true;stage.Set('none','Official16AudioTest')end
        end,debug.traceback)
        if not ok then fail(message)end;return done
    end
    RenderFunc=function()if not done then local ok,message=xpcall(render,debug.traceback);if not ok then fail(message)end end end
end
return Test
