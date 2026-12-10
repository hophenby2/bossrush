-- TH11场景调度与原始对象宿主；所有文件来自发行包内的离线数据。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local A=dofile('mod/GAME/original/11/actor.lua')
local B=dofile('mod/GAME/original/11/bullets.lua')
local L=dofile('mod/GAME/original/11/lasers.lua')
local C=dofile('mod/GAME/original/11/callbacks.lua')
local R=dofile('mod/GAME/original/11/random.lua')
local Q=dofile('mod/GAME/original/11/clearing.lua')
local Mesh=dofile('mod/GAME/original/11/mesh.lua')
local Spell=dofile('mod/GAME/original/11/spell.lua')
local Screen=dofile('mod/GAME/original/11/screen_effects.lua')
local f=V.f32
local S={}
-- SecondaryPlayerControllerHelpers.cpp：重合时仍返回朝下角，不能使用atan2(0,0)。
local function aim(player,x,y)
    local dx,dy=f(player[1]-x),f(player[2]-y)
    return dx==0 and dy==0 and f(1.5707964)or f(math.atan2(dy,dx))
end
local function loadPrograms(file,programs,loaded)
    if loaded[file]then return loaded[file]end
    local data=dofile('mod/GAME/original/11/ecl/'..file:gsub('%.ecl$','')..'.lua')
    loaded[file]=data
    -- Install将后加载的同名子程序插在已有名字之前，二分查找不支持有歧义的重复名。
    for name,program in pairs(data.programs)do assert(not programs[name],'TH11子程序名字重复：'..name);programs[name]=program end
    for _,include in ipairs(data.includes)do loadPrograms(include,programs,loaded)end
    return data
end
local function external(s,name,...)
    assert(s.host.event,'TH11场景缺少事件接口：'..name)
    return s.host.event(name,...)
end
local function animation(s,a,slot,file,script,walking,metrics,save)
    if script<0 then a.animations[slot]=nil;return end
    local archive=type(file)=='string'and file or assert(s.archives[file],'TH11动画文件索引未绑定：'..file)
    local vm=OriginalANM.new(11,archive,script,nil,nil,s.scene_random)
    vm.render_layer=slot==0 and 7 or 6+a.enabled
    a.animations[slot]=vm
    if slot==0 then
        if metrics~=false then
            local sprite=vm.data.sprites[vm.sprite]
            a.hit_width,a.hit_height=sprite and f(sprite[5]*vm.scale[2])or 0,sprite and f(sprite[4]*vm.scale[1])or 0
        end
        if save~=false then a.saved_file,a.saved_script=file,script end
    end
    return vm
