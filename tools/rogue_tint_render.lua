-- 独立Windows引擎的实际后处理像素检查，输入包含透明、半透明、彩色与实心区域。
for key,value in pairs(lstg)do _G[key]=value end
local done,phase=false,0
local function result(ok,message)
    local f=assert(io.open('result.json','wb'));f:write(cjson.encode({ok=ok,error=message}));f:close();done=true
end
function GameInit()
    local ok,message=xpcall(function()
        assert(ChangeVideoMode(640,480,true,false))
        SetResourceStatus('global')
        LoadTexture('pixel','pixel.png');LoadImage('pixel','pixel',0,0,1,1)
        CreateRenderTarget('ink');LoadFX('affix','rogue_affixes.hlsl')
    end,debug.traceback)
    if not ok then result(false,message)end
end
function FrameFunc()return done end
local function view()
    SetViewport(0,640,0,480);SetScissorRect(0,640,0,480);SetOrtho(0,640,0,480);SetFog();SetImageScale(1)
end
function RenderFunc()
    if done then return end
    local ok,message=xpcall(function()
        BeginScene();view()
        PushRenderTarget('ink');view();RenderClear(Color(0,0,0,0))
        SetImageState('pixel','',Color(255,255,255,255));RenderRect('pixel',0,64,0,480)
        SetImageState('pixel','',Color(128,255,255,255));RenderRect('pixel',64,128,0,480)
        SetImageState('pixel','',Color(255,32,64,128));RenderRect('pixel',128,192,0,480)
        PopRenderTarget();view();RenderClear(Color(255,40,80,120))
        PostEffect('affix','ink',6,'',{{0,0,0,0},{2,phase,0,0}},{})
        EndScene();Snapshot(phase==0 and 'black-result.png' or 'white-result.png')
    end,debug.traceback)
    if not ok then result(false,message);return end
    phase=phase+1
    if phase==2 then result(true)end
end
function GameExit()end
