-- 桌面竖屏：窗口方向、共用排版和鼠标触区；不接管战斗移动。
return function(P)
local D={};P.desktop=true
local resize=dofile('THlib/lib/display.lua').resize
if not BossRushDesktop and jit and jit.os=='Windows' then
    local ffi=require('ffi')
    ffi.cdef[[
        typedef struct { long left,top,right,bottom; } BossRushPortraitRect;
        int __stdcall SystemParametersInfoW(unsigned int,unsigned int,void*,unsigned int);
    ]]
    local system=ffi.load('user32')
    function D.workArea()
        local rect=ffi.new('BossRushPortraitRect[1]')
        assert(system.SystemParametersInfoW(0x30,0,rect,0)~=0,'无法读取桌面工作区')
        return tonumber(rect[0].right-rect[0].left),tonumber(rect[0].bottom-rect[0].top)
    end
end
function D.prepare(s)
    if s.desktopPortrait==nil then return end
    if s.desktopPortrait==true then
        if s.resx>s.resy then
            s.desktopLandscapeWidth,s.desktopLandscapeHeight=s.resx,s.resy
            s.desktopLandscapeWindowed=s.windowed~=false
            s.resx,s.resy=s.resy,s.resx
        end
        s.windowed=true
        if D.workArea then
            local width,height=D.workArea()
            local scale=math.min(1,width*.9/s.resx,height*.9/s.resy)
            s.resx,s.resy=math.max(1,math.floor(s.resx*scale)),math.max(1,math.floor(s.resy*scale))
        end
    elseif s.resy>s.resx then
        s.resx,s.resy=s.desktopLandscapeWidth or s.resy,s.desktopLandscapeHeight or s.resx
        if s.desktopLandscapeWindowed~=nil then s.windowed=s.desktopLandscapeWindowed end
    end
end
function D.apply(s,width,height)
    for _,v in ipairs({setting,cur_setting})do
        v.desktopPortrait=s.desktopPortrait==true
        v.desktopLandscapeWidth,v.desktopLandscapeHeight=s.desktopLandscapeWidth,s.desktopLandscapeHeight
        v.desktopLandscapeWindowed=s.desktopLandscapeWindowed;v.windowed=s.windowed
    end
    if ResetScreen then resize(width,height) end
end
function D.configure(s)
    if not BossRushDesktop then return ChangeVideoMode2(s) end
    local width,height=lstg.MacSetPortrait(s.desktopPortrait==true)
    D.apply(s,width,height)
    return true
end
function D.menuMode()
    if AndroidInput then return AndroidInput.menuMode() end
    if stage and stage.current_stage and stage.current_stage.sequence_continue~=nil then return true end
    return ext and (ext.StageIsMenu() or ext.pause_menu and not ext.pause_menu:IsKilled()) or false
end
function D.pulse(key) D.key=key end
local function expose(name,fn)lstg[name]=fn;_G[name]=fn end
if not BossRushDesktop then
    local last,state=GetLastKey,GetKeyState
    expose('GetLastKey',function()return D.key or last()end)
    expose('GetKeyState',function(key)return D.key~=nil and D.key==key or state(key)end)
end
local mouse,down
function D.beginFrame()
    D.key=nil
    if not mouse then
        mouse=GetMouseState
        expose('GetMouseState',function(button)
            if P.enabled() and D.menuMode() and not (AndroidInput and AndroidInput.preview)then return false end
            return mouse(button)
        end)
    end
    if not P.enabled() or not D.menuMode() or AndroidInput and AndroidInput.preview then down=false;return end
    local pressed=mouse(0)
    local x,y=GetMousePosition();x,y=(x-screen.dx)/screen.scale,(y-screen.dy)/screen.scale
    if pressed and not down then P.touch('desktop-mouse',x,y,'began')
    elseif pressed then P.touch('desktop-mouse',x,y,'moved')
    elseif down then P.touch('desktop-mouse',x,y,'ended')end
    down=pressed;P.dispatch()
end
function D.beginRender()if not BossRushDesktop then P.beginRender()end end
function D.endRender()if not BossRushDesktop then P.coverOutside()end end
return D
end
