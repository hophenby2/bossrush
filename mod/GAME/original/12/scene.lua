-- TH12原始程序、敌机链和动态ANM注册表；弹幕/自机/特殊系统由本作宿主明确提供。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local Actor=dofile('mod/GAME/original/12/actor.lua')
local Random=dofile('mod/GAME/original/12/random.lua')
local Generated=dofile('mod/GAME/original/12/anm_generated.lua')
local Bullets=dofile('mod/GAME/original/12/bullets.lua')
local Lasers=dofile('mod/GAME/original/12/lasers.lua')
local Callbacks=dofile('mod/GAME/original/12/callbacks.lua')
local Contact=dofile('mod/GAME/original/12/actor_contact.lua')
local colors=dofile('mod/GAME/original/12/system_tables.lua').record_colors
local f=V.f32
local A=OriginalANM
local S={}
local function copy(v)local r={};for i,n in ipairs(v)do r[i]=n end;return r end
local function load(file,programs,loaded)
    file=file:gsub('%.ecl$','');if loaded[file]then return loaded[file]end
    local data=dofile('mod/GAME/original/12/ecl/'..file..'.lua');loaded[file]=data
    for name,body in pairs(data.programs)do assert(not programs[name],'TH12子程序名字重复：'..name);programs[name]=body end
    for _,include in ipairs(data.includes)do load(include,programs,loaded)end
    return data
end
local function external(s,name,...)return assert(s.host.event,'TH12场景事件未接入：'..name)(name,...)end
local function aim(player,position)
    local dx,dy=f(player[1]-position[1]),f(player[2]-position[2])
    return dx==0 and dy==0 and f(math.pi/2)or f(math.atan2(dy,dx))
end
local function read(s,a,id,kind)
    local p=assert(s.host.player)();local boss=s.boss_slots[0]
    if id==-10000 then local n=s.text_random:U32();return kind=='i'and bit.tobit(n)or f(n)end
    if id==-9999 then return s.text_random:Float(0,1)end
    if id==-9987 then return s.text_random:Float(-1,1)end
    if id==-9998 then return s.text_random:Float(-math.pi,math.pi)end
    if id==-9991 or id==-9965 then return p[1]end
    if id==-9990 or id==-9964 then return p[2]end
    if id==-9989 then return aim(p,a.world.position)end
    if id==-9956 then return aim(p,a.local_motion.position)end
    if id==-9955 then return aim(p,a.offset.position)end
    if id==-9958 then return f(math.atan2(a.world.velocity[2],a.world.velocity[1]))end
    if id==-9963 or id==-9962 then
        if kind=='f'and not boss then return id==-9963 and 0 or 128 end
        return assert(boss,'TH12整数位置读取缺少Boss').world.position[id==-9963 and 1 or 2]
    end
    if id==-9961 then return assert(a.animations[0],'TH12动画脚本读取缺少VM').id end
    if id==-9960 then return assert(s.host.rank,'TH12 rank读取未接入')()end
    if id>=-9949 and id<=-9947 then return s.integers[id]end
    if id==-9946 then return s.count end
    if id==-9945 then return assert(s.host.character,'TH12机体路由未接入')()end
    if id==-9944 then
        local dx,dy=a.world.position[1]-p[1],a.world.position[2]-p[2];return f(math.sqrt(f(dx*dx+dy*dy)))
    end
    if id>=-9943 and id<=-9940 then return tonumber(assert(boss).integers[id+9943])end
    if id>=-9939 and id<=-9936 then return tonumber(assert(boss).reals[id+9939])end
    if id==-9931 then return s.last_spawn_id end
    if id==-9930 then return assert(s.host.power,'TH12原始威力读取未接入')()end
    return assert(s.host.read_global,'TH12场景全局未接入：'..id)(s,a,id,kind)
end
local function register(s,vm)
    local node={vm=vm,previous=s.animation_tail}
    if s.animation_tail then s.animation_tail.next=node else s.animation_head=node end
    s.animation_tail=node;s.animation_nodes[vm]=node
end
local function context(s,origin,layer)
    return{dynamic=true,origin=origin,default_layer=layer,primary_random=s.primary_random,text_random=s.text_random,
        scale=function()return s.actor_host.scale end,
        global_read=function(id)return assert(s.host.animation_global,'TH12动画场景坐标未接入')(id)end,
        frame_uv=function(...)return assert(s.host.frame_uv,'TH12动画屏幕UV未接入')(...)end,
        register=function(vm)register(s,vm)end}
