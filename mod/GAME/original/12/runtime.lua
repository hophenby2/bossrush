local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH12 会话的正式逻辑层；引擎载体与诊断均调用同一更新顺序，外部显示/音频服务必须显式提供。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local Scene=dofile('mod/GAME/original/12/scene.lua')
local Controller=dofile('mod/GAME/original/12/controller.lua')
local Player=dofile('mod/GAME/original/12/player.lua')
local Bullets=dofile('mod/GAME/original/12/bullets.lua')
local Lasers=dofile('mod/GAME/original/12/lasers.lua')
local Items=dofile('mod/GAME/original/12/items.lua')
local Resources=dofile('mod/GAME/original/12/resources.lua')
local Drops=dofile('mod/GAME/original/12/drops.lua')
local UFO=dofile('mod/GAME/original/12/ufo.lua')
local Special=dofile('mod/GAME/original/12/special.lua')
local Effects=dofile('mod/GAME/original/12/effects.lua')
local Spell=dofile('mod/GAME/original/12/spell.lua')
local Screen=dofile('mod/GAME/original/12/screen_effects.lua')
local Audio=dofile('mod/GAME/original/12/audio.lua')
local Stage=dofile('mod/GAME/original/12/stage.lua')
local Contact=dofile('mod/GAME/original/12/actor_contact.lua')
local Mesh=dofile('mod/GAME/original/12/mesh.lua')
local Clearing=dofile('mod/GAME/original/12/clearing.lua')
local Records=dofile('mod/GAME/original/12/records.lua')
local Tables=dofile('mod/GAME/original/12/system_tables.lua')
local M={}
local f=V.f32
local function external(m,name,...)return assert(m.host.event,'TH12 会话宿主事件未接入：'..name)(name,m,...)end
local function animation(m,file,id,position,embedded,layer)
    return OriginalANM.new(12,file,id,nil,nil,m.scene.primary_random,nil,Scene.animation_context(m.scene,position,layer or 23,embedded))
end
local function distorted(m)return bit.band(m.spell.flags,1)~=0 and m.spell.frame>=96 and m.spell.frame<=99 end
local function spawn_item(m,...)return Items.spawn(m.items,...)end
local function actor_area(m,center,radius,emit)
    Clearing.actor_circle(m.scene,center,radius,emit,function(...)return spawn_item(m,...)end)
end
local function circle(m,p,r,items,filter)
    Clearing.circle(m.scene,p,r,items~=0,filter~=0,distorted(m),function(...)return spawn_item(m,...)end)
end
local function shared_event(m,name,...)
    local args={...}
    if name=='sound'then Audio.queue(m.audio,args[1],args[2])
    elseif name=='stop_sound'or name=='loop_sound_stop'then Audio.stop_sound(m.audio,args[1])
    elseif name=='sound_pan'or name=='loop_sound_pan'then Audio.pan(m.audio,args[1],args[2])
    elseif name=='loop_sound_start'then Audio.queue(m.audio,args[1],args[2])
    elseif name=='drop'then return spawn_item(m,...)
    elseif name=='rank'then m.controller.rank=math.max(-1024,math.min(1024,bit.tobit(m.controller.rank+args[1])))
    elseif name=='ufo_absorb'then UFO.absorb(m.ufo,args[1])
    elseif name=='retained_effect'then return Effects.create(m.effects,args[1],args[2])
    elseif name=='record_circle'or name=='clear_circle'then circle(m,...)
    elseif name=='laser_circle'then Lasers.clear_radius(m.scene.lasers,args[1],args[2],args[3],args[4]~=0)
    elseif name=='transition_lasers'then Lasers.clear(m.scene.lasers,args[1]~=0,args[2]~=0)
    elseif name=='sweep_records'then
        Clearing.sweep(m.scene,args[1]~=0,distorted(m))
    elseif name=='record_rectangle'then Clearing.rectangle(m.scene,args[1],args[2],args[3]~=0,function(...)return spawn_item(m,...)end)
    elseif name=='laser_rectangle'then Lasers.clear_rectangle(m.scene.lasers,args[1],args[2],args[3],false)
    elseif name=='transition'then Screen.add(m.screen,...)
    elseif name=='time_scale'then m.scene.actor_host.scale=args[1]
    elseif name=='contact_distortion'then Spell.invalidate(m.spell,m.controller.special_active)
    elseif name=='damage_score'then Resources.score(m.resources,args[1]*10)
    elseif name=='game_over'then m.game_over=true;external(m,name,...)
    elseif name=='score'then external(m,name,...)
    else return external(m,name,...)end
    return true
end
local function player_event(m,name,_,...)
    if name=='death'or name=='hit'then Spell.invalidate(m.spell,m.controller.special_active)end
    return shared_event(m,name,...)
