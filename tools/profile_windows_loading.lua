-- 原生启动专项采样：记录各API独占/包含耗时、文件访问与加载任务，不推进额外游戏逻辑。
local clock=LoadingProfileClock
local result={ok=false,categories={},paths={},phases={},frame_ms=0,render_ms=0,loading_frames=0}
local phase='core'
local top,done
local ffi=require('ffi')
ffi.cdef[[
typedef struct { unsigned long low,high; } LoadingFileTime;
void* __stdcall GetCurrentThread(void);
int __stdcall GetThreadTimes(void*,LoadingFileTime*,LoadingFileTime*,LoadingFileTime*,LoadingFileTime*);
]]
local kernel=ffi.load('kernel32')
local times=ffi.new('LoadingFileTime[4]');local thread=kernel.GetCurrentThread()
local function cpu()
    assert(kernel.GetThreadTimes(thread,times,times+1,times+2,times+3)~=0)
    return (tonumber(times[2].low)+tonumber(times[3].low)+(tonumber(times[2].high)+tonumber(times[3].high))*4294967296)/10000
end
local function now() return clock:GetElapsed()*1000 end
local function pack(...) return {n=select('#',...),...} end
local function add(t,key,elapsed,own)
    local row=t[key]
    if not row then row={calls=0,total_ms=0,self_ms=0,max_ms=0};t[key]=row end
    row.calls=row.calls+1;row.total_ms=row.total_ms+elapsed;row.self_ms=row.self_ms+own;row.max_ms=math.max(row.max_ms,elapsed)
end
local function tracked(category,fn,keyPosition,fixed)
    return function(...)
        local parent=top;local scope={children=0};top=scope
        local started=now();local cpuStarted=LoadingProfileCPU and category=='LoadTexture' and cpu()
        if LoadingProfileTrace and category=='LoadTexture' then
            result.texture_requests=result.texture_requests or {}
            result.texture_requests[#result.texture_requests+1]={name=select(1,...),path=select(2,...),
                mipmap=not not select(3,...),pool=lstg.GetResourceStatus()}
        end
        local values=pack(fn(...));local elapsed=now()-started
        top=parent;if parent then parent.children=parent.children+elapsed end
        local own=math.max(0,elapsed-scope.children)
        add(result.categories,category,elapsed,own)
        if cpuStarted then
            result.texture_cpu_ms=(result.texture_cpu_ms or 0)+cpu()-cpuStarted
            local option=select(3,...) and 'mipmap' or 'no_mipmap'
            result[option..'_texture_ms']=(result[option..'_texture_ms'] or 0)+elapsed
        end
        add(result.phases,phase..'/'..category,elapsed,own)
        local key=fixed or keyPosition and select(keyPosition,...)
        if type(key)=='string' then add(result.paths,category..'/'..key:gsub('\\','/'),elapsed,own) end
        return unpack(values,1,values.n)
    end
end
for _,name in ipairs({'LoadTexture','LoadSound','LoadMusic','LoadTTF','LoadTrueTypeFont','LoadFont','LoadFX','LoadPS',
                      'LoadImage','LoadAnimation','GetTextureSize','LoadTextFile','DoFile','SystemLog'}) do
    if lstg[name] then
        lstg[name]=tracked(name,lstg[name],(name=='DoFile' or name=='LoadTextFile') and 1 or 2)
        _G[name]=lstg[name]
    end
end
dofile=lstg.DoFile
for _,name in ipairs({'FileExist','FileExistEx','EnumFiles','EnumFilesEx'}) do
    if lstg.FileManager[name] then lstg.FileManager[name]=tracked('FileManager.'..name,lstg.FileManager[name],1) end
end
local function save(ok,message)
    if done then return end
    done=true;result.ok,result.error=ok,message;result.total_ms=now()
    local f=assert(io.open('loading-profile.json','wb'));f:write(cjson.encode(result));f:close()
end
lstg.DoFile('game-core.lua')
result.core_ms=now()
local initialize=GameInit
function GameInit()
    local ok,message=xpcall(function()
        phase='initialize';local started=now()
        setting.mod='launcher';initialize()
        setting.mod='东方Collection';cur_setting=DeSerialize(Serialize(setting))
        assert(ChangeVideoMode2(setting));ResetScreen()
        Include('mod/root.lua');InitAllClass();InitGameSaveData();stage.next_stage=stage.stages.init
        result.initialize_ms=now()-started
        assert(not GameDebug.enabled)
        for key,fn in pairs(LoadRes) do
            if type(fn)=='function' then LoadRes[key]=tracked('LoadRes',fn,nil,tostring(key)) end
        end
        local loading=stage.stages.init
        local init,loadingFrame=loading.init,loading.frame
        loading.init=function(self,...)
            phase='resources';result.resources_begin_ms=now()
            return init(self,...)
        end
        loading.frame=function(self,...)
            local start=now();loadingFrame(self,...)
            result.loading_frame_ms=(result.loading_frame_ms or 0)+now()-start
            result.loading_frames=result.loading_frames+1
            if self.jump and not result.resources_ms then
                result.resources_ms=now()-result.resources_begin_ms;phase='transition'
            end
        end
        local frame,render=FrameFunc,RenderFunc
        FrameFunc=function()
            if done then return true end
            local start=now();local good,value=xpcall(frame,debug.traceback);result.frame_ms=result.frame_ms+now()-start
            if not good then save(false,value);return true end
            return value
        end
        RenderFunc=function()
            if done then return end
            local start=now();local good,value=xpcall(render,debug.traceback);result.render_ms=result.render_ms+now()-start
            if not good then save(false,value);return end
            if stage.current_stage and stage.current_stage.stage_name=='menu' then save(true) end
        end
    end,debug.traceback)
    if not ok then save(false,message);FrameFunc=function() return true end;RenderFunc=function() end end
end
