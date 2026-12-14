-- 正式练习、整关和顺序模式共用TH11控制器；数据、坐标和时钟均由本作执行层持有。
local bit=require('bit')
local C=dofile('mod/GAME/original/11/controller.lua')
local E=dofile('mod/GAME/original/11/engine.lua')
local S=dofile('mod/GAME/original/11/scene.lua')
local R=dofile('mod/GAME/original/11/random.lua')
local X=dofile('mod/GAME/original/11/special.lua')
local F=dofile('mod/GAME/original/11/practice.lua')
local Items=dofile('mod/GAME/original/11/items.lua')
local Hud=dofile('mod/GAME/original/11/hud.lua')
local ProjectHP=dofile('mod/GAME/original/th11_low_speed_hp.lua')
local M={}
local Owner,ItemLayer
local function keys()
    local k={};for _,name in ipairs({'left','right','up','down','shoot','spell','slow'})do k[name]=KeyIsDown(name)end
    return k
end
local function current(m)return m.root and IsValid(m.root)and m.root or nil end
local function sync(m)
    if not m.controller then return end
    local c=m.controller;local state=NativePlayers.state()
    if state then state.life,state.power,state.bombs=c.lives,c.player.power,math.floor(c.player.power/c.player.power_unit)end
    lstg.var.lifeleft,lstg.var.power,lstg.var.bomb=c.lives,c.player.power,math.floor(c.player.power/c.player.power_unit)
end
local function player_event(m,name,c,...)
    local root=current(m);local args={...}
    if name=='sound'then E.sound(root,args[1],args[2])
    elseif name=='special_pulse'then E.pulse(root)
    elseif name=='laser_retaliation'then X.retaliate(c,{args[1],args[2],0},args[3])
    elseif name=='game_over'then c.game_over=true
    elseif name=='damage_score'then
        if m.items then Items.score(m.items,args[1]*10)else lstg.var.score=math.min(9999999990,(lstg.var.score or 0)+args[1]*10)end
    elseif name=='death'then
        lstg.var.miss=(lstg.var.miss or 0)+1
        if ext.sc_pr then lstg.var.dead=(lstg.var.dead or 0)+1 end
        if m.items then
            m.items.value=math.max(m.items.minimum_value,m.items.value-10000000);m.items.gauge=0
        end
    elseif name=='drop'and m.items then Items.spawn(m.items,unpack(args))
    elseif name=='attract_items'and m.items then Items.attract(m.items)
    elseif name=='master_counter'then lstg.var.bomb_used=(lstg.var.bomb_used or 0)+1
    elseif name=='stage_effect_reset'then if root then root.stage_effect_reset=args[1]end
    else
        m.player_events[name]=(m.player_events[name]or 0)+1
    end
    sync(m);return true
