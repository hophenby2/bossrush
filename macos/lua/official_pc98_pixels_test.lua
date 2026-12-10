-- RGBA实际Metal上传、GPU读回、重复更新和资源释放检查。
local T={}
function T.install()
    ext.Debugging=function()end;AndroidFocus=function()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local file=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(file:read('*a'));file:close()
    local Pixels=dofile('mod/GAME/original/pc98/pixels.lua');local ffi=require('ffi')
    local report={run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},finished=false,passed=false,
        scope='独立纹理的实际Metal RGBA上传、绘制、原纹理GPU读回与资源释放；不含TH04完整会话。'}
    local scene=stage.New('OfficialPC98PixelsTest');local active,started,complete=false,false,false
    local current,texture,index,age=nil,nil,0,0
    local plans={{3,2},{640,400},{640,400},{17,19},{640,400}}
    local function save()local out=assert(io.open('User/official-pc98-pixels.json','wb'));out:write(Serialize(report));out:close()end
    function scene:init()
        ext.notUIdraw=true;report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        cc.Director:getInstance():setAnimationInterval(1/1000);plus.CreateDirectory('snapshot');active=true;save()
    end
    function scene:frame()
        if not active or complete then return end
        if age==0 then
            index=index+1
            if index>#plans then
                report.passed,report.finished,complete=true,true,true;save();return
            end
            local width,height=unpack(plans[index]);local bytes=ffi.new('uint8_t[?]',width*height*4)
            for y=0,height-1 do for x=0,width-1 do local at=(y*width+x)*4;bytes[at],bytes[at+1],bytes[at+2],bytes[at+3]=(x*13+index*29)%256,(y*17+index*31)%256,(x+y*3+index*23)%256,255 end end
            local raw=ffi.string(bytes,width*height*4);current={index=index,width=width,height=height,expected='snapshot/pc98-pixels-'..index..'.rgba',actual='snapshot/pc98-pixels-'..index..'.png'}
            local f=assert(io.open(current.expected,'wb'));f:write(raw);f:close()
            if texture and texture.width==width and texture.height==height then Pixels.update(texture,raw);current.reused=true
            else if texture then Pixels.stop(texture)end;texture=Pixels.new('pc98:pixel-probe',width,height,raw);current.reused=false end
        end
        age=age+1
        if age==6 then
            local image=assert(texture.texture:getTexture():newImage(false),'Metal纹理读回失败')
            assert(image:saveToFile(AndroidPlatform.resolve(current.actual)),'Metal读回保存失败')
            current.renders=current.renders or 0;assert(current.renders>0,'上传未经过绘制');report.records[#report.records+1]=current;save();age=0
        end
    end
    function scene:render()
        if not active or complete or not texture then return end
        SetViewMode('ui');RenderClear(Color(255,0,0,0));Pixels.draw(texture,screen.width/2,screen.height/2)
        current.renders=(current.renders or 0)+1
    end
    local frame,render=FrameFunc,RenderFunc
    local function fail(error)report.error=tostring(error);report.finished=true;complete=true;save()end
    FrameFunc=function()
        local ok,error=xpcall(function()
            if complete then return end;assert(not frame(),'PC-98像素诊断提前退出');local s=stage.current_stage
            if not started and s and s.stage_name=='menu'and s.timer>=90 then started=true;stage.Set('none','OfficialPC98PixelsTest')end
        end,debug.traceback)
        if not ok then fail(error)end
        if complete and texture then Pixels.stop(texture);texture=nil;assert(not CheckRes('tex','pc98:pixel-probe'))end
        return complete
    end
    RenderFunc=function()if not complete then local ok,error=xpcall(render,debug.traceback);if not ok then fail(error)end end end
end
return T
