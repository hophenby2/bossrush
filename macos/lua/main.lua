-- Mac 只提供窗口和输入差异，资源 / 对象 / 游戏循环继续共用 Android 移植层。
BossRushDesktop = true
package.preload.config = function()
    DEBUG=0;CC_USE_FRAMEWORK=true;CC_SHOW_FPS=false;CC_DISABLE_GLOBAL=false
    CC_DESIGN_RESOLUTION={width=960,height=540,autoscale='SHOW_ALL'}
    local width,height=1280,720
    local size=os.getenv('BOSSRUSH_MAC_DIAGNOSTIC_SIZE')
    if os.getenv('BOSSRUSH_MAC_HEADLESS')=='1'and size then
        local w,h=size:match('^(%d+)x(%d+)$');w,h=tonumber(w),tonumber(h)
        assert(w and h and w>=640 and h>=360 and w<=1920 and h<=1080,'无头诊断窗口尺寸无效')
        width,height=w,h
    end
    local director=cc.Director:getInstance()
    if not director:getOpenGLView() then
        director:setOpenGLView(cc.GLViewImpl:createWithRect('Boss Rush HD · Mac 测试版',{x=0,y=0,width=width,height=height},1,false))
    end
    lstg.MacConfigureDisplay()
    return {setting={windowed=true,windowsize_w=width,windowsize_h=height,resizable=false}}
end
local files=cc.FileUtils:getInstance()
local chunk=assert(loadstring(files:getStringFromFile('game/android/main.lua'),'@game/android/main.lua'))
chunk()