end
local function animation(s,a,slot,file,script,metrics)
    local old=a.animations[slot]
    if old then S.release_animation(s,old)end
    if script<0 then a.animations[slot]=nil;return end
    local archive=type(file)=='string'and file or assert(s.archives[file],'TH12动画档案槽未绑定：'..file)
    local vm=A.new(12,archive,script,nil,nil,s.primary_random,nil,context(s,a.world.position,7+a.enabled))
    a.animations[slot]=vm
    if slot==0 and metrics then
        local sprite=vm.sprite and A.sprite_info(vm)
        if sprite then a.hit_width,a.hit_height=f(sprite[5]*vm.scale[2]),f(sprite[4]*vm.scale[1])end
    end
    return vm
end
function S.release_animation(s,vm)
    vm.native_deleted,vm.visible=true,false
    for _,child in ipairs(vm.children)do if child.related then S.release_animation(s,child)end end
end
function S.animation_context(s,origin,layer,embedded)
    -- 工厂的空位置写 offset={0,0,0}；换算成世界坐标是{-224,-16,0}。
    -- 内嵌 VM 仍由拥有者的 Draw 参数提供位置。
    if not embedded and not origin then origin={-224,-16,0}end
    local c=context(s,origin,layer)
    if embedded then c.dynamic=false;c.register_children,c.register=c.register,nil end
    return c
