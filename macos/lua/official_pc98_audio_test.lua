-- 三作真实原生音频设备：捕获实际队列PCM，并记录暂停逻辑时仍推进的PMD时钟。
local T={}
function T.install()
    ext.Debugging=function()end;AndroidFocus=function()end;GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local file=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(file:read('*a'));file:close()
    local report={run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},passed=false,finished=false,board='PC-9801-26K / 4MHz / 48kHz stereo',
        scope='TH02/04/05正式Engine的原归档音乐/音效，通过PMD和YMFM提交实际音频设备；保存完整队列前PCM、全部装载字节和时长/命令轨迹。暂停原逻辑期间声音时钟继续。此项不替代完整关卡或其它音源配置。'}
    local native={create=lstg.PC98PmdCreate,load=lstg.PC98PmdLoad,command=lstg.PC98PmdCommand,advance=lstg.PC98PmdAdvance}
    local owners={};local current,engine,started,complete,index=nil,nil,false,false,0;local plans=request.games or{2,4,5};local begin_time
    local function save()local out=assert(io.open('User/official-pc98-audio.json','wb'));out:write(Serialize(report));out:close()end
    lstg.PC98PmdCreate=function(audible)
        assert(audible,'音频设备检查未启用真实播放');local id,err=native.create(audible);assert(id,err);current.handle=id;owners[id]=current
        current.pcm_path='snapshot/pc98-audio-'..index..'.pcm';current.pcm_file=assert(io.open(current.pcm_path,'wb'));return id
    end
    lstg.PC98PmdLoad=function(id,data,effects)
        local row=assert(owners[id]);local path=string.format('snapshot/pc98-audio-%d-input-%d.bin',index,#row.loads+1);local f=assert(io.open(path,'wb'));f:write(data);f:close()
        row.loads[#row.loads+1]={path=path,effects=effects,size=#data};row.trace[#row.trace+1]={kind='load',input=#row.loads};return native.load(id,data,effects)
    end
    lstg.PC98PmdCommand=function(id,command)local row=assert(owners[id]);row.trace[#row.trace+1]={kind='command',value=command};return native.command(id,command)end
    lstg.PC98PmdAdvance=function(id,ns,keep,enqueue)
        local row=assert(owners[id]);local data,err=native.advance(id,ns,true,enqueue);assert(data,err);row.pcm_file:write(data);row.bytes=row.bytes+#data;row.elapsed_ns=row.elapsed_ns+ns;row.trace[#row.trace+1]={kind='advance',value=ns,enqueue=enqueue~=false,samples=#data/4};return keep and data or true
    end
    local scene=stage.New('OfficialPC98AudioTest')
    local function begin()
        index=index+1;if index>#plans then report.passed,report.finished,complete=true,true,true;save();return end
        current={game=plans[index],loads={},trace={},bytes=0,elapsed_ns=0,renders=0};report.records[#report.records+1]=current
        local E=dofile(string.format('mod/GAME/original/pc98/th%02d_engine.lua',current.game));current.module=E
        engine=E.new({character=0,shot_type=0,stage=0,rank=1,seed=17,lives=3,bombs=3,start_lives=3,start_bombs=3,power=80,
            repair_unowned_lines=true,repair_bombs_last_frame=true,consume_player_hits=false})
        assert(engine.audio and engine.audio.realtime);E.refresh(engine,0,false);begin_time=lstg.AndroidClock()
    end
    function scene:init()
        ext.notUIdraw=true;report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        plus.CreateDirectory('snapshot');cc.Director:getInstance():setAnimationInterval(1/60);begin()
    end
    function scene:frame()
        if complete then return end
        local age=lstg.AndroidClock()-begin_time;local audio=engine.audio
        if age>=2 and not current.pause_before then current.pause_before={ticks=engine.ticks,samples=PC98NativeAudio.stats(audio).samples}end
        if age>=3.5 and not current.pause_after then current.pause_after={ticks=engine.ticks,samples=PC98NativeAudio.stats(audio).samples};assert(current.pause_before.ticks==engine.ticks and current.pause_after.samples-current.pause_before.samples>48000,'原逻辑暂停时PMD未独立推进')end
        if age<2 or age>=3.5 then
            local w=engine.session.world;if current.game==4 then w.life.invincibility=203 else w.player.invincibility=203 end
            current.module.advance(engine,1000000000/60,current.game==2 and(engine.ticks%16>=8 and 16 or 0)or 32,true)
        end
        if age>=(request.seconds or 8)then
            current.stats=PC98NativeAudio.stats(audio);current.source_loads=audio.loads;current.requests,current.effects_started=audio.requests,audio.started;current.ticks=engine.ticks;current.pcm_file:close();current.pcm_file=nil
            assert(current.stats.samples==current.bytes/4 and current.stats.nonzero>1000 and current.stats.samples>250000,'原生PMD没有产生足够PCM')
            assert(current.stats.queued>1000 and current.stats.playing==1,'实际音频设备未提交/播放PCM');assert(current.effects_started>0,'未经过原音效更新链')
            current.module.stop(engine);assert(not next(PC98NativeAudio.owners),'音频会话释放后仍有拥有者');current.module=nil;save();begin()
        end
    end
    function scene:render()
        if complete then return end;SetViewMode('ui');RenderClear(Color(255,0,0,0));current.module.draw(engine);current.renders=current.renders+1
    end
    local frame,render=FrameFunc,RenderFunc
    local function fail(err)
        report.error=tostring(err);report.finished=true;complete=true
        if current and current.module and engine then current.module.stop(engine)end
        if current and current.pcm_file then current.pcm_file:close();current.pcm_file=nil end
        if current then current.module=nil end;save()
    end
    FrameFunc=function()
        local ok,err=xpcall(function()if complete then return end;assert(not frame(),'PC-98音频检查提前退出');local s=stage.current_stage;if not started and s and s.stage_name=='menu'and s.timer>=90 then started=true;stage.Set('none','OfficialPC98AudioTest')end end,debug.traceback)
        if not ok then fail(err)end;return complete
    end
    RenderFunc=function()if not complete then local ok,err=xpcall(render,debug.traceback);if not ok then fail(err)end end end
end
return T
