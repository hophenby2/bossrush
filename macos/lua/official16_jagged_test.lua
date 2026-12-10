-- 蓝/灰折线的真实ANM托管、unsafe RNG、LINE_STRIP和回收诊断。
local Test={}
function Test.install()
    ext.Debugging=function()end;AndroidFocus=function()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local file=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(file:read('*a'));file:close()
    local A=dofile('mod/GAME/original/16/anm_manager.lua');local E=dofile('mod/GAME/original/16/effects.lua');local R=dofile('mod/GAME/original/16/random.lua')
    local S=dofile('mod/GAME/original/16/anm_sprite.lua');local State=dofile('mod/GAME/original/16/render_state.lua')
    cc.Director:getInstance():setAnimationInterval(1/1000)
    local report={diagnostic=true,run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},frames=0,renders=0,passed=false,finished=false,
        scope='原始蓝/灰折线的ANM/工厂、unsafe RNG、三倍率、LINE_STRIP逐点RGBA及回收的实际Metal诊断；不含Bomb、完整关卡或D3D/Metal线段覆盖逐像素一致性。'}
    local scene=stage.New('Official16JaggedTest');local active,started,complete=false,false,false;local manager,effects,current,scale,context
    local function save()local output=assert(io.open('User/official16-jagged.json','wb'));output:write(Serialize(report));output:close()end
    local function draw(v)assert(S.draw(v,context),'TH16折线出现未绑定绘制模式')end
    local function begin(index)
        current={index=index,kind=index<3 and 2 or 3,scale=({.5,1,1.5})[index%3+1],frames=0,renders=0,line_submissions=0,created=3}
        scale=current.scale;local safe,unsafe=R.new(12345),R.new(456)
        local host={safe_random=safe,unsafe_random=unsafe,scale=function()return scale end,draw=draw,camera_delta=function()return{0,0,0}end,
            on_tick=function(v,s)return E.tick(effects,v,s)end,on_destroy=function(v)return E.destroy(effects,v)end,on_interrupt=function(v,n)return E.interrupt(effects,v,n,scale)end}
        manager=A.new(host);effects=E.new(manager,safe,nil,unsafe,host.scale)
        for n=1,3 do E.create(effects,current.kind,{current.kind==2 and(-160+(n-2)*32)or(n-2)*48,current.kind==2 and 80 or 224,0},true)end
        save()
    end
    function scene:init()
        ext.notUIdraw=true;report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        local ox,oy=(screen.width-640)/2,(screen.height-480)/2;local w=lstg.world;w.scrl,w.scrr,w.scrb,w.scrt=ox+128,ox+512,oy+16,oy+464
        plus.CreateDirectory('snapshot');LoadTexture('official16:line:white','Resources/th43/effect/white.png')
        context={screen_scale=1,game_origin={320,16},hud_origin={320,16},camera_offset={0,0},viewport={128,16,384,448},pixel_center=.5,
            to_engine=function(x,y,z)return x-320,240-y,z end,blend=State.blend,
            primitive_texture=function()current.line_submissions=current.line_submissions+1;return'official16:line:white'end}
        begin(0);active=true
    end
    function scene:frame()
        if not active or complete then return end
        current.frames=current.frames+1;report.frames=report.frames+1;E.update(effects);A.update(manager,false,false);A.update(manager,true,false)
        if current.frames>=160 then
            assert(manager.owned==0 and current.line_submissions>0 and current.renders>0 and current.screenshot,'TH16折线未实际绘制或回收')
            for n=0,1023 do assert(effects.ids[n]==0,'TH16折线跟踪槽未回收')end
            current.remaining=manager.owned;report.records[#report.records+1]=current;save()
            if current.index==5 then complete=true;report.passed,report.finished=true,true;save()else begin(current.index+1)end
        end
    end
    function scene:render()
        if not active or complete then return end
        SetViewMode('ui');RenderClear(Color(255,0,0,0));SetViewMode('world');SetImageState('white','',Color(255,12,16,24));RenderRect('white',-192,192,-224,224)
        A.draw(manager,0,42);current.renders=current.renders+1;report.renders=report.renders+1
        if current.frames>=24 and not current.screenshot then
            local name=string.format('snapshot/th16-jagged-%d.png',current.index);Snapshot(name);current.screenshot=name
            local left,top=WorldToScreen(-192,224);local right,bottom=WorldToScreen(192,-224);current.viewport={left,top,right,bottom};save()
        end
    end
    local frame,render=FrameFunc,RenderFunc
    local function fail(error)report.error=tostring(error);report.finished=true;complete=true;save()end
    FrameFunc=function()
        for _=1,4 do
            if complete then return true end
            local ok,error=xpcall(function()assert(not frame(),'TH16折线诊断提前退出');local s=stage.current_stage;if not started and s and s.stage_name=='menu'and s.timer>=90 then started=true;stage.Set('none','Official16JaggedTest')end end,debug.traceback)
            if not ok then fail(error);return true end
        end;return complete
    end
    RenderFunc=function()if not complete then local ok,error=xpcall(render,debug.traceback);if not ok then fail(error)end end end
end
return Test
