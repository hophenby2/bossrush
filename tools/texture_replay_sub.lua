for key,value in pairs(lstg) do _G[key]=value end
local R=dofile('common.lua');local done=false
function GameInit()
    local ok,message=xpcall(function()
        assert(ChangeVideoMode(960,540,true,false));SetResourceStatus('global')
        R.begin=R.now();R.load(function(row) LoadTexture(row[1],row[2],false) end)
        CreateRenderTarget('readback',32,32,false)
    end,debug.traceback)
    if not ok then R.save(false,message);done=true end
end
function FrameFunc() return done end
function RenderFunc()
    if done then return end
    local ok,message=xpcall(function()
        BeginScene();PushRenderTarget('readback');SetViewport(0,32,0,32);SetScissorRect(0,32,0,32);SetOrtho(0,32,0,32);SetFog();SetImageScale(1);RenderClear(Color(255,0,0,0))
        local c=Color(255,255,255,255)
        for i,row in ipairs(R.data.requests) do
            local x,y=(i-1)%32,math.floor((i-1)/32)%32
            local w,h=GetTextureSize(row[1]);local u,v=math.floor(w/2),math.floor(h/2)
            RenderTexture(row[1],'',{x,y+1,.5,u,v,c},{x+1,y+1,.5,u+1,v,c},{x+1,y,.5,u+1,v+1,c},{x,y,.5,u,v+1,c})
        end
        PopRenderTarget();EndScene();SaveTexture('readback',R.data.capture)
        R.result.ready_ms=R.now()-R.begin
    end,debug.traceback)
    R.save(ok,message);done=true
end
function GameExit() end
