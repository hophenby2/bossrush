-- 独立Windows背景/天空像素夹具；不载入或写入玩家存档。
for k,v in pairs(lstg)do _G[k]=v end
dofile('THlib/lib/Lresources.lua')
local done,phase=false,0
local B
local cases={{'1',0},{'2',1800},{'3',1800},{'3',12500},{'4',0},{'4',16000},
    {'5',0},{'5',11500},{'6',0},{'6',6000},{'6',8200},{'6',8600},{'6',12000},{'EXA',0},{'EXA',22000}}
screen={width=768,height=896}
lstg.tmpvar={};lstg.view3d={};lstg.world={l=-192,r=192,b=-224,t=224}
GROUP={GHOST=0};LAYER={BG=-700};setting={displayBG=true}
background={DelBG=function()local o=lstg.tmpvar.bg;if o then o.class.del(o);o.valid=false end end}
function Class(_,methods)return methods end
function IsValid(o)return type(o)=='table'and o.valid end
function New(cls,...)local o={valid=true,class=cls};cls.init(o,...);return o end
function Set3D(k,a,b,c)
    if k=='fovy'then lstg.view3d[k]=a
    else lstg.view3d[k]={a,b,c}end
end
function SetViewMode(mode)
    lstg.viewmode=mode;SetViewport(0,768,0,896);SetScissorRect(0,768,0,896)
    if mode=='3d'then
        local d=lstg.view3d
        SetPerspective(unpack({d.eye[1],d.eye[2],d.eye[3],d.at[1],d.at[2],d.at[3],d.up[1],d.up[2],d.up[3],d.fovy,384/448,d.z[1],d.z[2]}))
        SetFog(unpack(d.fog))
    elseif mode=='ui'then SetOrtho(0,768,0,896);SetFog();SetZBufferEnable(0)
    else SetOrtho(-192,192,-224,224);SetFog();SetZBufferEnable(0)end
    SetImageScale(1)
end
local function result(ok,err)
    local f=assert(io.open('result.json','w'));f:write(cjson.encode({ok=ok,error=err,frames=phase}));f:close();done=true
end
local texture=function(o,key)
    local id='skytest/'..key
    if not CheckRes('tex',id)then LoadTexture(id,'Resources/th38/background/unity/'..key);SetTextureSamplerState(id,'linear+wrap')end
    return id,GetTextureSize(id)
end
function GameInit()
    local ok,err=xpcall(function()
        assert(ChangeVideoMode(768,896,true,false));SetResourceStatus('global')
        LoadTexture('white','white.png');LoadImage('white','white',0,0,1,1)
        CreateRenderTarget('native_capture')
        B=dofile('mod/GAME/th38/background.lua')
    end,debug.traceback);if not ok then result(false,err)end
end
function FrameFunc()return done end
function RenderFunc()
    if done then return end
    local ok,err=xpcall(function()
        BeginScene();PushRenderTarget('native_capture');SetViewMode('world');RenderClear(Color(255,0,0,0))
        if phase==0 then
            local data=dofile('mod/GAME/th38/scenes/environment.lua')['6']
            local cloud
            for _,n in pairs(data.nodes)do if n.sprite and n.sprite.cloud then cloud=n.sprite.cloud;break end end
            local sky=dofile('mod/GAME/th38/sky.lua')
            local d={name='SKY2',sprite={cloudMaterial=assert(cloud)}}
            local o={key='pixel',resources={},data={nodes={d}},clock=120,story=120}
            local nodes={{active=true,data=d}}
            sky.render(o,nodes,texture)
            SetViewMode('ui');SetImageState('white','',255,255,255,255)
            local out=nodes[1].skyTexture
            local w,h=lstg.GetTextureSize(out)
            RenderTexture(out,'',{0,896,.5,0,0,Color(255,255,255,255)},{768,896,.5,w,0,Color(255,255,255,255)},
                {768,0,.5,w,h,Color(255,255,255,255)},{0,0,.5,0,h,Color(255,255,255,255)})
        elseif phase<=2 then
            Set3D('eye',0,0,0);Set3D('at',0,0,1);Set3D('up',0,1,0)
            Set3D('z',.1,100);Set3D('fovy',math.pi/2);Set3D('fog',0,0,Color(255,0,0,0));SetViewMode('3d')
            ClearZBuffer();SetZBufferEnable(0)
            local mesh=lstg.CreateSourceModelMesh('white',{-20,20,0,0,0,20,20,0,1,0,20,-20,0,1,1,-20,20,0,0,0,20,-20,0,1,1,-20,-20,0,0,1})
            local fog={0,20,0,0,1,0,0,0}
            if phase==1 then fog[9]=2 end
            lstg.RenderSourceModelMeshes({{mesh,{1,0,0,0,1,0,0,0,1,0,0,10},Color(255,255,0,0),{1,1,0,0},3,0,false,0,fog}})
        else
            local case=cases[phase-2]
            local o=B.show(case[1],'',case[2],true)
            o.clock,o.story=case[2],case[2];B.story(case[2]);o.class.render(o)
        end
        PopRenderTarget('native_capture');EndScene()
        SaveTexture('native_capture',phase==0 and 'sky-pixels.jpg' or phase<=2 and ('fog-'..phase..'.jpg')
            or ('scene-'..cases[phase-2][1]..'-'..cases[phase-2][2]..'.jpg'))
    end,debug.traceback)
    if not ok then result(false,err);return end
    phase=phase+1;if phase>#cases+2 then result(true)end
end
function GameExit()end