end
local function scene_event(m,name,a,...)
    local args={...};local s=m.scene
    if name=='sound'then Audio.queue(m.audio,args[1])
    elseif name=='bullet_sound'or name=='laser_sound'then Audio.queue(m.audio,a,args[1])
    elseif name=='bullet_drop'then spawn_item(m,args[1],{a.x,a.y,a.z},-1.5707963705062866,.6000000238418579)
    elseif name=='laser_drop'then spawn_item(m,args[1],a,-1.5707963705062866,.6000000238418579)
    elseif name=='bullet_graze'or name=='laser_graze'or name=='actor_graze'then Resources.graze(m.resources);external(m,'graze',a)
    elseif name=='drop'or name=='death'then
        if name=='death'then
            if a.death_sound>=0 then Audio.queue(m.audio,a.death_sound,a.world.position[1])end
            if a.death_script>=0 then animation(m,assert(s.archives[a.death_file]),a.death_script,a.world.position,false,4)end
        end
        Drops.emit(a,s.text_random,function(...)return spawn_item(m,...)end)
        if name=='death'and a.ending_hook then a.ending_hook(a)end
    elseif name=='score'then Resources.score(m.resources,args[1])
    elseif name=='spell'then
        s.spell_active,s.spell_phase=true,args[1];Spell.start(m.spell,a,args[1],args[2],args[4],m.chapter,m.difficulty,s.stage_setting or 0,s.archives)
    elseif name=='spell_end'then Spell.finish(m.spell);s.spell_active=false;s.spell_result=m.spell.result
    elseif name=='spell_survival'then Spell.survival(m.spell)
    elseif name=='spell_animation_release'then Spell.release_ring(m.spell)
    elseif name=='timeout'then
        if bit.band(m.spell.flags,8)==0 then m.spell.raw_score=0;m.spell.flags=bit.band(m.spell.flags,bit.bnot(2))end
    elseif name=='stage_label'then Stage.signal(m.background,args[1])
    elseif name=='screen_effect'then Screen.add(m.screen,1,args[1],args[2],args[3],0,70)
    elseif name=='host_animation'then
        -- PublishActorInstructionHostAnimation：模式8和StageResourceFlags位20不创建关卡标题。
        if m.native_mode~=8 and bit.band(m.stage_resource_flags,0x20)==0 then
            animation(m,assert(Tables.stage_logos[m.chapter]),0,nil,false,23)
        end
    elseif name=='stage_setting'then external(m,'stage_setting',a,...)
    elseif name=='special_extent'then
        local active=bit.band(m.spell.flags,1)~=0 and m.spell.frame>=103 and m.spell.frame<=112
            and m.controller.special_active and bit.band(m.controller.flags,4)==0
        local vm=a.animations[15]
        if active then
            if not vm or vm.native_deleted then vm=animation(m,'bullet',50,nil,false,10);a.animations[15]=vm end
            vm.native_origin={unpack(a.world.position)};a.extent[1],a.extent[2]=192,192
        elseif vm and not vm.native_deleted then
            OriginalANM.signal(vm,1);a.extent[1],a.extent[2]=48,48;a.animations[15]=nil
        end
    elseif name=='selection_animation'then
        local active=m.controller.special_active;local changed=bit.band(a.flags,0x10000000)~=0
        if active~=changed then
            a.script_base=active and a.selection_script or a.previous_script
            local old=assert(a.animations[0]);local file=old.data.archive;Scene.release_animation(s,old)
            a.animations[0]=animation(m,file,a.script_base,a.world.position,false,old.render_layer)
            if active then a.flags=bit.bor(a.flags,0x10000001)else a.flags=bit.band(a.flags,bit.bnot(0x10000001))end
        end
    elseif name=='mesh'then
        if a.mesh then Mesh.release(a.mesh);a.mesh=nil end
        if a.mesh_limit>0 then a.mesh=Mesh.new(17,17,false,{random=s.primary_random,animation_context=Scene.animation_context(s,nil,0,true),
            release_animation=function(vm)Scene.release_animation(s,vm)end})end
    elseif name=='remove'then if a.mesh then Mesh.release(a.mesh);a.mesh=nil end;external(m,name,a)
    elseif name=='clear_radius'then actor_area(m,a.world.position,distorted(m)and f(args[1]/3)or args[1],args[2])
    elseif name=='after_update'then
        local p=m.controller.player
        if bit.band(a.flags,0x6000021)==0 and(not p.tracked or math.abs(f(p.tracked.world.position[1]-p.x))<math.abs(f(a.world.position[1]-p.x)))then
            p.tracked,p.tracking_locked=a,true
        end
        local vm=a.animations[0];local frames=a.flash_frames or 0
        if vm and not vm.native_deleted then
            if frames>0 then vm.secondary=false;a.flash_frames=frames-1
            else
                if bit.band(a.flags,0x40000000)~=0 then
                    vm.secondary=a.frame%4==0;if vm.secondary then vm.color2,vm.alpha2={255,0,255},{255}end
                end
                local active=bit.band(m.spell.flags,1)~=0
                local survival=active and bit.band(m.spell.flags,8)~=0
                local flag=bit.band(a.flags,0x20400000)~=0
                if bit.band(a.flags,0x100000)~=0 then
                    vm.secondary,vm.color2,vm.alpha2=true,{0,0,255},{255};a.flash_frames=4
                    Audio.queue(m.audio,a.hit_sound>=0 and a.hit_sound or flag and not survival and a.life_remaining<(active and 200 or 900)and 36 or 35,a.world.position[1])
                elseif a.frame%4~=0 then vm.secondary=false
                elseif flag and not survival and a.life_remaining<(active and 100 or 500)then vm.secondary,vm.color2,vm.alpha2=true,{0,0,255},{255}end
            end
        end
        if a.mesh then Mesh.actor(a.mesh,a,m.spell.frame);Mesh.update_animations(a.mesh,f(s.actor_host.scale))end
        external(m,'actor_updated',a)
    else return external(m,name,a,...)end
    return true
