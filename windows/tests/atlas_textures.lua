for key,value in pairs(lstg) do _G[key]=value end
local done=false
local function result(ok,message)
    local file=assert(io.open('result.json','wb'));file:write(cjson.encode({ok=ok,error=message}));file:close();done=true
end
function GameInit()
    local ok,message=xpcall(function()
        assert(ChangeVideoMode(640,480,true,false))
        SetResourceStatus('global')
        WindowsArchive={resolve=function(p)return p:gsub('\\','/')end}
        local nativeLoad=lstg.LoadTexture
        dofile('atlas_textures.lua')
        LoadTexture('a','A.png');LoadTexture('b','b.png')
        assert(GetTextureSize('a')==16)
        local w,h=GetTextureSize('b');assert(w==8 and h==16)
        assert(not lstg.CreateSourceTextureAlias('a','@atlas:page.png'),'重复加载不重复建立别名')
        nativeLoad('raw_a','a.png');nativeLoad('raw_b','b.png')
        for _,name in ipairs({'a','b','raw_a','raw_b'}) do SetTextureSamplerState(name,'point+clamp') end
        LoadImage('a_image','a',0,0,16,8);LoadImage('raw_image','raw_a',0,0,16,8)
        LoadImage('b_image','b',0,0,8,16);LoadImage('raw_b_image','raw_b',0,0,8,16)
        LoadAnimation('a_ani','a',0,0,8,8,2,1,1);LoadAnimation('raw_ani','raw_a',0,0,8,8,2,1,1)
        SetResourceStatus('stage');LoadTexture('stage_a','a.png')
        assert(CheckRes(1,'stage_a')=='stage')
        ResetPool();local sw,sh=GetTextureSize('stage_a');assert(sw==16 and sh==8,'对象池重置不能清除保留的纹理元数据')
        RemoveResource('stage');assert(not CheckRes(1,'stage_a'))
        SetResourceStatus('global');RemoveResource('global',1,'a')
        assert(CheckRes(1,'b') and CheckRes(1,'@atlas:page.png'))
        LoadTexture('a','a.png')
    end,debug.traceback)
    if not ok then result(false,message) end
end
function FrameFunc() return done end
function RenderFunc()
    if done then return end
    local ok,message=xpcall(function()
        BeginScene();SetViewport(0,640,0,480);SetScissorRect(0,640,0,480);SetOrtho(0,640,0,480);SetFog();SetImageScale(1);RenderClear(Color(255,11,27,39))
        Render('a_image',96,400,0,8);Render('raw_image',416,400,0,8)
        Render('b_image',64,160,0,4);Render('raw_b_image',384,160,0,4)
        for i=0,1 do RenderAnimation('a_ani',i,64+i*96,280,0,8);RenderAnimation('raw_ani',i,384+i*96,280,0,8) end
        for i,texture in ipairs({'a','raw_a'}) do
            local x=(i-1)*320;local c=Color(255,255,255,255)
            RenderTexture(texture,'',{x+16,128,.5,0,0,c},{x+144,128,.5,16,0,c},{x+144,64,.5,16,8,c},{x+16,64,.5,0,8,c})
        end
        EndScene();Snapshot('comparison.png')
    end,debug.traceback)
    result(ok,message)
end
function GameExit() end