end
local function emitEvent(s,name,a,...)
    local args={...};s.event_counts[name]=(s.event_counts[name]or 0)+1
    if name=='animation'then animation(s,a,unpack(args))
    elseif name=='animation_interrupt'then local vm=a.animations[args[1]];if vm then OriginalANM.interrupt(vm,args[2])end
    elseif name=='animation_rotation'then local vm=a.animations[args[1]];if vm then vm.rotation[3]=args[2]end
    elseif name=='animation_effect'then
        local file,script,position,angle=unpack(args)
        local vm=OriginalANM.new(11,assert(s.archives[file]),script,nil,nil,s.scene_random)
        if angle then vm.rotation[3]=angle end
        s.effects[#s.effects+1]={vm=vm,position=position or {-224,-16,0}}
    elseif name=='boss_slot'then
        if a.previous_slot and s.boss_slots[a.previous_slot]==a then s.boss_slots[a.previous_slot]=nil end
        if args[1]>=0 then s.boss_slots[args[1]]=a;a.previous_slot=args[1]end
    elseif name=='slot'then
        if a.index==0 then
            local program=a.vm.main.name
            if not a.phase or a.phase.program~=program or a.phase.finished then
                if a.phase and not a.phase.finished then a.phase.finished=true;a.phase.ended=s.frame;a.phase.reason='initialization'end
                a.phase={program=program,actor=a,started=s.frame,slots={},finished=false}
                s.phase_history[#s.phase_history+1]=a.phase
            end
            a.phase.slots[args[1]]={life=args[2],time=args[3],next=args[4]}
        end
        return external(s,name,a,unpack(args))
    elseif name=='transition'then
        if a.phase and not a.phase.finished then a.phase.finished=true;a.phase.ended=s.frame;a.phase.reason=a.reason end
        if a.index==0 then
            local slots={}
            for i=0,7 do if a.slots[i].life>=0 then slots[i]={life=a.slots[i].life,time=a.slots[i].time,next=a.slots[i].life_script}end end
            a.phase={program=args[1],actor=a,started=s.frame,slots=slots,finished=false,transition_entry=true}
            s.phase_history[#s.phase_history+1]=a.phase
        end
        return external(s,name,a,unpack(args))
    elseif name=='screen_effect'then Screen.new(s,args[1],args[2],args[3]);return external(s,name,a,unpack(args))
    elseif name=='master_flag'then s.master_flag=args[1]%2
    elseif name=='clear_lasers'then L.clear(s.lasers,true,false);return external(s,name,a)
    elseif name=='mark_lasers'then L.mark(s.lasers)
    elseif name=='scene_transition'then s.transition=args[1];L.clear(s.lasers,false,false);return external(s,name,a,unpack(args))
    elseif name=='spell'then Spell.start(s,a,args[1],args[2],args[4]);return external(s,name,a,unpack(args))
    elseif name=='spell_end'then Spell.finish(s);return external(s,name,a)
    elseif name=='timeout'then Spell.invalidate(s,true);return external(s,name,a)
    elseif name=='spell_survival'then s.spell_flags=bit.bor(s.spell_flags or 0,8);return external(s,name,a)
    elseif name=='spell_animation_release'then Spell.release(s);return external(s,name,a)
    elseif name=='clear_actors'or name=='clear_actor_group'then
        local node=s.head
        while node do
            local b=node.actor;local flags=b.flags
            if (name~='clear_actor_group'or b.unknown11c==args[1])and not((bit.band(flags,0xa0)~=0 or bit.band(flags,0xc0400)~=0)and bit.band(flags,0x100)==0)then
                if b.death_script and b.death_script>=0 then
                    local vm=OriginalANM.new(11,s.archives[b.death_file],b.death_script,nil,nil,s.scene_random)
                    s.effects[#s.effects+1]={vm=vm,position={unpack(b.world.position)}}
                end
                b.flags=bit.bor(flags,0x200000)
            end
            node=node.next
        end
        s.frame=s.frame+1
        return external(s,name,a)
    elseif name=='mesh'then
        a.mesh=args[1]>0 and Mesh.new(17,17,false,s.scene_random)or nil
        return external(s,name,a,unpack(args))
    elseif name=='after_update'then
        if a.mesh then Mesh.actor(a.mesh,a,s.spell_phase);Mesh.step_vms(a.mesh,s.scale)end
        if bit.band(a.flags,0x10000)~=0 then
            local direction=a.world.velocity[1]< -f(.1)and -1 or a.world.velocity[1]>f(.1)and 1 or 0
            if direction~=a.direction then
                local script=a.direction==-1 and (direction~=0 and 2 or 3)or a.direction==0 and (direction==-1 and 1 or 2)or (direction~=0 and 1 or 4)
                a.direction=direction
                -- SecondaryActorUpdate的步行动画替换不调用HitDimensions，也不改Selection.savedScript。
                local file=assert(a.animations[0]).data.archive
                animation(s,a,0,file,a.script_base+script,false,false,false)
            end
        end
        for _,vm in pairs(a.animations)do OriginalANM.step(vm,s.scale)end
        assert(external(s,name,a)==true,'TH11外部对象更新未接入')
    elseif name=='clear_radius'then
        Q.radius(s,a.world.position,args[1],args[2],args[3],true)
        return assert(external(s,name,a,unpack(args))==true,'TH11范围消弹的道具/激光处理未接入')
    elseif name=='delete'or name=='death'or name=='outside'then
        if a.index>=0 and s.boss_slots[a.index]==a then s.boss_slots[a.index]=nil end
        return assert(external(s,name,a,unpack(args))==true,'TH11对象结束处理未接入')
    else return external(s,name,a,unpack(args))end
    return true
end
local function readGlobal(s,a,id,kind)
    -- SecondaryGlobalReads.cpp的整数分支没有这些浮点专用case，原作返回0。
    if kind=='i'and(id==-9998 or id==-9989 or id==-9956 or id==-9955)then return 0 end
    if id==-10000 then return kind=='i'and bit.tobit(R.next32(s.text_state))or f(R.next32(s.text_state))end
    if id==-9999 then return s.text_random:Float(0,1)end
    if id==-9987 then return s.text_random:Float(-1,1)end
    if id==-9998 and kind=='f'then return s.text_random:Float(-math.pi,math.pi)end
    if id==-9991 or id==-9965 then return assert(s.host.player)()[1]end
    if id==-9990 or id==-9964 then return assert(s.host.player)()[2]end
    if id==-9989 or id==-9956 or id==-9955 then
        local p=(id==-9989 and a.world or id==-9956 and a.local_motion or a.offset).position
        return aim(assert(s.host.player)(),p[1],p[2])
    end
    if id==-9958 then return f(math.atan2(a.world.velocity[2],a.world.velocity[1]))end
    if id==-9944 then local p=assert(s.host.player)();local dx,dy=f(a.world.position[1]-p[1]),f(a.world.position[2]-p[2]);return f(math.sqrt(f(dx*dx+dy*dy)))end
    if id>=-9949 and id<=-9947 then return s.integers[id]end
    if id==-9963 or id==-9962 then return assert(s.boss_slots[0],'TH11全局主Boss槽为空').world.position[id+9964]end
    local boss=s.boss_slots[0]
    if id>=-9943 and id<=-9940 then return tonumber(assert(boss).integers[id+9943])end
    if id>=-9939 and id<=-9936 then return tonumber(assert(boss).reals[id+9939])end
    if id==-9960 then return assert(s.host.gauge,'TH11灵力槽接口缺失')()end
    if id==-9945 then return assert(s.host.character,'TH11机体路由接口缺失')()end
    if id==-9946 then return s.frame end
    return assert(s.host.read_global,'TH11场景全局变量未接入：'..id)(s,a,id,kind)
end
function S.new(file,host,options)
    options=options or {}
    local programs,loaded={},{}
    local main=loadPrograms(file,programs,loaded)
    local s={host=assert(host),options=options,main=main,data={game=11,programs=programs},archives={[0]='bullet'},
        loaded=loaded,actors={},effects={},screen_effects={},camera_shake={0,0},boss_slots={},phase_history={},integers={[-9949]=0,[-9948]=0,[-9947]=0},frame=0,scale=1,event_counts={},head=nil,tail=nil,spawn_count=0}
    for i,archive in ipairs(main.anim)do s.archives[i]=archive:gsub('%.anm$','')end
    s.text_state=options.text_state or R.new(options.seed or 0);s.scene_state=options.scene_state or R.new(options.scene_seed or 0)
    s.text_random,s.scene_random=R.adapter(s.text_state),R.adapter(s.scene_state)
    s.field_vm=OriginalANM.new(11,'text',81,nil,nil,s.scene_random)
    s.actor_host={difficulty=options.difficulty or 3,player=host.player,boss=function(index)return s.boss_slots[index]end,
        dialogue_active=host.dialogue_active,
        lookup=function(v,name)return s.data.programs[name]end,random_angle=function()return s.text_random:Float(-math.pi,math.pi)end,
        emit=function(a,r)B.emit(s.bullets,r,a.bullet_cutoff)end,
        spawn=function(name,args)return S.spawn(s,name,args)end,
        read_global=function(a,id,kind)return readGlobal(s,a,id,kind)end,
        write_global=function(a,id,n,kind)
            if kind=='i'and id>=-9949 and id<=-9947 then s.integers[id]=n;return true end
            local boss=s.boss_slots[0]
            if kind=='i'and id>=-9943 and id<=-9940 then assert(boss).integers[id+9943]=n;return true end
            if kind=='f'and id>=-9939 and id<=-9936 then assert(boss).reals[id+9939]=n;return true end
            return host.write_global and host.write_global(s,a,id,n,kind)
        end,
        event=function(name,a,...)return emitEvent(s,name,a,...)end,
        damage=function(a,amount)
            local damage=assert(host.damage,'TH11自机伤害换算缺失')(s,a,amount)
            if bit.band(s.spell_flags or 0,0x21)==0x21 then damage=damage<0 and math.ceil(damage/7)or math.floor(damage/7)end
            return damage
        end}
    s.actor_host.actor_callback=function(a,id)return C.update(s,a,id)end
    if host.sample_damage then s.actor_host.sample_damage=function(a)return host.sample_damage(s,a)end end
    s.host.spawn_bullet_actor=function(_,a,b)
        -- 原EXE只读串0x494038，源符号g_SecondaryBulletActorScript。
        return S.spawn(s,'MBossCard2_at2',{x=b.x,y=b.y,z=b.z,life=10,score=-2,item=10,integers=a.integers,reals=a.reals})
    end
    s.actor_host.laser_command=function(a,v,row)return L.command(s.lasers,a,v,row)end
    s.lasers=L.new({random=s.text_random,boss=function()return s.boss_slots[0]end,
        aim=function(l)return aim(assert(host.player)(),l.x,l.y)end,
        collision=function(...)return assert(host.laser_collision,'TH11原作激光判定接口缺失')(s,...)end,
        probe=function(...)return assert(host.laser_probe,'TH11蓄力激光探测接口缺失')(s,...)end,
        event=function(name,...)return assert(external(s,'laser_'..name,...)==true,'TH11激光宿主事件未接入：'..name)end})
    s.bullets=B.new({random=s.text_random,random32=function()return R.next32(s.text_state)end,
        player=host.player,aim=function(b)return aim(assert(host.player)(),b.x,b.y)end,
        collision=function(b)return assert(host.collision,'TH11自机弹幕判定缺失')(s,b)end,
        event=function(name,...)return assert(external(s,'bullet_'..name,...)==true,'TH11弹幕宿主事件未接入：'..name)end})
    return s
end
function S.spawn(s,name,spawn)
    local a=A.new(s.data,name,s.actor_host,spawn)
    -- CreateSecondaryHostActor在链入表前当场运行一次；已更新标志由主调度器在遍历时清除。
    a.updated=true;A.update(a)
    if bit.band(a.flags,0x80000)~=0 then
        if a.effect.id==1 then a.effect.id=10 elseif a.effect.id==4 then a.effect.id=11 end
    end
    a.death_sound,a.death_script,a.death_file=s.spawn_count%2+2,0x51,0
    if a.saved_file==1 then
        if a.saved_script==5 or a.saved_script==0x32 then a.death_script=0x4e
        elseif a.saved_script==15 or a.saved_script==0x34 then a.death_script=0x57
        elseif a.saved_script==10 or a.saved_script==0x33 then a.death_script=0x54 end
    end
    s.spawn_count=s.spawn_count+1
    local node={actor=a,previous=s.tail}
    if s.tail then s.tail.next=node else s.head=node end;s.tail=node
    s.actors[a]=node
    assert(external(s,'spawn',a)==true,'TH11对象创建宿主未接入')
    return a
end
function S.update(s)
    s.scale=s.actor_host.scale or 1
    if s.spell_active then s.spell_age=f(s.spell_age+s.scale)end
    local node=s.head
    while node do
        local next=node.next;local a=node.actor
        if bit.band(a.flags,0x200000)~=0 then a.done=true;emitEvent(s,'delete',a)
        elseif not a.done and not a.updated then A.update(a)end
        a.updated=false
        if a.done then
            if node.previous then node.previous.next=node.next else s.head=node.next end
            if node.next then node.next.previous=node.previous else s.tail=node.previous end
            s.actors[a]=nil
            assert(external(s,'remove',a)==true,'TH11对象释放宿主未接入')
        end
        node=next
    end
    for i=#s.effects,1,-1 do local vm=s.effects[i].vm;OriginalANM.step(vm,s.scale);if vm.finished and not vm.visible then table.remove(s.effects,i)end end
    L.update(s.lasers,s.scale);B.update(s.bullets,s.scale);s.frame=s.frame+1
end
function S.drawActors(s)
    local rows={}
    for a in pairs(s.actors)do for _,vm in pairs(a.animations)do
        if bit.band(a.flags,0x20)==0 then rows[#rows+1]={vm=vm,actor=a}end
    end end
    table.sort(rows,function(a,b)local x,y=a.vm.render_layer or 0,b.vm.render_layer or 0;return x<y or x==y and a.vm.draw_sequence<b.vm.draw_sequence end)
    for _,row in ipairs(rows)do local p=row.actor.world.position;OriginalANM.draw(row.vm,p[1],224-p[2])end
    for _,effect in ipairs(s.effects)do local p=effect.position;OriginalANM.draw(effect.vm,p[1],224-p[2])end
end
function S.draw(s)S.drawActors(s);L.draw(s.lasers);B.draw(s.bullets)end
return S
