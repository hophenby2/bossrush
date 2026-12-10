-- 原始十种混合运算的固定像素；透明源另测，MIN/MAX不能退化为ADD。
local Test={}
function Test.install()
    ext.Debugging=function()end;AndroidFocus=function()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local f=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(f:read('*a'));f:close()
    local State=dofile('mod/GAME/original/16/render_state.lua')
    cc.Director:getInstance():setAnimationInterval(1/1000)
    local report={run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},passed=false,finished=false}
    local scene=stage.New('BlendStateTest');local active,started,complete=false,false,false
    local function save()local output=assert(io.open('User/blend-state.json','wb'));output:write(Serialize(report));output:close()end
    function scene:init()
        ext.notUIdraw=true;report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        plus.CreateDirectory('snapshot');active=true;save()
    end
    function scene:render()
        if complete then return end
        SetViewMode('ui');RenderClear(Color(255,0,0,0));SetViewMode('world');lstg.SetZBufferEnable(false)
        local texture,u,v,width,height=GetImageTextureRegion('white');u,v=u+width*.5,v+height*.5
        local function quad(x,y,color,mode)
            RenderTexture(texture,State.blend(mode),{x-26,y-26,.5,u,v,color},{x+26,y-26,.5,u,v,color},
                {x+26,y+26,.5,u,v,color},{x-26,y+26,.5,u,v,color})
        end
        for index=0,19 do
            local mode=index%10;local alpha=index<10 and 48 or 192;local x,y=-152+(index%5)*76,170-math.floor(index/5)*100
            quad(x,y,Color(96,130,70,190),3);quad(x,y,Color(alpha,40,220,100),mode)
            local px,py=WorldToScreen(x,y);report.records[index+1]={mode=mode,alpha=alpha,point={px,py}}
        end
        if self.timer>=8 then report.path='snapshot/blend-state.png';Snapshot(report.path);report.passed,report.finished=true,true;complete=true;save()end
    end
    local frame,render=FrameFunc,RenderFunc
    local function fail(error)report.error=tostring(error);report.finished=true;complete=true;save()end
    FrameFunc=function()
        if complete then return true end
        local ok,error=xpcall(function()assert(not frame(),'混合运算检查提前退出');local s=stage.current_stage;if not started and s and s.stage_name=='menu'and s.timer>=90 then started=true;stage.Set('none','BlendStateTest')end end,debug.traceback)
        if not ok then fail(error)end;return complete
    end
    RenderFunc=function()if not complete then local ok,error=xpcall(render,debug.traceback);if not ok then fail(error)end end end
end
return Test