end
function M.new(chapter,selection,options,host)
    local m={host=assert(host),chapter=chapter,difficulty=assert(options.difficulty),frames=0,game_over=false,
        selection=selection,records=options.records or Records.new(),native_mode=options.native_mode or 0,
        stage_resource_flags=options.stage_resource_flags or 0}
    local function state()return m.controller.player end
    local function position()local p=state();return{p.x,p.y,0}end
    local function context(...)return Scene.animation_context(m.scene,...)end
    local function release(vm)Scene.release_animation(m.scene,vm)end
    m.scene=Scene.new(string.format('stage%02d',chapter),{
        event=function(...)return scene_event(m,...)end,rank=function()return m.controller.rank end,player=position,power=function()return state().power end,
        character=function()return selection end,dialogue_active=function()return m.dialogue or false end,retention_value=function()return 0 end,
        bullet_collision=function(_,b)return Controller.collision.bullet(m.controller,b)end,
        laser_collision=function(_,_,x,y,theta,width,length)return Controller.collision.rotated(m.controller,x,y,theta,width,length)end,
        actor_contact=function(_,_,kind,p,...)
            if kind=='circle'then return Controller.collision.circle(m.controller,p[1],p[2],...)end
            return Controller.collision.rotated(m.controller,p[1],p[2],...)
        end,
        before_damage=host.before_damage and function(_,a)return host.before_damage(m,a)end,
        sample_damage=function(_,a,...)
            if host.sample_damage then return host.sample_damage(m,a,...)end
            return Player.sample_damage(state(),...)
        end,
        adjust_damage=function(_,a,n)return Contact.adjust(a,n,m.controller,m.spell)end,
        animation_global=function(id)
            local s=m.background;assert(s,'TH12 ANM读取发生在STD初始化前')
            if id>=10016 and id<=10018 then return s.position[id-10015]end
            if id>=10019 and id<=10021 then return s.direction[id-10018]end
            error('TH12 ANM场景全局越界：'..id)
        end,
        frame_uv=function(...)return assert(host.frame_uv,'TH12 背景采样UV未接入')(m,...)end,
        read_global=function(_,a,id,kind)return assert(host.read_global,'TH12 场景全局未接入：'..id)(m,a,id,kind)end,
        write_global=function(_,a,id,n,kind)return assert(host.write_global,'TH12 场景全局写入未接入：'..id)(m,a,id,n,kind)end,
        actor_callback=function(_,a,id)return assert(host.actor_callback,'TH12 对象回调未接入：'..id)(m,a,id)end,
        command=function(_,a,v,row)return assert(host.command,'TH12 对象指令未接入：'..row.op)(m,a,v,row)end,
        project=function(a,...)return assert(host.project,'TH12 三维敌机投影未接入')(m,a,...)end,
    },options)
    local s=m.scene
    m.audio=Audio.new(assert(host.audio,'TH12 正式音频服务未接入'))
    m.screen=Screen.new({random32=function()return s.text_random:U32()end,ending=function()return m.ending or false end,
        session_flags=function()return m.session_flags or 0 end,rectangle=host.screen_rectangle})
    m.controller=Controller.new(selection,{scene=function()return s end,animation_random=s.primary_random,random32=function()return s.text_random:U32()end,
        animation_context=context,release_animation=release,event=function(...)return player_event(m,...)end,
        special_damage=function(_,...)return Special.damage(m.special,...)end,
        dialogue_active=function()return m.dialogue or false end,scene_active=function()return true end,
        start_special=function()return Special.start(m.special)end,
    },options)
    m.spell=Spell.new({animation_random=s.primary_random,animation_context=function()return context(nil,23,false)end,
        record_attempt=function(id,name)if not options.replay then Records.attempt(m.records,selection,id,name)end end,
        record_clear=function(id)if not options.replay then Records.clear(m.records,selection,id)end end,
        special_active=function()return m.controller.special_active end,boss=function()return s.boss_slots[0]end,player=position,
        release_animation=release,format_name=assert(host.format_name,'TH12 原始符卡文字服务未接入'),
        event=function(name,...)
            if name=='stage_visible'then m.stage_visible=... elseif name=='score'then Resources.score(m.resources,...)
            else return shared_event(m,name,...)end
        end})
    m.resources=Resources.new(m.controller,m.difficulty,{refresh=host.project_refresh and function(p)return host.project_refresh(m,p)end or Player.refresh,event=function(...)return shared_event(m,...)end,
        animation=function(id,p)return animation(m,'bullet',id,p,false,23)end})
    m.resources.highscore=options.highscore or 0
    m.ufo=UFO.new(m.resources,chapter,{spawn=function(name,spawn)return Scene.spawn(s,name,spawn)end,
        animation=function(file,id,p)return animation(m,file,id,p,false,23)end,release=release,event=function(...)return shared_event(m,...)end,
        has_actor=function(id)for a in pairs(s.actors)do if a.id==id then return true end end;return false end,
        dialogue_active=function()return m.dialogue or false end,boss_present=function()return next(s.boss_slots)~=nil end})
    m.items=Items.new({animation=function(_,id,embedded,p)return animation(m,'bullet',id,p,embedded,23)end,release_animation=release,
        event=function(...)return shared_event(m,...)end,ufo=function()return UFO.info(m.ufo)end,tokens=function()return m.resources.queue end,
        pickup=function(a)return Resources.pickup(m.resources,a)end,
        player=function()return Items.player_info(m.controller)end})
    local effect_host={random32=function()return s.text_random:U32()end,event=function(...)return shared_event(m,...)end,polyline=host.polyline,disc=host.disc}
    m.effects=Effects.new(state(),effect_host)
    m.special=Special.new(m.controller,{scene=function()return s end,random32=effect_host.random32,animation_random=s.primary_random,
        distortion=function()return m.spell end,mesh_animation_context=function()return context(nil,28,true)end,
        release_animation=release,event=effect_host.event,polyline=host.polyline})
    local embedded=context(nil,0,true)
    m.background=Stage.new(string.format('stage%02d',chapter),{random=s.primary_random,random32=effect_host.random32,
        animation_context=embedded,distorted=function()return bit.band(m.spell.flags,1)~=0 end,
        mesh_host={random=s.primary_random,animation_context=embedded,release_animation=release}})
    m.stage_visible=true
    return m