end
local function events(s,name,a,...)
    local args={...};s.event_counts[name]=(s.event_counts[name]or 0)+1
    if name=='animation'then animation(s,a,unpack(args))
    elseif name=='animation_interrupt'then local vm=a.animations[args[1]];if vm then A.signal(vm,args[2])end
    elseif name=='animation_rotation'then local vm=a.animations[args[1]];if vm then vm.rotation[3]=args[2]end
    elseif name=='animation_scale'then local vm=a.animations[args[1]];if vm then vm.scale={args[2],args[3]}end
    elseif name=='animation_bounds'then
        local vm=a.animations[0]
        if vm and vm.native_deleted then a.animations[0]=nil
        elseif vm and vm.sprite then
            local sprite=assert(A.sprite_info(vm),string.format('TH12动画精灵缺失：%s/%s sprite=%s pc=%s time=%s',vm.data.archive,vm.id,vm.sprite,vm.pc,vm.time))
            a.hit_width,a.hit_height=math.abs(f(sprite[5]*vm.scale[2])),math.abs(f(sprite[4]*vm.scale[1]))
        end
    elseif name=='visibility'then for _,vm in pairs(a.animations)do vm.visible=args[1]end
    elseif name=='animation_effect'then
        local file,script,op,theta=unpack(args);local origin=op==264 and{-224,-16,0}or a.world.position
        local vm=A.new(12,assert(s.archives[file]),script,nil,nil,s.primary_random,nil,context(s,origin,9))
        if theta then vm.rotation[3]=theta end
        if op==272 then vm.follow=true end
    elseif name=='boss_slot'then
        if args[1]<0 then local slot=args[2];if s.boss_slots[slot]==a then s.boss_slots[slot]=nil end
        else s.boss_slots[args[1]]=a end
    elseif name=='slot'then
        if a.index==0 then
            local program=a.vm.main.name
            if not a.phase or a.phase.finished or a.phase.program~=program then
                if a.phase and not a.phase.finished then a.phase.finished=true;a.phase.reason='initialization';a.phase.ended=s.frame end
                a.phase={program=program,actor=a,started=s.frame,slots={},finished=false};s.phase_history[#s.phase_history+1]=a.phase
            end
            a.phase.slots[args[1]]={life=args[2],time=args[3],next=args[4]}
        end
        return external(s,name,a,unpack(args))
    elseif name=='transition'then
        if a.phase and not a.phase.finished then a.phase.finished=true;a.phase.reason=a.reason;a.phase.ended=s.frame end
        return external(s,name,a,unpack(args))
    elseif name=='clear_actors'or name=='clear_actor_group'then
        local node=s.head
        while node do
            local actor=node.actor;local next=node.next
            if(name~='clear_actor_group'or actor.unknown234==args[1])and(bit.band(actor.flags,0x6004a0)==0 or bit.band(actor.flags,0x100)~=0)then
                if actor.death_script and actor.death_script>=0 then
                    A.new(12,assert(s.archives[actor.death_file]),actor.death_script,nil,nil,s.primary_random,nil,context(s,actor.world.position,4))
                end
                actor.flags=bit.bor(actor.flags,0x1000000)
            end
            node=next
        end
        return external(s,name,a,unpack(args))
    elseif name=='contact'then
        Contact.contact(a,function(p,r)return assert(s.host.actor_contact,'TH12 敌机圆形接触宿主未接入')(s,a,'circle',p,r)end,
            function(p,theta,w,h)return assert(s.host.actor_contact,'TH12 敌机旋转接触宿主未接入')(s,a,'rotated',p,theta,w,h)end,
            function()external(s,'actor_graze',a)end)
    elseif name=='after_update'then
        if bit.band(a.flags,0x80000)~=0 then
            local direction=a.world.velocity[1]< -f(.03)and-1 or a.world.velocity[1]>f(.03)and 1 or 0
            if direction~=a.direction then
                local old=a.direction;local offset=old==-1 and 3-(direction~=0 and 1 or 0)or old==0 and(direction~=-1 and 1 or 0)+1 or(direction~=0 and 1 or 4)
                local vm=assert(a.animations[0]);a.direction=direction
                animation(s,a,0,vm.data.archive,a.script_base+offset,false)
            end
        end
        for slot=0,13 do local vm=a.animations[slot]
            if vm and vm.native_deleted then a.animations[slot]=nil
            elseif vm then
                local p=a.animation_offsets[slot];local position={f(a.world.position[1]+p[1]),f(a.world.position[2]+p[2]),f(a.world.position[3]+p[3])}
                local parent=a.animation_parents[slot]
                if parent>=0 then local owner=assert(a.animations[parent]);for n=1,3 do position[n]=f(position[n]+owner.position[n])end end
                if bit.band(a.flags,0x2000000)~=0 then
                    vm.native_origin={f(a.world.position[1]-224),f(a.world.position[2]-16),a.world.position[3]}
                else
                    vm.native_origin=position
                    if vm.follow then vm.rotation[3]=a.world.angle end
                end
            end
        end
        return external(s,name,a,unpack(args))
    elseif name=='scene_transition'then s.transition=args[1];return external(s,name,a,unpack(args))
    elseif name=='clear_radius'then
        Bullets.clear(s.bullets,a.world.position,args[1],args[2],args[3],s.spell_active and s.spell_phase>=96 and s.spell_phase<=99)
        Lasers.clear_radius(s.lasers,a.world.position,args[1],args[2],true)
        return external(s,name,a,unpack(args))
    elseif name=='clear_rectangle'then
        Bullets.mark_rectangle(s.bullets,s.record_rectangle.center,s.record_rectangle.size,args[1],s.spell_active and s.spell_phase>=96 and s.spell_phase<=99)
        return external(s,name,a,unpack(args))
    elseif name=='mark_lasers'then Lasers.mark(s.lasers)
    elseif name=='master_flag'then s.master_flag=args[1]
    elseif name=='hud_flag'then s.master_flag=args[1];return external(s,name,a,unpack(args))
    elseif name=='clock'then s.clock_seconds,s.clock_fraction=args[1],args[2];return external(s,name,a,unpack(args))
    elseif name=='stage_setting'then if s.stage_setting~=args[1]then s.stage_progress=0 end;s.stage_setting=args[1];return external(s,name,a,unpack(args))
    else return external(s,name,a,unpack(args))end
    return true
end
function S.new(file,host,options)
    options=options or {};local programs,loaded={},{};local main=load(file,programs,loaded)
    local s={host=assert(host),main=main,loaded=loaded,data={game=12,programs=programs},archives={[0]='bullet'},actors={},boss_slots={},
        integers={[-9949]=0,[-9948]=0,[-9947]=0},count=0,next_spawn_id=0,last_spawn_id=0,frame=0,scale=1,clock_seconds=-1,clock_fraction=0,
        animation_nodes={},phase_history={},event_counts={},record_rectangle={center={0,0,0},size={0,0,0}},
        -- 原EXE 430BE0的游戏相机0；270/271只读取这里的XY，不读取STD相机2。
        actor_camera={position={0,0,1000},delta={0,0,0}}}
    for index,name in ipairs(main.anim)do s.archives[index]=name:gsub('%.anm$','')end
    s.text_state=options.text_state or Random.new(options.seed or 0);s.primary_state=options.primary_state or Random.new(options.scene_seed or 0)
    s.text_random,s.primary_random=Random.adapter(s.text_state),Random.adapter(s.primary_state)
    local embedded=context(s,nil,0);embedded.dynamic=false;embedded.register_children,embedded.register=embedded.register,nil
    s.bullets=Bullets.new({random=s.primary_random,random32=function()return s.text_random:U32()end,animation_context=embedded,
        player=host.player,aim=function(b)return aim(assert(host.player)(),{b.x,b.y,b.z})end,
        collision=function(b)return assert(host.bullet_collision,'TH12子弹碰撞宿主未接入')(s,b)end,
        event=function(name,...)
            if name=='release_animation'then S.release_animation(s,...)
            elseif name=='clear_effect'then local b,script=...;A.new(12,'bullet',script,nil,nil,s.primary_random,nil,context(s,{b.x,b.y,b.z},23))
            elseif name=='rectangle_effect'then
                local b,script=...;local vm=A.new(12,'bullet',script,nil,nil,s.primary_random,nil,context(s,{b.x,b.y,b.z},23))
                local sprite=b.vm and A.sprite_info(b.vm)
                if sprite then
                    local table=colors[sprite[4]<=16 and'small'or sprite[4]<=32 and'medium'or'large']
                    local color=assert(table[b.color+1],'TH12 矩形消弹颜色索引越界')
                    vm.alpha[1]=bit.rshift(color,24);vm.color={bit.band(bit.rshift(color,16),255),bit.band(bit.rshift(color,8),255),bit.band(color,255)}
                end
            elseif name=='delete'then local b=...;S.release_animation(s,b.vm)
            end
            return external(s,'bullet_'..name,...)
        end})
    s.lasers=Lasers.new({random=s.primary_random,animation_context=embedded,player=host.player,
        aim=function(l)return aim(assert(host.player)(),{l.x,l.y,l.z})end,
        boss=function()local a=s.boss_slots[0];return a and a.world.position end,
        collision=function(...)return assert(host.laser_collision,'TH12激光碰撞宿主未接入')(s,...)end,
        emit=function(r)return Bullets.emit(s.bullets,r)end,
        event=function(name,...)
            if name=='release_animation'then S.release_animation(s,...)
            elseif name=='clear_effect'then local l,at,script=...;A.new(12,'bullet',script,nil,nil,s.primary_random,nil,context(s,at,23))end
            return external(s,'laser_'..name,...)
        end})
    s.actor_host={scale=1,difficulty=assert(options.difficulty),lookup=function(_,name)return programs[name]end,random=s.text_random,
        rank=assert(host.rank),player=assert(host.player),
        scene_delta=host.scene_delta or function()return s.actor_camera.delta end,
        scene_offset=host.scene_offset or function()return s.actor_camera.position end,project=host.project,
        boss=function(index)return s.boss_slots[index]end,spawn=function(name,spawn)return S.spawn(s,name,spawn)end,
        event=function(name,a,...)return events(s,name,a,...)end,
        emit=function(a,record)Bullets.emit(s.bullets,record,a.bullet_cutoff);if host.emit then return host.emit(s,a,record)end end,
        sample_damage=function(a)
            if host.before_damage then host.before_damage(s,a)end
            local damage=Contact.damage(a,function(x,y,w,h)return assert(host.sample_damage,'TH12自机伤害采样未接入')(s,a,x,y,w,h)end)
            if damage~=0 then return assert(host.adjust_damage,'TH12 对象受伤状态修正未接入')(s,a,damage)end
            return 0
        end,
        actor_callback=function(a,id)
            local value=Callbacks.update(s,a,id);if value~=nil then return value end
            return assert(host.actor_callback,'TH12原生对象回调未接入')(s,a,id)
        end,
        command=function(a,v,row)
            if Lasers.command(s.lasers,a,v,row)then return true end
            return assert(host.command,'TH12原生对象指令未接入：'..row.op)(s,a,v,row)
        end,
        dialogue_active=host.dialogue_active,retention_value=host.retention_value,
        actor_exists=function(id)for a in pairs(s.actors)do if a.id==id then return true end end;return false end,
        actor_by_id=function(id)for a in pairs(s.actors)do if a.id==id then return a end end end,
        read_global=function(a,id,kind)return read(s,a,id,kind)end,
        write_global=function(a,id,n,kind)
            if kind=='i'and id>=-9949 and id<=-9947 then s.integers[id]=n;return true end
            local boss=s.boss_slots[0]
            if kind=='i'and id>=-9943 and id<=-9940 then assert(boss).integers[id+9943]=n;return true end
            if kind=='f'and id>=-9939 and id<=-9936 then assert(boss).reals[id+9939]=n;return true end
            return assert(host.write_global,'TH12场景全局目标未接入：'..id)(s,a,id,n,kind)
        end}
    return s
end
function S.spawn(s,name,spawn)
    local a=Actor.new(s.data,name,s.actor_host,spawn);Actor.update(a)
    a.id=s.next_spawn_id;s.last_spawn_id=a.id;s.next_spawn_id=(s.next_spawn_id+1)%4294967296;if s.next_spawn_id==0 then s.next_spawn_id=1 end
    a.death_sound,a.death_script,a.death_file=a.id%2+3,84,0
    if a.saved_file==1 then a.death_script=({[0]=84,[54]=84,[5]=81,[55]=81,[15]=90,[57]=90,[10]=87,[56]=87})[a.saved_script]or 84 end
    local node={actor=a,previous=s.tail};if s.tail then s.tail.next=node else s.head=node end;s.tail=node
    s.actors[a]=node;s.count=bit.tobit(s.count+1);external(s,'spawn',a);return a
end
function S.update_animations(s)
    local node=s.animation_head
    while node do
        local vm,next=node.vm,node.next
        if not vm.native_deleted and vm.native_update and vm.native_update(vm,s.scale)then S.release_animation(s,vm)end
        if not vm.native_deleted and vm.generated_blob then Generated.update(vm)end
        if not vm.native_deleted then A.step(vm,s.scale)end
        if vm.native_deleted or vm.finished then
            S.release_animation(s,vm)
            if node.previous then node.previous.next=node.next else s.animation_head=node.next end
            if node.next then node.next.previous=node.previous else s.animation_tail=node.previous end
            s.animation_nodes[vm]=nil
        end
        node=next
    end
end
function S.update(s)
    s.scale=s.actor_host.scale or 1;local node=s.head
    while node do
        local a,next=node.actor,node.next
        if bit.band(a.flags,0x1000000)~=0 then a.done=true
        elseif not a.done then Actor.update(a)end
        if a.done then
            for _,vm in pairs(a.animations)do S.release_animation(s,vm)end
            for slot,boss in pairs(s.boss_slots)do if boss==a then s.boss_slots[slot]=nil end end
            if node.previous then node.previous.next=node.next else s.head=node.next end
            if node.next then node.next.previous=node.previous else s.tail=node.previous end
            s.actors[a]=nil;s.count=bit.tobit(s.count-1);external(s,'remove',a)
        else a.flags=bit.band(a.flags,bit.bnot(0x20000))end
        node=next
    end
    s.scale=f(s.actor_host.scale or 1);s.frame=s.frame+1
end
function S.draw(s)
    local rows={};for vm in pairs(s.animation_nodes)do if not vm.native_deleted then rows[#rows+1]=vm end end
    table.sort(rows,function(a,b)local x,y=a.render_layer or 0,b.render_layer or 0;return x<y or x==y and a.draw_sequence<b.draw_sequence end)
    for _,vm in ipairs(rows)do
        if vm.native_draw then vm.native_draw(vm)else A.draw_vm(vm,0,0)end
    end
end
function S.update_bullets(s)Bullets.update(s.bullets,s.scale)end
function S.draw_bullets(s)Bullets.draw(s.bullets)end
function S.update_lasers(s)Lasers.update(s.lasers,s.scale)end
function S.draw_lasers(s)Lasers.draw(s.lasers)end
return S
