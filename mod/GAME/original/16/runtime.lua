local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH16关卡会话；各管理器按原始UpdateFunc优先级推进，显示和输入由宿主接入。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua');local f=V.f32
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local Generated=dofile('mod/GAME/original/16/anm_generated.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local Stage=dofile('mod/GAME/original/16/stage.lua')
local Script=dofile('mod/GAME/original/16/stage_script.lua')
local Mesh=dofile('mod/GAME/original/16/mesh.lua')
local Fog=dofile('mod/GAME/original/16/fog.lua')
local Effects=dofile('mod/GAME/original/16/effects.lua')
local Enemies=dofile('mod/GAME/original/16/enemy_manager.lua')
local Bullets=dofile('mod/GAME/original/16/bullets.lua')
local Lasers=dofile('mod/GAME/original/16/laser_manager.lua')
local Line=dofile('mod/GAME/original/16/laser_line.lua')
local Infinite=dofile('mod/GAME/original/16/laser_infinite.lua')
local Curve=dofile('mod/GAME/original/16/laser_curve.lua')
local Beam=dofile('mod/GAME/original/16/laser_beam.lua')
local Packets=dofile('mod/GAME/original/16/laser_packets.lua')
local Visuals=dofile('mod/GAME/original/16/laser_visuals.lua')
local Geometry=dofile('mod/GAME/original/16/collision_geometry.lua')
local AnmGeometry=dofile('mod/GAME/original/16/anm_geometry.lua')
local Player=dofile('mod/GAME/original/16/player.lua')
local Damage=dofile('mod/GAME/original/16/player_damage.lua')
local Core=dofile('mod/GAME/original/16/bomb.lua')
local Main=dofile('mod/GAME/original/16/bomb_main.lua')
local Sub=dofile('mod/GAME/original/16/bomb_sub.lua')
local Items=dofile('mod/GAME/original/16/items.lua')
local Cancel=dofile('mod/GAME/original/16/cancel_items.lua')
local Drops=dofile('mod/GAME/original/16/drops.lua')
local Resources=dofile('mod/GAME/original/16/resources.lua')
local Spell=dofile('mod/GAME/original/16/spell.lua')
local Audio=dofile('mod/GAME/original/16/audio.lua')
local Screen=dofile('mod/GAME/original/16/screen.lua')
local Records=dofile('mod/GAME/original/16/records.lua')
local M={player=Player,items=Items,enemies=Enemies,bullets=Bullets,lasers=Lasers,animations=A,stage=Stage,spell=Spell,audio=Audio}
local function external(m,name,...)return assert(m.host.event,'TH16会话显示/流程服务未接入：'..name)(name,m,...)end
local function named(p)return{x=p[1],y=p[2],z=p[3]or 0}end
local function array(p)return{p.x,p.y,p.z or 0}end
local function spawn(m,kind,pos,angle,speed,force)return Items.spawn(m.items,kind,pos,angle,speed,0,force or 0)end
function M.stage_clear(m)
    if m.complete then return end
    local w=m.world;local bonus=0
    if not m.options.spell_practice then bonus=w.stage_num*1000000;Resources.score(m.resources,bonus);external(m,'stage_clear_bonus',bonus)end
    Player.withdraw(m.player)
    if m.host.update_project_player then w.main_bomb.in_use=0 else Main.end_stage(w.main_bomb)end
    if not m.options.spell_practice and not m.options.stage_practice and(w.stage_num==6 or w.stage_num==7)then
        -- 原作先结算关卡奖励，再按可能刚增加的残机计算最终库存奖励。
        local stock=bit.tobit(bit.tobit(w.lives*5+w.bombs)*1000000);Resources.score(m.resources,stock);bonus=bit.tobit(bonus+stock)
    end
    m.stage_clear_bonus=bonus;m.complete=true;external(m,'stage_cleared',bonus)
end
function M.graze(m,pos)
    local w,p=m.world,m.player;pos=pos or p.pos
    w.graze,w.graze_in_chapter=math.min(99999999,bit.tobit(w.graze+1)),math.min(99999999,bit.tobit(w.graze_in_chapter+1))
    local mid={x=f(f(p.pos.x+pos.x)*.5),y=f(f(p.pos.y+pos.y)*.5),z=0}
    A.create(m.animations,'effect',24,array(mid),0,-1,false);external(m,'popup',mid,w.graze_in_chapter,0xffc0c0ff)
    Audio.queue(m.audio,42,pos.x);spawn(m,16,pos,f(math.atan2(f(pos.y-p.pos.y),f(pos.x-p.pos.x))),f(1.9))
end
function M.new(chapter,options,host)
    assert(chapter>=1 and chapter<=7);options=assert(options);host=assert(host)
    local m={host=host,options=options,chapter=chapter,file=string.format('st%02d',chapter),frames=0,scale=1,stage_visible=true,
        complete=false,game_over=false,random=R.new(options.seed or 12345),unsafe_random=R.new(options.unsafe_seed or 456),bounce={0,0},phase_history={}}
    m.records=options.records or Records.new()
    m.audio=Audio.new(assert(host.audio))
    m.screen=Screen.new(m.random,m.unsafe_random)
    local w={difficulty=assert(options.difficulty),rank=0,chapter=0,enemies_spawned_in_chapter=0,enemies_destroyed_in_chapter=0,
        gui={},power=options.power or 100,max_power=400,power_per_level=100,bombs=options.bombs or 3,lives=options.lives or 2,
        life_fragments=0,bomb_fragments=0,season_power=options.season_power or 0,replay_mode=0,new_game_started=1,
        spell_id=options.spell_id or -1,spell_practice=options.spell_practice and true or false,miss_count=0,subseason=assert(options.season),character=assert(options.character),subshot=0,stage_num=chapter,
        score=0,next_score_extend_index=0,piv=1000000,max_piv=50000000,full_value_item_count=0,full_value_item_score=0,
        num_point_items_collected=0,item_spawn_count=0,graze=0,graze_in_chapter=0}
    m.world=w;Core.init_season(w)
    local h={safe_random=m.random,unsafe_random=m.unsafe_random,random=m.random,draw=assert(host.draw),
        scale=function()return m.scale end,set_scale=function(n)m.scale=n end,
        camera_delta=function()return m.background and m.background.position_delta or{0,0,0}end,
        camera_variable=function(id)return Stage.camera_variable(assert(m.background),id)end,
        allocate_vertices=Generated.allocate,update_vertices=function(v)Generated.update(v,assert(host.context))end,
        effect_new=function(v,kind)return Effects.init(assert(m.effects),v,kind)end,
        on_tick=function(v,s)return Effects.tick(m.effects,v,s)end,
        on_interrupt=function(v,event)return Effects.interrupt(m.effects,v,event,m.scale)end,
        on_destroy=function(v)return Effects.destroy(m.effects,v)end,
        sound=function(id,x)return Audio.queue(m.audio,id,x)end,
        centered_sound=function(id)return Audio.queue(m.audio,id)end,
        stop_sound=function(id)return Audio.stop_sound(m.audio,id)end,
        pan=function(id,pan)return Audio.pan(m.audio,id,pan)end}
    for _,name in ipairs({'resource','notice','popup'})do local key=name;h[key]=function(...)return external(m,key,...)end end
    h.screen_effect=function(...)return Screen.add(m.screen,...)end
    h.screen_shake=function(a,b,c)return h.screen_effect(8,a,b,c,0,0)end
    m.services=h;m.animations=A.new(h);w.animations=m.animations
    m.effects=Effects.new(m.animations,m.random,nil,m.unsafe_random,h.scale);w.effects=m.effects
    local mesh_host={mesh_context=assert(host.mesh_context),mesh_create=function(mesh)Fog.attach(mesh,m.animations,assert(host.draw_mesh))end}
    m.background=Stage.new(m.file,{animations=m.animations,scale=h.scale,unsafe_random=m.unsafe_random,
        spell_active=function()return w.spell and bit.band(w.spell.flags,1)~=0 end,
        mesh_context=mesh_host.mesh_context,mesh_create=mesh_host.mesh_create,release_mesh=Fog.release})
    m.player=Player.new(m.animations,w.character,w.subseason,w.power,Core.season_level(w),
        {scale=h.scale,draw=h.draw,enemy_count=function()return w.manager and w.manager.enemy_count_real or 0 end});w.player=m.player
    h.repopulate_options=function()
        m.player.power=w.power;m.player.season_level=Core.season_level(w)
        if host.project_refresh then host.project_refresh(m,m.player)else Player.motion.refresh(m.player)end
    end
    h.update_season_gauge=function()return external(m,'season_gauge')end
    h.reserve_effect=function()return Effects.next_index(m.effects)end
    h.store_effect=function(slot,v)m.effects.ids[slot]=v.manager_id end
    h.track=function(v)return Effects.track(m.effects,v)end;h.track_animation=h.track
    h.score=function(n)return Resources.score(m.resources,n)end
    h.bomb_damage=function()return 0 end -- 本作四种主Bomb的compute_damage均为原始零返回；实际伤害走256槽。
    h.enemy_manager=function()return m.manager end
    h.dialogue=function()return w.gui.msg~=nil end
    h.game_cleared=function()return m.complete end
    h.game_over=function()m.game_over=true;external(m,'game_over')end
    h.corners=function(v)return AnmGeometry.corners(v,host.context,bit.band(bit.rshift(v.flags_lo,25),31)==1)end
    m.resources=Resources.new(w,h)
    local function cancel_items(pos,mode)Cancel.emit(m.bullets,w,array(pos),mode,m.random,function(k,p,a,s,force)return spawn(m,k,named(p),a,s,force)end)end
    m.bullets=Bullets.new({animation=A.bullet_service(m.animations),random=m.random,
        aim=function(p)return math.atan2(w.player.pos.y-p.y,w.player.pos.x-p.x)end,
        bounce_size=function()return m.bounce end,protect_range=function()return m.manager.et_protect_range end,
        player_position=function()return m.player.pos end,cancel_sound=71,
        collision=function(b,graze_only)
            local factor=bit.band(b.flags,64)~=0 and b.scale or 1;local pos={x=b.x,y=b.y,z=b.z}
            if bit.band(b.flags,16)~=0 then return Player.collision.circle(m.player,pos,f(b.hitbox_diameter*factor),graze_only and 1 or 0)end
            return Player.collision.rectangle(m.player,pos,{x=f(b.hitbox_diameter*factor),y=f(b.hitbox_height*factor)},graze_only and 1 or 0)
        end,
        event=function(name,...)
            local args={...}
            if name=='sound'then h.sound(...)
            elseif name=='graze'then local b=args[1];M.graze(m,{x=b.x,y=b.y,z=b.z})
            elseif name=='cancel_items'then local b=args[1];cancel_items({x=b.x,y=b.y,z=b.z},args[2])
            elseif name=='cancel_effect'then local b=args[1];local v=A.create(m.animations,'bullet',args[2],{b.x,b.y,b.z},0,-1,false);if args[3]then Effects.track(m.effects,v)end
            elseif name=='laser_line'or name=='laser_infinite'then local kind=name=='laser_line'and 0 or 1;local p,s=Packets.from_transform(kind,args[1]);Lasers.spawn(m.lasers,kind,p,s)
            elseif name=='spawn_enemy'then local p=args[2];Enemies.spawn(m.manager,args[1],{pos=named(p.position),life=p.life,score_reward=p.score,item_drop=p.item,ecl_int_vars=p.ints,ecl_float_vars=p.floats})
            elseif name~='spawn'and name~='update'and name~='delete'then error('TH16子弹事件未实现：'..name)end
        end});w.bullets=m.bullets
    local lh={types={[0]=Line,[1]=Infinite,[2]=Curve,[3]=Beam},scale=h.scale,sound=h.sound,
        visuals=Visuals.new(m.animations,h.draw,assert(host.draw_strip),host.context),
        aim=function(p)return math.atan2(m.player.pos.y-p.y,m.player.pos.x-p.x)end,
        player_position=function()return m.player.pos end,
        contact=function(...)return Player.collision.rotated(m.player,...)end,
        graze=function(p)return M.graze(m,p)end,segment_intersection=Geometry.segment,line_intersection=Geometry.line,
        emit=function(r,s)return Bullets.emit(m.bullets,r,s,m.scale)end,
        cancel_items=cancel_items,cancel_effect=function(script,p,tracked)local v=A.create(m.animations,'bullet',script,array(p),0,-1,false);if tracked then Effects.track(m.effects,v)end end,
        boss=function(i)return Enemies.boss(m.manager,i)end}
    m.lasers=Lasers.new(lh);w.lasers=m.lasers
    h.laser_spawn=function(kind,p,s)return Lasers.spawn(m.lasers,kind,p,s)end;lh.spawn=h.laser_spawn
    h.laser_find=function(id)return Lasers.find(m.lasers,id)end
    h.clear_lasers=function(...)return Lasers.clear_all(m.lasers,...)end
    h.cancel_lasers=function(...)return Lasers.cancel_radius(m.lasers,...)end
    h.cancel_lasers_radius=h.cancel_lasers
    h.cancel_rectangle=function(pos,size,angle)return Lasers.cancel_rectangle(m.lasers,pos,{x=size[1],y=size[2],z=0},angle)end
    h.cancel_bullets=function(pos,radius,mode)return Bullets.clear(m.bullets,array(pos),radius,mode,1,true)end
    m.items=Items.new(w,h);w.items=m.items
    h.item=function(kind,pos,angle,speed)return spawn(m,kind,pos,angle,speed)end
    w.random=m.random;w.main_bomb=Main.new(w,h);w.subseason_bomb=Sub.new(w,h)
    h.bomb_can=function(which)return Core.can_activate(w[which..'_bomb'])end
    h.bomb_activate=function(which)return Core.activate(w[which..'_bomb'])end
    Player.attach(m.player,w,h)
    local eh={};for k,value in pairs(h)do eh[k]=value end
    eh.dialogue=function(id)
        m.dialogue_transition=id
        if id==1 or id==-2 then M.stage_clear(m)
        elseif id==0 or id==2 then Audio.play_music(m.audio,chapter,true)
        elseif id==-1 then Audio.play_music(m.audio,chapter,true)
        elseif id==-3 then Audio.play_music(m.audio,chapter,false)
        else error('TH16未知关卡对话：'..id)end
        w.gui.msg=external(m,'dialogue',id)
    end
    eh.command=function(a,v,row)error('TH16未实现对象指令：'..row.op..' '..v.name..'/'..v.pc)end
    eh.set_chapter=function(n)w.chapter=n;external(m,'chapter',n)end
    eh.damage_at=function(a,pos,size,angle,radius,no_score,point)
        if host.sample_damage then return host.sample_damage(m,a,pos,size,angle,radius,no_score,point)end
        local damage,bomb,where=Damage.sample(m.player.areas,m.player,pos,size and{x=size[1],y=size[2]}or nil,angle,radius,no_score,a.id)
        if where then a.last_damage_pos=array(where)end;return damage,bomb and bomb~=0 and 1 or 0
    end
    eh.contact_circle=function(...)return Player.collision.circle(m.player,...)end
    eh.contact_rect=function(...)return Player.collision.rotated(m.player,...)end
    eh.graze=function()return M.graze(m,m.player.pos)end
    eh.season_item=function(a,angle,speed)return spawn(m,16,a.final_pos.pos,angle,speed)end
    eh.update_fog=function(a)Mesh.enemy(a,m.scale)end;eh.delete_fog=Fog.clear_enemy
    eh.fog=function(a,radius,color)return Fog.set_enemy(a,radius,color,mesh_host)end
    eh.std_jump=function(label)return Stage.signal(m.background,label)end
    eh.stage_fog=function(...)return Script.set_sky(m.background,...)end
    eh.bounce_rect=function(x,y)m.bounce={x,y}end
    eh.death_animation=function(a,index,script,angle,tracked)local v=A.create(m.animations,assert(m.manager.archives[index]),script,array(a.final_pos.pos),angle,3,false);if tracked then Effects.track(m.effects,v)end end
    eh.drop_items=function(a)return Drops.all(a.drops,a.final_pos.pos,m.random,function(k,p,angle,speed)return spawn(m,k,named(p),angle,speed)end)end
    eh.stage_logo=function()A.create(m.animations,m.file..'logo',0,nil,0,-1,false)end
    eh.emit=function(a,r,s)return Bullets.emit(m.bullets,r,s,m.scale)end
    eh.bullet_pool=function()return m.bullets end
    eh.clear_bullets=function()return Bullets.clear_all(m.bullets,m.scale)end
    eh.cancel_lasers=function()return Lasers.cancel_all(m.lasers)end
    eh.life_marker=function(boss,index,ratio,color)return external(m,'life_marker',boss,index,ratio,color)end
    eh.score_add=function(a,n)return external(m,'score_text',a,n)end
    local function finish_phase(a,reason)
        local phase=a.practice_phase;if phase and not phase.finished then phase.finished=true;phase.ended=m.frames;phase.reason=reason;external(m,'phase_end',a,phase)end
        a.practice_phase=nil;a.practice_spell=nil
    end
    eh.on_phase=function(a,v,row)
        if bit.band(a.flags_low,0x800000)==0 then return end
        local live=false;for i=0,7 do if a.interrupts[i].life>=0 then live=true end end;if not live then return end
        local spell=a.practice_spell;local owns=spell and v.name==spell.program
        local callers={};for _,c in ipairs(v.calls)do callers[#callers+1]=c.name;if spell and c.name==spell.program then owns=true end end
        local program=owns and spell.program or v.name;local phase=a.practice_phase
        if phase and phase.program==program then return end
        finish_phase(a,'setup');a.practice_spell=spell
        phase={program=program,slot_program=v.name,callers=callers,enemy=a.id,boss_slot=a.own_boss_id,started=m.frames,finished=false,
            spell_id=owns and spell.id or nil,title=owns and spell.name or nil,source_address=row.at}
        a.practice_phase=phase;m.phase_history[#m.phase_history+1]=phase;external(m,'phase_start',a,phase)
    end
    eh.on_spell_command=function(a,v)
        local spell={id=m.spell.spell_id,name=m.spell.name,program=v.name};a.practice_spell=spell
        if a.practice_phase then local phase=a.practice_phase;phase.spell_id,phase.title,phase.program=spell.id,spell.name,spell.program end
    end
    eh.on_transition=function(a,name,reason)finish_phase(a,reason);return external(m,'transition',a,name,reason)end
    eh.on_spawn=function(a)return external(m,'spawn',a)end
    eh.on_delete=function(a)finish_phase(a,'delete');return external(m,'delete',a)end
    m.manager=Enemies.new(Enemies.load(m.file),w,eh)
    local sh={boss=function(i)return Enemies.boss(m.manager,i)end,archive=function(i)return assert(m.manager.archives[i])end,
        sound=h.sound,add_score=h.score,notice=h.notice,format_name=assert(host.format_name),
        stage_visible=function(shown)m.stage_visible=shown end}
    sh.record_attempt=function(id,name)
        if not options.replay then Records.attempt(m.records,w.character,id,name,options.spell_practice)end
        return external(m,'record_attempt',id,name)
    end
    sh.record_capture=function(id)
        if not options.replay then Records.capture(m.records,w.character,id,options.spell_practice)end
        return external(m,'record_capture',id)
    end
    sh.timer_signal=function(...)return external(m,'timer_signal',...)end
    m.spell=Spell.new(m.animations,sh);w.spell=m.spell
    m.manager.services.spell_start=function(...)return Spell.start(m.spell,w,...)end
    m.manager.services.spell_end=function()return Spell.finish(m.spell,w)end
    m.manager.services.hide_boss_effect=function()return Spell.hide_boss_effect(m.spell)end
    return m
end
function M.start(m,entry,params)
    assert(not m.started,'TH16会话重复启动');m.started=true
    Audio.play_music(m.audio,m.chapter,false);return Enemies.spawn(m.manager,entry or'main',params)
end
function M.update(m,input)
    Affix.before(16)
    assert(m.started and not m.stopped,'TH16会话未运行')
    A.update(m.animations,true,false) -- 9
    external(m,'score_update') -- GameThread 15
    Stage.update(m.background) -- 17
    Screen.update(m.screen,m.scale,false);m.background.shake_offset=m.screen.shake_stage -- 19
    external(m,'popup_update',m.scale) -- 20
    if m.host.update_project_player then m.host.update_project_player(m,input or{},m.scale)
    else Player.update(m.player,input or{},m.scale)end -- 22
    if not m.host.update_project_player then
        Core.update(m.world.main_bomb,m.scale);Core.update(m.world.subseason_bomb,m.scale)
    end -- 24/25；项目机体的Bomb由自身对象生命周期提供。
    Enemies.update(m.manager) -- 26
    Lasers.update(m.lasers,m.scale);Bullets.update(m.bullets,m.scale,false) -- 27/28
    Items.update(m.items,m.scale,input and input.slow);Spell.tick(m.spell,m.world,m.scale);Effects.update(m.effects) -- 29/30/31
    external(m,'gui_update');A.update(m.animations,false,false) -- 32/33
    Core.prepare_render(m.world.main_bomb,m.scale);Core.prepare_render(m.world.subseason_bomb,m.scale) -- draw40/41状态，宿主重绘只消费缓存
    Audio.flush(m.audio,true,m.options.volume or 100);m.frames=m.frames+1
end
function M.stop(m)
    if m.stopped then return end;m.stopped=true
    Audio.stop(m.audio);Player.stop(m.player);Enemies.stop(m.manager);Lasers.stop(m.lasers)
    Items.stop(m.items)
    local b=m.bullets.first;while b do local next=b.next;Bullets.release(m.bullets,b);b=next end
    Stage.stop(m.background);A.stop(m.animations)
end
return M
