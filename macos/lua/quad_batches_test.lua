-- 固定矩形检查Metal跨批次/跨VBO的原始四角提交；不用作品运行时。
local T={}
function T.install()
    ext.Debugging=function()end;AndroidFocus=function()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end;GetFPS=function()return 60 end;lstg.GetFPS=GetFPS
    local file=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(file:read('*a'));file:close()
    cc.Director:getInstance():setAnimationInterval(1/1000)
    local report={run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},finished=false,passed=false}
    local scene=stage.New('QuadBatchesTest');local started,active,complete=false,false,false
    local counts={32,2048,18000,35000};local function save()
        local f=assert(io.open('User/quad-batches.json','wb'));f:write(Serialize(report));f:close()
    end
    function scene:init()
        ext.notUIdraw=true;report.window=lstg.MacWindowState();plus.CreateDirectory('snapshot');active=true
        if request.render_target then CreateRenderTarget('quad:field')end
        if request.view_each then LoadTexture('quad:front','Resources/Original/12/front_0.png')end
        assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2);save()
    end
    function scene:render()
        SetViewMode('ui');RenderClear(Color(255,0,0,0))
        if request.render_target then
            PushRenderTarget('quad:field');RenderClear(Color(255,10,20,150));SetViewMode('world')
            SetImageState('white','',Color(255,30,40,180));RenderRect('white',-192,192,-224,224)
            PopRenderTarget();SetViewMode('world')
            local function point(x,y)local u,v=WorldToScreen(x,y);return{x,y,0,u,v,Color(255,255,255,255)}end
            RenderTexture('quad:field','',point(-192,224),point(192,224),point(192,-224),point(-192,-224))
            SetViewMode('ui')
        end
        local index=math.min(8,math.floor(self.timer/8)+1);local n=counts[(index-1)%4+1];local z=index>4 and .5 or 0
        local tex,u,v,w,h=GetImageTextureRegion('white');u,v=u+w*.5,v+h*.5
        local ox,oy=(screen.width-640)/2,(screen.height-480)/2;local red,green=Color(255,231,53,29),Color(255,37,211,91)
        local function quad(x,y,color)
            if request.view_each then
                SetViewMode('world');local c=Color(0xffffffff)
                RenderTexture('quad:front','',{0,0,0,0,0,c},{1,0,0,1,0,c},{1,1,0,1,1,c},{0,1,0,0,1,c})
                SetViewMode('ui')
            end
            if request.sampler_each then SetTextureSamplerState(tex,'linear+wrap')end
            if request.fresh_color then color=Color(color.a,color.r,color.g,color.b)end
            RenderTexture(tex,'',{x,y,z,u,v,color},{x+12,y,z,u,v,color},{x+12,y+12,z,u,v,color},{x,y+12,z,u,v,color})
        end
        local points={}
        for i=0,31 do local x,y=ox+480+i%8*16,oy+400-math.floor(i/8)*16;quad(x,y,red)
            points[#points+1]={(x+6)*screen.scale+screen.dx,(y+6)*screen.scale+screen.dy}
        end
        for i=33,n do quad(ox+500,oy+200,green)end
        if self.timer%8==4 and not report.records[index]then
            local name='snapshot/quad-batches-'..index..'.png';Snapshot(name)
            report.records[index]={index=index,quads=n,z=z,points=points,path=name};save()
        end
    end
    local frame,render=FrameFunc,RenderFunc
    FrameFunc=function()
        local ok,err=xpcall(function()
            assert(not frame(),'固定四角检查提前退出');local s=stage.current_stage
            if not started and s and s.stage_name=='menu'and s.timer>=90 then started=true;stage.Set('none','QuadBatchesTest')end
            if active and s==scene and s.timer>=64 then assert(#report.records==8);report.finished,report.passed=true,true;save();complete=true end
        end,debug.traceback)
        if not ok then report.error=tostring(err);report.finished=true;save();complete=true end
        return complete
    end
    RenderFunc=function()if complete then return end
        local ok,err=xpcall(render,debug.traceback)
        if not ok then report.error=tostring(err);report.finished=true;save();complete=true end
    end
end
return T
