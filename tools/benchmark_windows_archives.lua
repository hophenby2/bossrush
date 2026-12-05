-- 相同自动启动入口，记录资源准备与主菜单首帧；不计人工选择分辨率的等待。
local result=ArchiveBenchmarkResult
local clock=ArchiveBenchmarkClock
local function now() return clock:GetElapsed()*1000 end
local function save(ok,message)
    result.ok,result.error=ok,message
    local f=assert(io.open('benchmark-result.json','wb'));f:write(cjson.encode(result));f:close()
    ArchiveBenchmarkDone=true
end
local begin=now()
lstg.DoFile('game-core.lua')
result.core_ms=now()-begin
local initialize=GameInit
function GameInit()
    local ok,message=xpcall(function()
        local started=now()
        -- 复用正常启动器的初始化路径，自动确认同一分辨率；不计人工操作等待。
        setting.mod='launcher';initialize()
        setting.mod='东方Collection';cur_setting=DeSerialize(Serialize(setting))
        assert(ChangeVideoMode2(setting));ResetScreen()
        Include('mod/root.lua');InitAllClass();InitGameSaveData();stage.next_stage=stage.stages.init
        result.game_init_ms=now()-started
        assert(GameDebug and not GameDebug.enabled,'基准必须默认关闭调试模式')
        result.debug_enabled=GameDebug.enabled;result.engine=lstg.GetVersionName()
        assert(not lstg.FileManager.FileExist('core.lua',false),'不能从散装源码回退加载')
        local loading=stage.stages.init
        local init,loadingFrame=loading.init,loading.frame
        loading.init=function(self,...)
            result.resources_begin_ms=now();result.loading_frames=0
            return init(self,...)
        end
        loading.frame=function(self,...)
            loadingFrame(self,...);result.loading_frames=result.loading_frames+1
            if self.jump and not result.resources_ms then
                result.resources_ms=now()-result.resources_begin_ms
                result.progress_total=self.maxindex
            end
        end
        local frame,render=FrameFunc,RenderFunc
        FrameFunc=function()
            if ArchiveBenchmarkDone then return true end
            local good,value=xpcall(frame,debug.traceback)
            if not good then save(false,value);return true end
            return value
        end
        RenderFunc=function()
            if ArchiveBenchmarkDone then return end
            local good,value=xpcall(render,debug.traceback)
            if not good then save(false,value);return end
            if stage.current_stage and stage.current_stage.stage_name=='menu' then
                result.menu_first_render_ms=now();save(true)
            end
        end
    end,debug.traceback)
    if not ok then
        save(false,message);FrameFunc=function() return true end;RenderFunc=function() end
    end
end
