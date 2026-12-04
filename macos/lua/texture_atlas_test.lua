-- 同一原生客户端重复释放/重载相同精灵，测实际解码与GPU上传；画面用于逐像素对照。
local T={}
function T.install()
    local frame,render=FrameFunc,RenderFunc
    local paths,images,textures,animations={},{},{},{}
    local report={runs={},atlas=next(AndroidPlatform.atlases or {})~=nil}
    local age,round,ready,captured=0,0,false,false
    ext.Debugging=function()end;AndroidFocus=function()end
    for _,entry in ipairs(AndroidPlatform.enumerate('Resources/native_players/source','png'))do paths[#paths+1]=entry[1]end
    table.sort(paths)
    local function cleanup()
        for _,name in ipairs(animations)do RemoveResource('stage',3,name)end
        for _,row in ipairs(images)do RemoveResource('stage',2,row.img)end
        for _,name in ipairs(textures)do RemoveResource('stage',1,name)end
        images,textures,animations={},{},{}
        collectgarbage('collect')
    end
    local function load()
        local before=GetResourceStatus();SetResourceStatus('stage')
        local start=lstg.AndroidClock();local physical={};local bytes=0
        for i,path in ipairs(paths)do
            local name='@bench:tex:'..i;LoadTexture(name,path)
            local w,h=GetTextureSize(name);local img='@bench:img:'..i
            LoadImage(img,name,0,0,w,h,3,4,true);SetImageCenter(img,w*.2,h*.7)
            textures[#textures+1]=name;images[#images+1]={img=img,tex=name,w=w,h=h}
            local native=FindResTexture(name):getTexture()
            if not physical[native]then
                physical[native]=true;bytes=bytes+native:getPixelsWide()*native:getPixelsHigh()*4
            end
            if i<=16 then
                local ani='@bench:ani:'..i
                LoadAnimation(ani,name,0,0,w/2,h/2,2,2,3,1,2,true);animations[#animations+1]=ani
            end
        end
        local ms=(lstg.AndroidClock()-start)*1000;local count=0
        for _ in pairs(physical)do count=count+1 end
        report.runs[#report.runs+1]={ms=ms,logical=#paths,physical=count,rgba_bytes=bytes}
        SetResourceStatus(before)
    end
    function FrameFunc()
        if ready and age>=10 and age<=30 then
            local current=report.runs[#report.runs]
            current.draw_samples=current.draw_samples or {}
            current.vertex_samples=current.vertex_samples or {}
            local draws,vertices=lstg.AndroidDrawCounts()
            current.draw_samples[#current.draw_samples+1]=draws
            current.vertex_samples[#current.vertex_samples+1]=vertices
        end
        local done=frame()
        if stage.current_stage.stage_name~='menu' or stage.current_stage.timer<60 then return done end
        age=age+1
        if age==1 then round=round+1;cleanup();load();ready=true end
        if age==35 then
            if round<3 then age=0
            else
                assert(captured,'未保存精灵/动画/纹理绘制对照')
                report.passed=true
                local f=assert(io.open('User/texture-atlas.json','wb'));f:write(Serialize(report));f:close()
                cleanup();return true
            end
        end
        return done
    end
    function RenderFunc()
        if not ready then return render() end
        BeginScene()
        SetViewMode('ui');RenderClear(Color(255,12,18,24))
        for i=1,math.min(96,#images)do
            local row=images[i];local x,y=30+(i-1)%16*58,500-math.floor((i-1)/16)*68
            local size=38/math.max(row.w,row.h)
            SetImageState(row.img,'',Color(255,255,255,255))
            Render(row.img,x,y,(i%4)*37,i%3==0 and -size or size,size)
        end
        for i=1,math.min(16,#images)do
            local row=images[i];local x=20+(i-1)*58;local y=55;local c=Color(255,255,255,255)
            RenderTexture(row.tex,'',{x,y,.5,0,0,c},{x+25,y,.5,row.w,0,c},
                {x+25,y-25,.5,row.w,row.h,c},{x,y-25,.5,0,row.h,c})
            RenderAnimation(animations[i],6,x+20,y-35,0,25/row.w,25/row.h)
        end
        EndScene()
        if age==15 and round==1 then
            plus.CreateDirectory('snapshot');Snapshot('snapshot/texture-atlas.png');captured=true
        end
    end
end
return T
