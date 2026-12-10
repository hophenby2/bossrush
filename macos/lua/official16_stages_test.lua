-- 七面STD、原始ANM与三维透视/顶点雾的实际Metal组件诊断。
local Test={}
function Test.install()
    ext.Debugging=function()end;AndroidFocus=function()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local file=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(file:read('*a'));file:close()
    local A=dofile('mod/GAME/original/16/anm_manager.lua')
    local VM=dofile('mod/GAME/original/16/anm_vm.lua')
    local Stage=dofile('mod/GAME/original/16/stage.lua')
    local Draw=dofile('mod/GAME/original/16/stage_render.lua')
    local Sprite=dofile('mod/GAME/original/16/anm_sprite.lua')
    local Generated=dofile('mod/GAME/original/16/anm_generated.lua')
    local State=dofile('mod/GAME/original/16/render_state.lua')
    local Random=dofile('mod/GAME/original/16/random.lua')
    local bit=require('bit')
    cc.Director:getInstance():setAnimationInterval(1/1000)
    local report={diagnostic=true,run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},frames=0,renders=0,passed=false,finished=false,
        scope='TH16七面各3600帧STD与原始ANM、实例裁剪、三维透视/锚点/纹理/线性顶点雾的实际无头Metal诊断；无ECL、自机、声音、STD信号、转场与屏幕采样扭曲，托管节点统一在背景之后绘制，不含完整原作绘制顺序或整游戏验收。'}
    local scene=stage.New('Official16StagesTest');local active,started,complete=false,false,false
    local manager,background,context,current,textures
    local function save()
        local output=assert(io.open('User/official16-stages.json','wb'));output:write(Serialize(report));output:close()
    end
    local function draw(v)assert(Sprite.draw(v,context),'TH16场景诊断遇到未接入绘制模式：'..bit.band(bit.rshift(v.flags_lo,25),31))end
    local function begin(chapter)
        local safe,unsafe=Random.new(12345),Random.new(456)
        manager=A.new{safe_random=safe,unsafe_random=unsafe,scale=function()return 1 end,draw=draw,
            camera_delta=function()return background and background.position_delta or{0,0,0}end,
            camera_variable=function(id)return Stage.camera_variable(assert(background),id)end,
            allocate_vertices=Generated.allocate,update_vertices=function(v)Generated.update(v,context)end}
        current={chapter=chapter,frames=0,renders=0,quads=0,culled=0,sprite_submissions=0,screenshots={},modes={},mesh_requests=0}
        background=Stage.new(string.format('st%02d',chapter),{animations=manager,scale=function()return 1 end,unsafe_random=unsafe,spell_active=function()return false end,
            mesh_context={origin={320,16},width=640,height=480},mesh_create=function()current.mesh_requests=current.mesh_requests+1 end,release_mesh=function()end})
        save()
    end
    function scene:init()
        ext.notUIdraw=true;report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        local ox,oy=(screen.width-640)/2,(screen.height-480)/2;local w=lstg.world
        w.scrl,w.scrr,w.scrb,w.scrt=ox+128,ox+512,oy+16,oy+464
        plus.CreateDirectory('snapshot');textures={}
        context={screen_scale=1,game_origin={320,16},hud_origin={320,16},camera_offset={0,0},viewport={128,16,384,448},stage_viewport={116,4,408,472,0,1},arcade_origin={128,16},pixel_center=lstg.AndroidRenderSprite and .5 or 0,
            to_engine=function(x,y,z)return x-320,240-y,z end,
            texture=function(v)
                current.sprite_submissions=current.sprite_submissions+1;current.modes[tostring(bit.band(bit.rshift(v.flags_lo,25),31))]=true
                local data=v.data;local s=assert(data.sprites[v.sprite_id]);local key='official16stage:'..data.archive..':'..s[1]
                if not textures[key]then LoadTexture(key,'Resources/Original/16/'..data.archive..'_'..s[1]..'.png');textures[key]=true end
                local width,height=GetTextureSize(key);return key,width,height
            end,
            sampler=State.sampler,
            blend=State.blend,
            begin_3d=function(camera,write)
                local v=camera.viewport;local left,top=WorldToScreen(v[1]-320,240-v[2]);local right,bottom=WorldToScreen(v[1]+v[3]-320,240-v[2]-v[4])
                SetViewport(left,right,bottom,top);local eye,at,up=camera.eye,camera.at,camera.up
                SetPerspective(eye[1],eye[2],eye[3],at[1],at[2],at[3],up[1],up[2],up[3],camera.fov,v[3]/v[4],30,8000)
                assert(lstg.SetZBufferEnable)(true,write)
            end,
            end_3d=function()lstg.SetZBufferEnable(false);SetViewMode('world')end}
        begin(1);active=true
    end
    function scene:frame()
        if not active or complete then return end
        current.frames=current.frames+1;report.frames=report.frames+1
        Stage.update(background);A.update(manager,false,false);A.update(manager,true,false)
        if current.frames>=3604 then
            assert(current.quads>0 and current.renders>0 and current.sprite_submissions>0,'TH16场景没有实际提交')
            assert(not request.capture or#current.screenshots==4,'TH16场景四个时间点截图缺失')
            Stage.stop(background);A.stop(manager);current.remaining_animations=manager.owned;assert(manager.owned==0)
            report.records[#report.records+1]=current;save()
            if current.chapter==7 then complete=true;report.passed,report.finished=true,true;save()else begin(current.chapter+1)end
        end
    end
    function scene:render()
        if not active or complete then return end
        SetViewMode('ui');RenderClear(Color(255,0,0,0));SetViewMode('world');lstg.ClearZBuffer()
        local sky=background.sky;SetImageState('white','',Color(255,sky[5]%256,sky[4]%256,sky[3]%256));RenderRect('white',-192,192,-224,224)
        for layer=0,11 do local result=Draw.layer(background,layer,context);current.quads=current.quads+result.quads;current.culled=current.culled+result.culled end
        A.draw(manager,0,42);current.renders=current.renders+1;report.renders=report.renders+1
        if request.capture then
            for index,frame in ipairs({48,600,1800,3600})do
                if current.frames>=frame and not current.screenshots[index]then
                    local left,top=WorldToScreen(-192,224);local right,bottom=WorldToScreen(192,-224)
                    local name=string.format('snapshot/th16-stage-%02d-%04d.png',current.chapter,frame);Snapshot(name)
                    current.screenshots[index]={path=name,frame=current.frames,viewport={left,top,right,bottom},camera_position=background.camera_position};save()
                end
            end
        end
    end
    local frame,render=FrameFunc,RenderFunc
    local function fail(error)report.error=tostring(error);report.finished=true;complete=true;save()end
    FrameFunc=function()
        for _=1,request.steps_per_draw or 4 do
            if complete then return true end
            local ok,error=xpcall(function()
                assert(not frame(),'TH16场景诊断提前退出');local current_stage=stage.current_stage
                if not started and current_stage and current_stage.stage_name=='menu'and current_stage.timer>=90 then started=true;stage.Set('none','Official16StagesTest')end
            end,debug.traceback)
            if not ok then fail(error);return true end
        end
        return complete
    end
    RenderFunc=function()if not complete then local ok,error=xpcall(render,debug.traceback);if not ok then fail(error)end end end
end
return Test