end
local function scene_event(m,name,root,a,...)
    local args={...}
    local function effect(script,x,y,file)
        local vm=OriginalANM.new(11,file or 'bullet',script,nil,nil,root.scene.scene_random)
        root.scene.effects[#root.scene.effects+1]={vm=vm,position={x,y,0}}
    end
    if name=='score'then
        if m.items then Items.score(m.items,args[1])else lstg.var.score=math.min(9999999990,(lstg.var.score or 0)+args[1])end
    elseif name=='spell_end'and root.scene.spell_result then
        local result=root.scene.spell_result
        if result.captured then
            if m.items then Items.score(m.items,result.score)else lstg.var.score=(lstg.var.score or 0)+result.score end
            E.sound(root,45,0)
        end
    elseif(name=='drop'or name=='death')and m.items then
        if name=='death'then
            E.sound(root,a.death_sound,a.world.position[1]);effect(a.death_script,a.world.position[1],a.world.position[2],root.scene.archives[a.death_file])
            Items.score(m.items,a.score)
        end
        Items.effect(m.items,a,root.scene.text_random)
    elseif name=='bullet_drop'and m.items then Items.spawn(m.items,a.x,a.y,args[1],-math.pi/2,.6)
    elseif name=='actor_clear_drop'and m.items then Items.spawn(m.items,a.world.position[1],a.world.position[2],args[1],-math.pi/2,.6)
    elseif name=='laser_clear_effect'then
        local x,y,drops=unpack(args);effect(0x73,x,y)
        if drops and m.items then Items.spawn(m.items,x,y,8,-math.pi/2,.6)end
    elseif name=='laser_retaliation'and m.controller then X.retaliate(m.controller,{args[1],args[2],0},a.angle+math.pi)
    elseif name=='bullet_graze'or name=='laser_collision'and args[1]==2 then
        lstg.var.graze=(lstg.var.graze or 0)+1
        if m.items then Items.graze(m.items,a.x,a.y)end
    elseif name=='hud_gauge'then root.hud_gauges=root.hud_gauges or {};root.hud_gauges[args[1]]={args[2],args[3]}
    elseif name=='hud_state'then root.hud_state=args[1]
    elseif name=='master_flag'then root.master_flag=args[1]
    elseif name=='screen_effect'then root.screen_effect={unpack(args)}
    end
    m.scene_events[name]=(m.scene_events[name]or 0)+1
    return true
end
local function project_proxy(m)
    local p=assert(player and IsValid(player)and player,'TH11项目自机尚未生成')
    local c=m.proxy
    c.player.x,c.player.y,c.player.half_size=p.x,224-p.y,math.max(p.a or 0,p.b or 0)
    c.mode=p.death and p.death>0 and 2 or 1;c.blocked=p.dialog or p.lock
    c.status.current=math.max(1,p.protect or 0)
    return c,p
end
local function project_hit(m,result,hazard)
    if result==1 then
        local _,p=project_proxy(m)
        p.class.colli(p,hazard)
    end
    return result
end
function M.ensure()
    local m=M.active
    if m and IsValid(m.owner)then return m end
    m={text_state=R.new(ran:Int(0,65535)),scene_state=R.new(0),scene_events={},player_events={}}
    m.proxy={player={},status={current=0},flags=0}
    m.idle=S.new('stage01',{event=function()return true end,player=function()return{0,400}end,
        collision=function()return 0 end,laser_collision=function()return 0 end,damage=function(_,_,n)return n end,
        gauge=function()return 0 end,character=function()return 0 end},m)
    if not Owner then
        Owner=Class(object,{
            init=function(o,state)o.session=state;o.group,o.layer,o.colli,o.bound=GROUP.GHOST,LAYER.PLAYER,false,false end,
            frame=function(o)
                local state=o.session
                if state.controller and not current(state)then C.update(state.controller,keys(),state.idle,1);sync(state)end
            end,
            del=function(o)
                if o.session.controller then C.detach(o.session.controller)end
                M.stop(o.session)
                if M.active==o.session then M.active=nil end
            end,
        },true)
    end
    m.owner=New(Owner,m);M.active=m;return m
end
function M.spawn(state)
    local m=M.ensure();local machine=assert(NativePlayers.machine(42,lstg.var.native_player_id))
    m.controller=C.new(machine.selection,{random=R.adapter(m.text_state),animation_random=R.adapter(m.scene_state),
        scene=function()return current(m)and m.root.scene or m.idle end,blocked=function()return player and player.dialog or false end,
        event=function(name,c,...)return player_event(m,name,c,...)end},{power=state.power,lives=state.life})
    local p=C.attach(m.controller,m.owner);p.name=machine.name;player,lstg.player=p,p
    m.controller.player.touch_motion=dofile('mod/GAME/original/native_touch.lua').bind(p,128,0,224,m,'root')
    sync(m);return p
end
function M.start(case,options)
    local m=M.ensure();M.stop(m)
    options=options or {};local c=m.controller
    local file=string.format('stage%02d',case.chapter)
    local root
    local function copy_timer(t)return{current=t.current,previous=t.previous,fraction=t.fraction}end
    local saved=c and {lives=c.lives,power=c.player.power,gauge=c.gauge,score=lstg.var.score or 0,
        mode=c.mode,time=copy_timer(c.time),status=copy_timer(c.status),aux=copy_timer(c.aux),x=c.player.x,y=c.player.y}
    m.hud=Hud.new(R.adapter(m.scene_state),R.adapter(m.text_state),{sound=function(id)E.sound(current(m),id,0)end})
    if c then
        m.items=Items.new(c,R.adapter(m.text_state),{event=function(name,...)
            local args={...}
            if name=='score'then lstg.var.score=args[1]
            elseif name=='sound'then E.sound(root,args[1],args[2])
            elseif name=='effect'then
                local owner=root or current(m)
                if owner then owner.scene.effects[#owner.scene.effects+1]={vm=OriginalANM.new(11,'bullet',args[1],nil,nil,owner.scene.scene_random),position={args[2],args[3],0}}end
            else error('TH11道具事件未接入：'..name)end
        end},case.difficulty)
        m.items.score=math.floor((lstg.var.score or 0)/10)
    end
    local phase;if not options.continuous then phase=case end
    root=E.create(file,case.entry,{difficulty=case.difficulty,text_state=m.text_state,scene_state=m.scene_state,
        phase=phase,background=true,audio=true,spawn={x=0,y=128,life=1000},
        player=function()if c then return{c.player.x,c.player.y}end;local _,p=project_proxy(m);return{p.x,224-p.y}end,
        gauge=function()return c and c.gauge or 0 end,
        special_active=function()return c and c.special_active and c.player.selection~=5 or false end,
        character=function()return case.character or c and c.player.selection or 0 end,
        dialogue_active=function()return not options.continuous and case.kind=='road'and root and root.scene.transition==0 end,
        damage=function(_,a,n)
            -- 原作SHT仍在原始伤害域；项目自机沿用既有六机体低速活跃TTK中位数换算。
            -- 随机模式的共用受伤桥已换算时不再重复。
            local run=lstg.var.rogue_run
            if c or not root or root.preparing or run and run.source_hp then return n end
            local amount=n/ProjectHP.scale.normal+(a.project_damage_remainder or 0)
            local integer=amount<0 and math.ceil(amount)or math.floor(amount)
            a.project_damage_remainder=amount-integer;return integer
        end,
        sample_damage=c and function(s,a)return C.sample_damage(c,a,s)end or nil,
        actor_updated=c and function(a)C.track(c,a)end or nil,
        collision=function(_,b)
            if not c and(not root or root.preparing)then return 0 end
            local control=c or project_proxy(m);local size=b.collision_size or b.definition.collision_size
            local result=b.collision_round and C.circle(control,b.x,b.y,size)or C.rectangle(control,b.x,b.y,size,size)
            if not c then return project_hit(m,result,b.carrier)end;return result
        end,
        laser_collision=function(_,l,...)
            if not c and(not root or root.preparing)then return 0 end
            local control=c or project_proxy(m);local result
            if c then result=C.laser(control,l,...)else local x,y,width,length=...;result=C.laser(control,l,x,y,width,length,true)end
            if not c then return project_hit(m,result,{group=GROUP.ENEMY_BULLET,x=l.x,y=224-l.y,colli=true,IsLaser=true})end;return result
        end,
        laser_probe=function(_,l,x,y,width,length)
            if not c and(not root or root.preparing)then return 0 end
            return C.laser(c or project_proxy(m),l,x,y,width,length,true)
        end,
        move_player=function(_,x,y)if c then C.move_to(c,x,y)else player.x,player.y=x,224-y end end,
        hud_frame=function(owner)Hud.update(m.hud,m,owner.scene,owner.scene.scale)end,
        before_frame=c and function(owner)
            c.cheat=lstg.var.cheat
            local input=keys()
            if owner.preparing then input={};c.status.current,c.status.fraction=600,600 end
            C.update(c,input,owner.scene,owner.scene.scale)
        end or nil,
        after_frame=function(owner)
            if not c and owner.preparing then return end
            for a in pairs(owner.scene.actors)do
                if not a.done and bit.band(a.flags,0x400022)==0 and a.contact_delay<=0 then
                    if c then C.contact(c,a)else project_hit(m,C.contact(project_proxy(m),a),a.carrier)end
                end
            end
            if m.items then Items.update(m.items,owner.scene.scale)end
            sync(m)
        end,
        event=function(...)return scene_event(m,...)end})
    m.root=root
    if phase and saved then
        -- 独立练习的预运行仅恢复原始敌机状态，不把此前强制击破的掉落、分数与残机带入所选卡。
        c.lives,c.player.power,c.gauge=saved.lives,saved.power,saved.gauge
        c.mode,c.time,c.status,c.aux=saved.mode,saved.time,saved.status,saved.aux
        C.move_to(c,saved.x,saved.y)
        C.Player.reset_options(c.player)
        m.items.slots,m.items.head,m.items.history_count,m.items.count={},0,0,0
        m.items.score,m.items.fragments,m.items.graze=math.floor(saved.score/10),0,0
        lstg.var.score=saved.score;sync(m)
    end
    if m.items then
        if not ItemLayer then ItemLayer=Class(object,{
            init=function(o,owner,items)o.owner,o.items=owner,items;o.group,o.layer,o.colli,o.bound=GROUP.GHOST,LAYER.ENEMY_BULLET+2,false,false end,
            frame=function(o)if not IsValid(o.owner)then object.RawDel(o)end end,
            render=function(o)SetViewMode('world');Items.draw(o.items)end,
        },true)end
        root.item_layer=New(ItemLayer,root,m.items)
    end
    return root
end
function M.stop(m)
    m=m or M.active;if not m then return end
    if current(m)then m.root.stopping=true;Del(m.root)end;m.root=nil
end
M.finished=F.finished
return M
