-- Android 与 macOS 共用的 Sub 启动链，不加载 Windows DLL。
local desktop = rawget(_G, 'BossRushDesktop')
cc, ccb, ccui, ccexp = cc or ax, ccb or axb, ccui or axui, ccexp or axexp
__G__TRACKBACK__ = function(message)
    local text = debug.traceback(tostring(message), 2)
    lstg.SystemLog('BOSSRUSH_BOOT_ERROR: ' .. text)
    lstg.Print(text)
    return text
end
local bootError = __G__TRACKBACK__
local function bootstrap()
-- 原生ARM设备使用大块机器码；只有ARM转译器需要缩小W^X切换范围。
-- 与Windows保留相同的总容量和分支轨迹上限，不能因模拟器问题限制真机热代码。
if jit and jit.status() then
    local translated=not desktop and lstg.AndroidUsesArmTranslation and lstg.AndroidUsesArmTranslation() or false
    local block=translated and 64 or 16384
    require('jit.opt').start(3,'sizemcode='..block,'maxmcode=16384','maxtrace=8192','maxside=1024')
    lstg.SystemLog(('BOSSRUSH_JIT: enabled=true arm_translation=%s sizemcode=%d maxside=1024'):format(tostring(translated),block))
end
local bootClock = lstg.AndroidClock or os.clock
local bootStart = bootClock()
local function startupMark(phase)
    lstg.SystemLog(string.format('BOSSRUSH_STARTUP: %s %.1f ms', phase, (bootClock()-bootStart)*1000))
end
lstg.SystemLog('BOSSRUSH_BOOT: '..(desktop and 'macOS' or 'Android')..' 入口')
local fu = cc.FileUtils:getInstance()
fu:addSearchPath('src/')
fu:addSearchPath('res/')
require('config')
require('cocos.init')
startupMark('cocos_ready')
package.path = package.path .. ';?/__init__.lua;'
lstg.SystemLog('BOSSRUSH_BOOT: Cocos 脚本已加载')
setmetatable(_G, nil)
require('cc.ext')
require('cc.to_string')
require('cc.color')
i18n = function(text) return text end
for _, namespace in ipairs({ lstg, cc, ccb }) do
    for _, value in pairs(namespace) do
        if type(value) == 'table' and getmetatable(value) and (value.create or value.new) then
            getmetatable(value).__call = function(class, ...) return (class.create or class.new)(class, ...) end
        end
    end
end
local director = cc.Director:getInstance()
director:setDisplayStats(false)
local frameSize = director:getOpenGLView():getFrameSize()
director:getOpenGLView():setDesignResolutionSize(frameSize.width, frameSize.height, cc.ResolutionPolicy.EXACT_FIT)
local scene = cc.Scene:create()
director:runWithScene(scene)
local function finishNativeStartup()
    if desktop then return end
    local ok, result, message = pcall(function()
        return require('cocos.cocos2d.luaj').callStaticMethod(
            'org/bossrush/hd/BossRushActivity', 'finishStartup', {}, '()V')
    end)
    if not ok or not result then lstg.SystemLog('BOSSRUSH_STARTUP_OVERLAY: '..tostring(message or result)) end
end
local function fail(message)
    local text = debug.traceback(tostring(message), 2)
    lstg.SystemLog('BOSSRUSH_ERROR: ' .. text)
    local label = cc.Label:createWithSystemFont('东方Collection '..(desktop and 'macOS' or 'Android')..'\n' .. text, 'sans-serif', 16*frameSize.height/540)
    label:setDimensions(frameSize.width-80, frameSize.height-80)
    label:setPosition(frameSize.width/2, frameSize.height/2); label:setTextColor({ r=255,g=150,b=150,a=255 })
    scene:addChild(label, 10000)
    finishNativeStartup()
    scene:unscheduleUpdate()
    return text