end
function M.start(m,entry,spawn)m.root=Scene.spawn(m.scene,entry,spawn or{x=0,y=128,z=0,life=1000});return m.root end
function M.update(m,input)
    Affix.before(12)
    local s=m.scene;local scale=f(s.actor_host.scale or 1);s.scale=scale
    -- 原始更新链：显示分数10、STD12、转场14、弹出字15、自机16、Bomb17、敌机18、UFO19、激光20、子弹21、掉落22、符卡23、HUD25、动态ANM27。
    Resources.update_score(m.resources);Stage.update(m.background,scale);Screen.update(m.screen,scale);external(m,'popup_update',scale)
    if m.host.update_project_player then m.host.update_project_player(m,scale)
    else Controller.update(m.controller,input or{},scale);Special.update(m.special,scale)end
    Scene.update(s);scale=f(s.actor_host.scale);s.scale=scale
    UFO.update(m.ufo,scale);Scene.update_lasers(s);Scene.update_bullets(s);Items.update(m.items,scale)
    Spell.update(m.spell,scale);external(m,'hud_update',scale);Scene.update_animations(s)
    if m.special.mesh then Mesh.update_animations(m.special.mesh,scale)end
    Audio.flush(m.audio,true,100);m.frames=m.frames+1
end
function M.stop(m)
    Special.stop(m.special);UFO.stop(m.ufo);Spell.stop(m.spell);Player.stop(m.controller.player);Audio.stop(m.audio)
    if m.background.active_mesh then Mesh.release(m.background.active_mesh);m.background.active_mesh=nil end
    for a in pairs(m.scene.actors)do if a.mesh then Mesh.release(a.mesh);a.mesh=nil end end
    for vm in pairs(m.scene.animation_nodes)do Scene.release_animation(m.scene,vm)end
end
M.scene,M.items,M.player,M.special,M.screen=Scene,Items,Player,Special,Screen
return M
