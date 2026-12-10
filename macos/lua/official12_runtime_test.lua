-- TH12同一会话运行时的真实Metal/音频联调；不把缺少HUD/动态字的诊断标成完整验收。
local T={}
function T.install()
    ext.Debugging=function()end;AndroidFocus=function()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local E=dofile('mod/GAME/original/12/engine.lua')
    local F=dofile('mod/GAME/original/12/practice.lua')
    local Names=dofile('mod/GAME/original/12/name_text.lua')
    local Hud=dofile('mod/GAME/original/12/hud.lua')
    local f=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local request=DeSerialize(f:read('*a'));f:close()
    local case=assert(F.by_id[assert(request.case_id)],'TH12原生诊断条目不存在')
    if request.fast then cc.Director:getInstance():setAnimationInterval(1/1000)end
    local report={diagnostic=true,run_id=request.run_id,source_fingerprint=request.source_fingerprint,case_id=case.id,
        scope='真实会话与Metal绘制、双声道声音；原作文字布局与项目日文字体；边框/存量/结果动画/常驻数字已接入，符卡奖金/倒计时/UFO等叠层仍有记录边界；非完整游戏验收',
        events={},frames=0,renders=0,passed=false,mode=request.mode or 'timeout',machine=request.machine or 0}
    local owner,started,returning,complete,initial,hud
    local scene=stage.New('Official12RuntimeTest')
    local function save()
        local file=assert(io.open('User/official12-runtime.json','wb'));file:write(Serialize(report));file:close()
    end
    function scene:init()
        if request.interpreter then jit.off();jit.flush();report.interpreter=true end
        lstg.var.is_practice,lstg.var.cheat=true,true;lstg.var.score=0;ext.notUIdraw=true
        ui.ResourceLoading.state=nil;ui.ResourceLoading.beforeFrame=function()return false end;ui.ResourceLoading.afterFrame=function()end
        report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        if request.probe_atlas_gc then
            local probe=LoadTexture('official12:atlas-gc','Resources/Original/12/front_0.png')
            local w,h=GetTextureSize('official12:atlas-gc');probe=nil;collectgarbage('collect')
            local after_w,after_h=GetTextureSize('official12:atlas-gc')
            report.atlas_gc={before={w,h},after={after_w,after_h}};save()
            assert(w==after_w and h==after_h,'图集别名的尺寸在Lua回收后改变')
            RemoveResource(GetResourceStatus(),'tex','official12:atlas-gc')
        end
        owner=E.create(case.chapter,report.machine,{difficulty=case.difficulty,power=400,lives=8,bombs=8,seed=12345,manual=true},{
            event=function(name,_,m,...)
                report.events[name]=(report.events[name]or 0)+1
                if hud then return Hud.event(hud,name,...)end
                return true
            end,
            format_name=Names.format,
            draw_hud=function()Hud.draw(hud);report.hud_base_draws=(report.hud_base_draws or 0)+1 end,
            draw_text=function(_,_,pass)Hud.draw_text(hud,pass)end,
            draw_overlay=function()Hud.draw_overlay(hud)end,
            stop=function()if hud then Hud.stop(hud)end end})
        local m=owner.runtime;hud=Hud.new(m);m.controller.cheat=true;E.start(owner,case.entry,{x=0,y=128,z=0,life=1000})
        F.prepare(m,case,function()E.step(owner,{})end);initial=m.frames
        E.music(owner,case.kind~='road');save()
    end
    function scene:render()SetViewMode('ui');RenderClear(Color(255,0,0,0))end
    local frame,render=FrameFunc,RenderFunc
    local function logic()
        if complete then return true end
        local ok,err=xpcall(function()
            assert(not frame(),'TH12原生联调提前退出')
            local current=stage.current_stage
            if not started and current and current.stage_name=='menu'and current.timer>=90 then started=true;stage.Set('none','Official12RuntimeTest')end
            if owner and IsValid(owner)and not returning then
                local m=owner.runtime;local p=m.controller.player
                local input={shoot=report.mode=='defeat',spell=request.bomb_at==m.frames-initial}
                if input.shoot then local boss=m.scene.boss_slots[0]
                    if boss then local dx=boss.world.position[1]-p.x;input.left,input.right,input.slow=dx< -1,dx>1,math.abs(dx)<8 end
                end
                E.step(owner,input)
                if m.controller.special_active then report.special_started=true
                elseif report.special_started then report.special_finished=true end
                report.frames,report.renders=m.frames-initial,owner.draws
                report.emitted,report.lasers_emitted=m.scene.bullets.emitted,m.scene.lasers.emitted
                report.sounds_played=m.audio.played;report.items=m.items.active_count;report.player_shots=p.shot_count
                local ended,reason=F.finished(m)
                if ended and request.bomb_at and m.controller.special_active then ended=false end
                if ended then
                    assert(report.frames>0 and owner.draws>0,'没有实际执行与绘制')
                    assert(report.emitted+report.lasers_emitted>0,'没有原始弹幕输出')
                    assert(report.sounds_played>0,'没有通过真实音频服务播放')
                    if report.mode=='defeat'and not case.survival and not case.script_phase and case.kind~='road'then assert(reason=='defeat','击破模式实际超时')end
                    if request.bomb_at then assert(report.special_started and report.special_finished,'原作Bomb没有沿动画生命周期正常结束')end
                    report.reason=reason;E.stop(owner);returning=true;stage.Set('none','menu')
                end
                assert(report.frames<30000,'TH12原生阶段超时');if report.frames%300==0 then save()end
            elseif returning and current and current.stage_name=='menu'and current.timer>=90 then
                report.finished,report.passed=true,true;save();complete=true
            end
        end,debug.traceback)
        if not ok then report.error=tostring(err);report.finished=true;save();complete=true end
        return complete
    end
    FrameFunc=function()
        for _=1,request.steps_per_draw or 8 do if logic()then return true end end
        return false
    end
    RenderFunc=function()
        if complete then return end
        local capture_at=request.bomb_at and request.bomb_at+32 or 600
        local tracing=request.trace_draw and request.capture and owner and IsValid(owner)and report.frames>=capture_at
            and(not report.capture_frame or report.frames<=report.capture_frame+16)
        local raw_draw,raw_texture=OriginalANM.draw_vm,RenderTexture
        if tracing then
            report.front_draws={};report.front_textures={};report.draw_trace=report.draw_trace or{}
            local rows={frame=report.frames,requests={}};report.draw_trace[#report.draw_trace+1]=rows
            OriginalANM.draw_vm=function(vm,...)
                if vm.data.archive=='front'then report.front_draws[#report.front_draws+1]={id=vm.id,sprite=vm.sprite,alpha=vm.alpha[1],
                    visible=vm.visible,layer=vm.render_layer,position={unpack(vm.position)}}end
                return raw_draw(vm,...)
            end
            RenderTexture=function(name,blend,...)
                if name:match('^original/12/front/')then report.front_textures[name]=(report.front_textures[name]or 0)+1 end
                if name:match('^original/12/front/')or name:match('^original/12/ascii/')then
                    local vertices={};for i=1,4 do local p=select(i,...);local c=p[6]
                        vertices[i]={p[1],p[2],p[3],p[4],p[5],{c.a,c.r,c.g,c.b}}end
                    local w,h=GetTextureSize(name)
                    rows.requests[#rows.requests+1]={texture=name,blend=blend,vertices=vertices,size={w,h},view=lstg.viewmode}
                end
                return raw_texture(name,blend,...)
            end
        end
        local ok,err=xpcall(function()
            render()
            if request.capture and owner and IsValid(owner)and not report.captured and report.frames>=capture_at then
                plus.CreateDirectory('snapshot');Snapshot('snapshot/official12-'..case.id..'-'..report.mode..'.png');report.captured=true;report.capture_frame=report.frames
            end
        end,debug.traceback)
        if tracing then OriginalANM.draw_vm,RenderTexture=raw_draw,raw_texture end
        if not ok then report.error=tostring(err);report.finished=true;save();complete=true end
    end
end
return T