end
__G__TRACKBACK__ = fail
local function start()
    lstg.FrameInit()
    startupMark('frame_init')
    -- x 的帧率计数未包含 Cocos 提交耗时；HUD 使用完整显示帧的墙钟计数。
    local displayedFPS, uiFpsStart, uiFpsFrames = 60, lstg.AndroidClock(), 0
    lstg.GetFPS = function() return displayedFPS end
    lstg.SystemLog('BOSSRUSH_GPU: ' .. lstg.AndroidRendererInfo())
    for k, v in pairs(lstg) do _G[k] = v end
    FileTaskWrapper = function(_, _, task) return task() end
    FileTaskAsyncWrapper = function(_, _, task) return task() end
    string.path_uniform = function(path) return path:gsub('\\', '/') end
    require('core.respool')
    local load = function(path) return assert(loadstring(fu:getStringFromFile(path), '@' .. path))() end
    load('game/android/render_modes.lua')
    if not desktop and lstg.AndroidSpriteClipping then lstg.AndroidSpriteClipping(true) end
    startupMark('render_modes')
    lstg.RenderMode:create('one', ccb.BlendOperation.ADD, ccb.BlendFactor.ONE,
        ccb.BlendFactor.ZERO, lstg.RenderMode:getByName(''):getProgram())
    AndroidPlatform = load('game/android/platform.lua')
    load('game/android/compat.lua')
    if desktop then load('game/macos/compat.lua') end
    load('game/android/atlas_textures.lua')
    load('game/android/lazy_textures.lua')
    if desktop and os.getenv('BOSSRUSH_ATLAS_TRACE')=='1' then load('game/android/atlas_usage_trace.lua') end
    if desktop and os.getenv('BOSSRUSH_MAC_TEST')=='rogue-entry-profile' then
        RogueEntryProfile=load('game/macos/rogue_entry_profile.lua')
        RogueEntryProfile.boot()
    end
    AndroidPortrait=load('game/android/portrait.lua')
    if desktop then DesktopPortrait=load('game/THlib/UI/desktop_portrait.lua')(AndroidPortrait) end
    args = {}; start_game = true; cjson = cjson or json
    lstg.DoFile('launch.lua')
    local originalLoadConfigure = loadConfigure
    local function mobileSetting(s)
        s.mod = '东方Collection'; s.resx, s.resy, s.windowed = frameSize.width, frameSize.height, desktop==true
        s.nosplash = true
        if desktop then s.vsync=true elseif s.vsync==nil then s.vsync=false end
        -- 升级安装也启用新的移动端默认值；之后手动关闭的选择继续保留。
        if not desktop and not s.touchUnlimitedDefaultApplied then
            s.touchUnlimited, s.touchUnlimitedDefaultApplied = true, true
        end
        if not desktop then
            if s.androidPortrait==nil then s.androidPortrait=true end
            if s.touchSlowMode~=2 and s.touchSlowMode~=3 then s.touchSlowMode=1 end
            if s.androidBackgroundDefaultApplied~=2 then
                -- 将旧版默认关闭迁移为开启；此后仍保留玩家手动修改的选项。
                s.displayBG, s.androidBackgroundDefaultApplied = true, 2
            end
            if not s.touchBombIntervalDefaultApplied then
                -- 旧版默认100毫秒迁移到170毫秒，已有自定义间隔继续保留。
                if s.touchBombInterval==nil or s.touchBombInterval==100 then s.touchBombInterval=170 end
                s.touchBombIntervalDefaultApplied=true
            end
        end
    end
    mobileSetting(default_setting)
    function loadConfigure() originalLoadConfigure(); mobileSetting(setting) end
    function ChangeVideoMode2(s)
        s=s or cur_setting or setting
        SetVsync(s.vsync==true)
        if AndroidPortrait then AndroidPortrait.configure(s) end
        return true
    end
    function setting_keys_default()
        cur_setting.keys = DeSerialize(Serialize(default_setting.keys))
        cur_setting.keysys = DeSerialize(Serialize(default_setting.keysys))
    end
    function save_setting()
        mobileSetting(cur_setting)
        local f = assert(io.open('User/setting', 'w')); f:write(format_json(Serialize(cur_setting))); f:close()
    end
    mobileSetting(setting)
    setting.allowsnapshot = true
    cur_setting = DeSerialize(Serialize(setting))
    AndroidInput = load(desktop and 'game/macos/input.lua' or 'game/android/input.lua')
    lstg.DoFile('core.lua')
    startupMark('core_ready')
    -- Sub 的辅助函数仅返回内容区坐标；Android 超宽屏 RT 使用完整物理画布。
    local worldToScreen = WorldToScreen
    WorldToScreen = function(...)
        local x, y = worldToScreen(...)
        return x + screen.dx, y + screen.dy
    end
    local profiler, diagnosticsMode, graphicsStarted
    local diagnostics = fu:isFileExist('game/android/profiler.lua') and io.open('User/android-diagnostics', 'rb')
    if diagnostics then
        local mode = diagnostics:read('*a'); diagnostics:close()
        diagnosticsMode = mode
        if lstg.AndroidSpriteClipping and mode:match('draw=unculled') then lstg.AndroidSpriteClipping(false) end
        AndroidInput.trace = mode:match('input') ~= nil
    end
    AndroidInstallClasses()
    -- 正常启动不执行开发诊断中的 GPU 回读与对象契约检查。
    if diagnosticsMode and (diagnosticsMode:match('graphics') or diagnosticsMode:match('contracts')) then
        if lstg.AndroidVerifyGraphics then assert(lstg.AndroidVerifyGraphics()) end
        AndroidVerifyObjects()
    end
    local newStage = stage.New
    stage.New = function(name, entrance, menu)
        return newStage(name, entrance or name == 'init', menu)
    end
    lstg.SystemLog('BOSSRUSH_GAMEINIT: 开始')
    GameInit()
    if diagnosticsMode and diagnosticsMode:match('^profile') then profiler = load('game/android/profiler.lua') end
    if not desktop and lstg.AndroidSetFrameBufferEnabled then
        lstg.AndroidSetFrameBufferEnabled(diagnosticsMode and diagnosticsMode:match('framebuffer=1')~=nil or false)
    end
    if diagnosticsMode and diagnosticsMode:match('contracts') then load('game/android/collision_check.lua').run() end
    if AndroidPortrait then AndroidPortrait.configure(setting) end
    startupMark('game_init')
    if not desktop then
        SetVsync(setting.vsync==true)
        local ok, result, message = pcall(function()
            return require('cocos.cocos2d.luaj').callStaticMethod('org/bossrush/hd/BossRushActivity',
                'configureRendering', {setting.androidNativeResolution==true}, '(Z)V')
        end)
        if not ok or not result then lstg.SystemLog('BOSSRUSH_RENDER_CONFIG: '..tostring(message or result)) end
    end
    lstg.SystemLog('BOSSRUSH_GAMEINIT: 完成')
    if desktop then load('game/macos/test.lua').install() end
    if not desktop and diagnosticsMode=='lenen' then load('game/android/lenen_test.lua').install(true) end
    if not desktop and diagnosticsMode and diagnosticsMode:match('^official%-six')then load('game/android/official_six.lua').install()end
    if diagnosticsMode and (diagnosticsMode:match('^profile') or diagnosticsMode:match('^benchmark')) then
        load('game/android/performance_case.lua').install(diagnosticsMode)
    end
    if diagnosticsMode and diagnosticsMode:match('^content') then load('game/android/content_check.lua').install(diagnosticsMode) end
    if diagnosticsMode and diagnosticsMode:match('drops') then load('game/android/drops_check.lua').install(diagnosticsMode) end
    local pauseCache = load('game/android/pause_cache.lua')
    AndroidPauseCache = pauseCache
    pauseCache.install()
    AndroidInput.install(scene)
    lstg.SystemLog('BOSSRUSH_INPUT: 已安装')
    local display = load('game/android/display.lua')
    local function syncSurfaceSize()
        local view = director:getOpenGLView()
        local size = view:getFrameSize()
        if size.width<=0 or size.height<=0 or (size.width==frameSize.width and size.height==frameSize.height) then return end
        frameSize = size
        view:setDesignResolutionSize(size.width, size.height, cc.ResolutionPolicy.EXACT_FIT)
        display.resize(size.width, size.height)
        lstg.SystemLog(string.format('BOSSRUSH_DISPLAY: surface=%dx%d scale=%.4f offset=%.2f,%.2f',
            size.width,size.height,screen.scale,screen.dx,screen.dy))
    end
    -- x 的绘制命令池每个 BeginScene 复用一次，触屏控件必须与游戏共用同一帧。
    local endScene = EndScene
    EndScene = function()
        local capture=GameNet and GameNet.Capture
        local old=capture and capture.suppress
        if capture then capture.suppress=true end
        -- 触屏控件处于屏幕最上层，不继承原作三维或离屏效果留下的深度状态。
        SetZBufferEnable(false)
        AndroidInput.render()
        if capture then capture.suppress=old end
        return endScene()
    end
    lstg.EndScene=EndScene
    function AndroidBack() AndroidInput.pulse(27) end
    AndroidFocus=load('game/android/focus.lua')(pauseCache,function()
        uiFpsStart,uiFpsFrames=lstg.AndroidClock(),0
        if PC98NativeAudio then for owner in pairs(PC98NativeAudio.owners)do PC98NativeAudio.reset_clock(owner)end end
    end)
    FocusLoseFunc = function() AndroidFocus(false) end
    local frames, previousStage = 0, false
    local clock = lstg.AndroidClock
    lstg.AndroidDrawStats()
    local sampleStart, sampleFrames, logicTime, renderTime = clock(), 0, 0, 0
    scene:scheduleUpdateWithPriorityLua(function()
        local ok = xpcall(function()
            local frameStarted=profiler and clock()
            frames = frames + 1
            syncSurfaceSize()
            if profiler then profiler.begin('input') end
            if lstg.BeginSoundFrame then lstg.BeginSoundFrame() end
            AndroidInput.beginFrame()
            if profiler then profiler.finish('input') end
            if frames <= 3 then
                lstg.SystemLog('BOSSRUSH_FRAME: ' .. frames .. ' stage=' .. tostring(stage.current_stage and stage.current_stage.stage_name))
            end
            local beforeLogic = clock()
            -- 仅私有 input 诊断使用保护，防止测试轨迹被死亡/重生中断；正式运行不进入此分支。
            if diagnosticsMode and diagnosticsMode:match('input') and player and IsValid(player) then player.protect=120 end
            if PC98NativeAudio then PC98NativeAudio.frame(clock()) end
            local quit = FrameFunc()
            local afterLogic = clock()
            if diagnosticsMode and diagnosticsMode:match('graphics') and not graphicsStarted and
                stage.current_stage and stage.current_stage.stage_name == 'menu' then
                graphicsStarted = true
                load(diagnosticsMode:match('fog') and 'game/android/fog_check.lua' or 'game/android/graphics_check.lua').run()
            end
            if stage.current_stage ~= previousStage then
                previousStage = stage.current_stage
                lstg.SystemLog('BOSSRUSH_STAGE: ' .. tostring(previousStage and previousStage.stage_name))
            end
            if AndroidPortrait then AndroidPortrait.beginRender() end
            RenderFunc()
            if frames == 1 then
                startupMark('first_game_frame')
                finishNativeStartup()
            end
            local afterRender = clock()
            if profiler then profiler.frame(afterRender-frameStarted,afterRender) end
            uiFpsFrames = uiFpsFrames+1
            if afterRender-uiFpsStart >= 1 then
                displayedFPS = uiFpsFrames/(afterRender-uiFpsStart)
                uiFpsStart, uiFpsFrames = afterRender, 0
            end
            sampleFrames = sampleFrames + 1
            logicTime = logicTime + afterLogic-beforeLogic
            renderTime = renderTime + afterRender-afterLogic
            if afterRender-sampleStart >= 5 then
                if profiler then profiler.report(sampleFrames) end
                local draws,vertices,drawMilliseconds,submit95,submit99,submitFrames = lstg.AndroidDrawStats()
                lstg.SystemLog(string.format('BOSSRUSH_PERF: stage=%s paused=%s fps=%.1f logic_ms=%.3f render_ms=%.3f submit_ms=%.3f draws=%d vertices=%d submit_p95_ms=%.3f submit_p99_ms=%.3f submit_frames=%d',
                    tostring(previousStage and previousStage.stage_name), tostring(not ext.pause_menu:IsKilled()),
                    sampleFrames/(afterRender-sampleStart), logicTime*1000/sampleFrames, renderTime*1000/sampleFrames,drawMilliseconds or 0,draws,vertices,submit95 or 0,submit99 or 0,submitFrames or 0))
                sampleStart, sampleFrames, logicTime, renderTime = afterRender, 0, 0, 0
            end
            if frames <= 3 then lstg.SystemLog('BOSSRUSH_RENDERED: ' .. frames) end
            AndroidInput.endFrame()
            if quit then director:endToLua() end
        end, fail)
        if not ok then scene:unscheduleUpdate() end
    end, 0)
    lstg.SystemLog('BOSSRUSH_READY: '..(desktop and 'macOS' or 'Android')..' 游戏循环已启动')
end
xpcall(start, fail)
end
xpcall(bootstrap, bootError)
