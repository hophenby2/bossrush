-- TH11正式执行层的原生绘制联调；可选原作自机，尚不计作六作整体验收。
local T={}
function T.install()
    local bit=require('bit')
    ext.Debugging=function()end;AndroidFocus=function()end
    GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
    local E=dofile('mod/GAME/original/11/engine.lua')
    local C=dofile('mod/GAME/original/11/controller.lua')
    local R=dofile('mod/GAME/original/11/random.lua')
    local Practice=dofile('mod/GAME/original/11/practice.lua')
    local request_file=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'))
    local request=DeSerialize(request_file:read('*a'));request_file:close()
    if request.fast then cc.Director:getInstance():setAnimationInterval(1/1000)end
    local report={scope='TH11原始Boss执行、子机、激光与原图绘制；固定靶点；外部舞台效果只记录；非整体验收',
        diagnostic=true,run_id=request.run_id,source_fingerprint=request.source_fingerprint,phases={},events={},passed=false}
    local file=request.stage or 'stage01';local entry=request.entry or 'Boss'
    local selected=request.case_id and assert(Practice.by_id[request.case_id],'TH11诊断条目不存在')or nil
    if selected then file,entry=string.format('stage%02d',selected.chapter),selected.entry;request.difficulty=selected.difficulty end
    report.case_id=request.case_id
    report.stage,report.entry,report.difficulty,report.character=file,entry,request.difficulty or 3,request.character or 0
    report.steps_per_draw=request.steps_per_draw or 1
    report.mode,report.machine=request.mode or 'timeout',request.machine
    local target_position={0,390}
    local root,controller,done,started,returning,complete
    local initial_ticks,initial_emitted,initial_lasers,case_peak,laser_peak=0,0,0,0,0
    local scene=stage.New('Official11RuntimeTest')
    local target=Class(object,{init=function(o)o.x,o.y,o.a,o.b,o.group,o.bound,o.colli,o.hide=0,-166,0,0,GROUP.PLAYER,false,false,true end},true)
    local function save()
        local file=assert(io.open('User/official11-runtime.json','wb'));file:write(Serialize(report));file:close()
    end
    local function fail(err)report.error=tostring(err);report.finished=true;save();complete=true end
    function scene:init()
        lstg.var.is_practice,lstg.var.cheat=true,true
        lstg.var.score,lstg.var.player_name=0,'Official11RuntimeTarget'
        lstg.var.__hp_scale_version,lstg.var.__native_player_version,lstg.var.__sequence_system_version=nil,nil,nil
        ext.notUIdraw=true
        ui.ResourceLoading.state=nil;ui.ResourceLoading.beforeFrame=function()return false end;ui.ResourceLoading.afterFrame=function()end
        report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
        local text_state=R.new(20261)
        local scene_state=R.new(0)
        if request.machine~=nil then
            local data=dofile('mod/GAME/original/11/players.lua').tables[string.format('pl%02d%s',math.floor(request.machine/3),string.char(97+request.machine%3))]
            controller=C.new(request.machine,{random=R.adapter(text_state),animation_random=R.adapter(scene_state),scene=function()return root.scene end,blocked=function()return false end,
                event=function(name,_,id,x)
                    report.events['player_'..name]=(report.events['player_'..name]or 0)+1
                    if name=='sound'then E.sound(root,id,x)elseif name=='special_pulse'then E.pulse(root)end
                    return true
                end},
                {power=data.power_levels*data.power_unit,lives=8})
            report.player_data_sha256=data.sha256;report.scope='TH11原始Boss执行、原作自机射击/受弹与原图绘制；练习无敌；外部舞台效果只记录；非整体验收'
        else player=New(target)end
        root=E.create(file,entry,{difficulty=report.difficulty,seed=20261,text_state=text_state,scene_state=scene_state,background=true,audio=true,phase=selected,spawn={x=0,y=128,life=1000},
            dialogue_active=function()return entry=='main'and root and root.scene.transition==0 end,
            player=function()if controller then return{controller.player.x,controller.player.y}end;return target_position end,
            collision=function(s,b)if controller then local size=b.collision_size or b.definition.collision_size;if b.collision_round then return C.circle(controller,b.x,b.y,size)end;return C.rectangle(controller,b.x,b.y,size,size)end;return 0 end,
            laser_collision=function(s,...)return controller and C.laser(controller,...)or 0 end,
            sample_damage=controller and function(s,a)return C.sample_damage(controller,a,s)end or nil,
            actor_updated=controller and function(a)C.track(controller,a)end or nil,
            damage=function(s,a,n)return n end,
            before_frame=controller and function(owner)
                local keys={shoot=report.mode=='defeat'and not owner.preparing,spell=request.bomb_at and owner.ticks==request.bomb_at or false,slow=false}
                if owner.preparing then controller.status.current,controller.status.fraction=600,600 end
                if keys.shoot then
                    local target=owner.scene.boss_slots[0]
                    if not target or bit.band(target.flags,0x21)~=0 then
                        local distance=math.huge;target=nil
                        for a in pairs(owner.scene.actors)do
                            if not a.done and a.life>0 and bit.band(a.flags,0xc00021)==0 then
                                local dx=math.abs(a.world.position[1]-controller.player.x)
                                if dx<distance then target,distance=a,dx end
                            end
                        end
                    end
                    if target then
                        local dx=target.world.position[1]-controller.player.x
                        keys.slow=math.abs(dx)<8;keys.left=dx< -1;keys.right=dx>1
                        if keys.left or keys.right then report.player_movement_frames=(report.player_movement_frames or 0)+1 end
                    end
                end
                C.update(controller,keys,owner.scene,owner.scene.scale)
            end or nil,
            after_frame=controller and function(owner)
                for a in pairs(owner.scene.actors)do if not a.done and bit.band(a.flags,0x400022)==0 and a.contact_delay<=0 then C.contact(controller,a)end end
                report.player_shots=controller.player.shot_count
            end or nil,
            move_player=function(s,x,y)if controller then C.move_to(controller,x,y)else target_position={x,y}end end,
            laser_probe=function(s,l,x,y,width,length)
                if controller then return C.laser(controller,l,x,y,width,length,true)end
                local dx,dy=target_position[1]-x,target_position[2]-y
                local co,si=math.cos(-l.angle),math.sin(-l.angle)
                local xx,yy=dx*co-si*dy,dx*si+dy*co
                return xx>=0 and xx<=length and yy>=-width*.5 and yy<=width*.5 and 1 or 0
            end,
            gauge=function()return controller and controller.gauge or 0 end,character=function()return selected and selected.character or request.machine or report.character end,
            special_active=function()return controller and controller.special_active and controller.player.selection~=5 or false end,
            event=function(name,owner,a,...)
                report.events[name]=(report.events[name]or 0)+1
                if name=='laser_retaliation'and controller then
                    local x,y=...;dofile('mod/GAME/original/11/special.lua').retaliate(controller,{x,y,0},a.angle+math.pi)
                end
                if not selected and name=='slot'and a.index==0 then
                    local source=a.vm.main.name
                    local last=report.phases[#report.phases]
                    if not(last and last.program==source and not last.finish)then
                        report.phases[#report.phases+1]={program=source,start=owner.ticks,renders=0}
                    end
                elseif not selected and name=='transition'and a.index==0 then
                    local last=report.phases[#report.phases];if last then last.finish=owner.ticks;last.reason=a.reason end
                elseif not selected and name=='spell_survival'and a.index==0 then
                    local last=report.phases[#report.phases];if last then last.survival=true end
                end
                return true
            end})
        if controller then player=C.attach(controller,root)end
        if selected then
            report.phases={{program=selected.program,start=root.ticks,renders=0,survival=selected.survival}}
            report.preroll=root.practice_preroll or 0
        end
        initial_ticks,initial_emitted=root.ticks,root.scene.bullets.emitted
        initial_lasers=root.scene.event_counts.laser_spawn or 0
    end
    function scene:render()SetViewMode('world');RenderClearViewMode(Color(255,0,0,0))end
    local frame,render=FrameFunc,RenderFunc
    local function oneFrame()
        if complete then return true end
        local ok,err=xpcall(function()
            if controller and player and IsValid(player)then player.protect=600 end
            local quit=frame();assert(not quit,'原生执行层检查提前退出')
            local current=stage.current_stage
            if not started and current and current.stage_name=='menu'and current.timer>=90 then started=true;stage.Set('none','Official11RuntimeTest')end
            if root and IsValid(root)then
                case_peak=math.max(case_peak,root.scene.bullets.count)
                laser_peak=math.max(laser_peak,root.scene.lasers.count)
                report.frames,report.renders,report.max_bullets=root.ticks-initial_ticks,root.draws,case_peak
                report.emitted=root.scene.bullets.emitted-initial_emitted
                report.lasers_emitted=(root.scene.event_counts.laser_spawn or 0)-initial_lasers
                report.max_lasers=laser_peak
                report.background_renders=root.background_draws or 0
                report.sounds_played=root.audio and root.audio.played or 0
                if controller then
                    report.player_state={mode=controller.mode,iframes=controller.status.current,lives=controller.lives,
                        carrier_valid=IsValid(controller.carrier),same_player=player==controller.carrier,protect=controller.carrier.protect,
                        renders=controller.body_draws or 0}
                end
                if root.ticks%120==0 then save()end
                local ended,reason
                if selected then ended,reason=Practice.finished(root)
                else ended,reason=root.root.done or entry=='main'and root.scene.transition==0,root.root.reason end
                if ended and not done then
                    done=root.ticks
                    if entry=='main'then report.road={program='main',start=0,finish=done,renders=root.draws,reason='原始Boss对话边界'}end
                    -- 原始四面第一段MBoss只有定时攻击和MBossEscape，没有334血量槽。
                    if #report.phases==0 and file=='stage04'and entry=='MBoss'then
                        assert(root.root.vm.main.name=='MBossEscape','四面中Boss没有沿原始撤退脚本结束')
                        report.phases[1]={program='MBoss',kind='script',start=0,finish=done,renders=root.draws,reason='script_end'}
                    end
                    local last=report.phases[#report.phases];if last and not last.finish then last.finish=done;last.reason=reason end
                    if not selected and file=='stage01'and entry=='Boss'then
                        local expected={'Boss1','BossCard1','Boss2','BossCard2'}
                        assert(#report.phases==#expected,'TH11一面Boss阶段数量不同')
                        for i,name in ipairs(expected)do assert(report.phases[i].program==name and report.phases[i].finish,'原始阶段未完整运行：'..name)end
                    end
                    assert(#report.phases>0,'未进入任何实际Boss阶段')
                    for _,phase in ipairs(report.phases)do
                        assert(phase.finish and phase.renders>0,'原始阶段未结束或未实际绘制：'..phase.program)
                        if report.mode=='defeat'and entry~='main'and not phase.survival then assert(phase.reason=='defeat','原作自机击破模式实际超时：'..phase.program)end
                    end
                    assert(root.draws>0 and case_peak+laser_peak>0 and report.emitted+report.lasers_emitted>0,'所选阶段没有在预运行后实际发弹/激光/绘制')
                    assert((root.background_draws or 0)>0,'原始STD舞台没有实际绘制')
                    assert((root.audio and root.audio.played or 0)>0,'原作音效没有通过真实引擎播放')
                    if controller then
                        assert((controller.body_draws or 0)>0,'原作自机没有执行真实绘制')
                        assert(controller.lives==8,'练习保护未生效')
                        if report.mode=='defeat'then assert(controller.player.shot_count>0,'击破模式没有原作自机发射')end
                        if request.bomb_at then
                            assert((report.events.player_special_end or 0)>0,'原作灵击没有完整结束')
                            assert(not controller.special_active,'原作灵击结束后仍然活动')
                        end
                    end
                end
                if done and(selected or root.ticks>=done+120)and not returning then returning=true;if controller then C.detach(controller)end;Del(root);stage.Set('none','menu')end
                assert(root.ticks<(request.max_frames or 120000),'TH11 Boss未在运行上限内结束')
            end
            if returning and current and current.stage_name=='menu'and current.timer>=90 then
                local remaining=0;for _,group in ipairs({GROUP.ENEMY,GROUP.ENEMY_BULLET,GROUP.NONTJT})do for _ in ObjList(group)do remaining=remaining+1 end end
                assert(remaining==0,'TH11载体在返回标题后残留')
                report.remaining,report.passed,report.finished=remaining,true,true;save();complete=true
            end
        end,debug.traceback)
        if not ok then fail(err)end
        return complete
    end
    function FrameFunc()
        for _=1,report.steps_per_draw do if oneFrame()then return true end end
        return false
    end
    function RenderFunc()
        if complete then return end
        local ok,err=xpcall(function()
            render()
            local last=report.phases[#report.phases]
            if last and not last.finish then last.renders=last.renders+1 end
        end,debug.traceback);if not ok then fail(err)end
    end
end
return T
