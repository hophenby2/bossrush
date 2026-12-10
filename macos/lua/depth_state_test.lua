-- 实际Metal遮挡回归：近物先画、远物后画，以及只读深度和关闭深度的顺序。
local Test={}
function Test.install()
    ext.Debugging=function()end;AndroidFocus=function()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local file=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(file:read('*a'));file:close()
    cc.Director:getInstance():setAnimationInterval(1/1000)
    local report={run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},passed=false,finished=false}
    local scene=stage.New('DepthStateTest');local active,started,complete=false,false,false
    local function save()local f=assert(io.open('User/depth-state.json','wb'));f:write(Serialize(report));f:close()end
    function scene:init()
        ext.notUIdraw=true;report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        plus.CreateDirectory('snapshot');active=true;save()
    end
    function scene:render()
        if complete then return end
        local index=math.min(4,math.floor(self.timer/8)+1)
        SetViewMode('ui');RenderClear(Color(255,0,0,0));SetViewMode('world');lstg.ClearZBuffer()
        local x,y=WorldToScreen(0,0)
        SetPerspective(0,0,-600,0,0,0,0,1,0,.52359879,384/448,30,8000)
        local texture,u,v,width,height=GetImageTextureRegion('white');u,v=u+width*.5,v+height*.5
        local function quad(z,color)
            RenderTexture(texture,'',{-128,-128,z,u,v,color},{128,-128,z,u,v,color},{128,128,z,u,v,color},{-128,128,z,u,v,color})
        end
        lstg.SetZBufferEnable(index~=3,index~=2)
        quad(0,Color(255,231,53,29));quad(400,Color(255,37,91,211))
        if index==4 then lstg.SetZBufferEnable(false);quad(600,Color(255,37,211,91))end
        lstg.SetZBufferEnable(false);SetViewMode('ui')
        if self.timer%8==4 and not report.records[index]then
            local path='snapshot/depth-state-'..index..'.png';Snapshot(path);report.records[index]={index=index,path=path,point={x,y}};save()
        end
    end
    local frame,render=FrameFunc,RenderFunc
    FrameFunc=function()
        local ok,error=xpcall(function()
            assert(not frame(),'深度状态回归提前退出');local current=stage.current_stage
            if not started and current and current.stage_name=='menu'and current.timer>=90 then started=true;stage.Set('none','DepthStateTest')end
            if active and current==scene and scene.timer>=32 then assert(#report.records==4);report.passed,report.finished=true,true;complete=true;save()end
        end,debug.traceback)
        if not ok then report.error=tostring(error);report.finished=true;complete=true;save()end
        return complete
    end
    RenderFunc=function()if complete then return end;local ok,error=xpcall(render,debug.traceback);if not ok then report.error=tostring(error);report.finished=true;complete=true;save()end end
end
return Test
