-- TH16 EnemyInf/EnemyData：原作时序的敌机、ECL、伤害与附属动画更新。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local Motion=dofile('mod/GAME/original/16/actor_motion.lua')
local Movement=dofile('mod/GAME/original/16/movement_commands.lua')
local State=dofile('mod/GAME/original/16/enemy_commands.lua')
local Objects=dofile('mod/GAME/original/16/object_commands.lua')
local Clearing=dofile('mod/GAME/original/16/clearing.lua')
local LaserPackets=dofile('mod/GAME/original/16/laser_packets.lua')
local Variables=dofile('mod/GAME/original/16/enemy_variables.lua')
local Logic=dofile('mod/GAME/original/16/enemy_logic.lua')
local G=dofile('mod/GAME/original/16/emitters.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local f=V.f32
local A={}
local function call(a,name,...)return assert(a.host[name],'TH16敌机宿主未接入：'..name)(...)end
local function vm(a,slot)return call(a,'vm',a,slot)end
local function script_host(a)
    return{difficulty=2^a.world.difficulty,lookup=a.host.lookup,scale=a.host.scale,
        read_global=function(_,id,kind)return Variables.read(a,id,kind,a.world,a.services)end,
        write_global=function(_,id,n,kind)return Variables.write(a,id,n,kind,a.world,a.services)end,
        command=function(v,row)return A.command(a,v,row)end}
end
function A.change(a,name,reason)
    a.vm=V.start(a.data,name,script_host(a));a.name=name
    if a.host.on_transition then a.host.on_transition(a,name,reason)end
    return V.step(a.vm,call(a,'scale'))and 0 or 1
end
function A.death_effect(a,tracked)
    if a.death_sound>=0 then call(a,'sound',a.death_sound,a.final_pos.pos.x)end
    if a.death_anm_script>=0 then
        local p=a.final_pos.pos;local hit=a.last_damage_pos
        local dx,dy=f(hit[1]-p.x),f(hit[2]-p.y);local angle=f(-math.pi/2)
        if not(f(f(.2)*f(.2))>f(f(dx*dx)+f(dy*dy)))then angle=f(math.atan2(f(p.y-hit[2]),f(p.x-hit[1])))end
        call(a,'death_animation',a,a.death_anm_index,a.death_anm_script,angle,tracked)
    end
end
function A.die(a)
    A.death_effect(a,true);State.drop(a,a.services)
    if a.chapter_count>0 and a.own_chapter==a.world.chapter then
        a.world.enemies_destroyed_in_chapter=bit.tobit(a.world.enemies_destroyed_in_chapter+a.chapter_count);a.chapter_count=0
    end
    if a.set_death~=''then
        a.vm=V.start(a.data,a.set_death,script_host(a));V.step(a.vm,0);a.set_death=''
    end
    if a.on_death_callback then call(a,'on_death_callback',a)end
    return 1
end
function A.func_set(a,index)
    if index==1 then
        local pool=call(a,'bullet_pool');local radius=f(a.ecl_float_vars[0]*a.ecl_float_vars[0]);local player=a.world.player.pos
        local b=pool.first
        while b do
            if b.tag==1 then
                local dx,dy=f(player.x-b.x),f(player.y-b.y)
                if radius>f(f(dx*dx)+f(dy*dy))then b.command_index,b.tag,b.ex_flags=8,2,0 end
            end
            b=b.next
        end
    elseif index==2 then
        local w=a.world;w.season_power=math.min(0,w.max_season_power);w.power=math.min(0,w.max_power)
        call(a,'repopulate_options');call(a,'update_season_gauge')
    else error('TH16未知敌机每帧回调：'..index)end
    return 0
end
function A.extra_damage(a,damage)
    if a.func_from_ecl_flag_ext_dmg==1 then
        local stored=tonumber(a.ecl_int_vars[3]);if stored>0 then a.ecl_int_vars[3]=0;return bit.tobit(damage+stored)end
        return damage
    end
    assert(a.func_from_ecl_flag_ext_dmg==2)
    local visual=vm(a,1);if not visual then return damage end
    local p=a.final_pos.pos;local pos={x=p.x,y=f(p.y+24),z=p.z}
    local size={f(visual.scale[1]*192),f(visual.scale[2]*32)}
    local bar=call(a,'damage_at',a,pos,size,visual.rotation[3],0,false,2)
    pos.y=f(pos.y+32);local circle=call(a,'damage_at',a,pos,nil,0,48,false,3)
    return bit.tobit(bit.tobit(damage+bar)+circle)
end
function A.new(data,name,world,host,spawn)
    spawn=spawn or {};local a=State.new();a.data,a.world,a.host,a.name=data,assert(world),assert(host),name
    a.id=assert(spawn.id);a.parent_enemy_id=spawn.parent_enemy_id or 0;a.score_reward=spawn.score_reward or 0
    a.life.current,a.life.maximum=spawn.life or 0,spawn.life or 0;a.drops.main_type=spawn.item_drop or 0
    a.drops.extra_counts[15]=10;T.set(a.drop_season.bonus_timer,60);a.drop_season.max_time,a.drop_season.min_count=60,1
    local function enabled(value)return value==true or type(value)=='number'and bit.band(value,1)~=0 end
    a.flags_low=bit.bor(enabled(spawn.mirrored)and 0x80000 or 0,enabled(spawn.flag_4000000)and 0x4000000 or 0,(spawn.life or 0)>=1000 and 0x40000000 or 0)
    local pos=spawn.pos or{x=0,y=0,z=0};a.abs_pos.pos.x,a.abs_pos.pos.y,a.abs_pos.pos.z=pos.x,pos.y,pos.z or 0
    T.set(a.set_invuln,2);a.own_chapter=world.chapter
    for i=0,3 do a.ecl_int_vars[i]=spawn.ecl_int_vars and spawn.ecl_int_vars[i]or 0 end
    for i=0,7 do a.ecl_float_vars[i]=spawn.ecl_float_vars and spawn.ecl_float_vars[i]or 0 end
    a.anm_ids,a.anm_pos_array,a.anm_parent_slot={},{},{}
    for i=0,15 do a.anm_ids[i]=0;a.anm_pos_array[i]={0,0,0};a.anm_parent_slot[i]=-1 end
    a.anm_slot_0_anm_index,a.anm_slot_0_script,a.selected_anm_index=0,0,0;a.slowdown=0
    a.services={};for k,value in pairs(host)do a.services[k]=value end
    a.services.transition=function(_,sub,reason)return A.change(a,sub,reason)end
    a.services.die=function()return A.die(a)end
    a.services.main_vm=function()return vm(a,0)end
    a.services.extra_damage=function(_,damage)return A.extra_damage(a,damage)end
    a.services.func_set=function(_,index)return A.func_set(a,index)end
    a.services.death_effect=function()return A.death_effect(a,false)end
    a.services.sample_damage=function(_,no_score)
        local rect=bit.band(a.flags_low,0x1000)~=0
        return call(a,'damage_at',a,a.final_pos.pos,rect and a.hurtbox_size or nil,rect and a.rotation or 0,rect and 0 or f(a.hurtbox_size[1]*.5),no_score,1)
    end
    a.guns=G.new({difficulty=world.difficulty,rank=function()return world.rank end,
        position=function()return a.final_pos.pos end,emit=function(record,strings)return call(a,'emit',a,record,strings)end})
    a.vm=V.start(data,name,script_host(a));return a
end
function A.command(a,v,row)
    -- 原始41DCB0的902走422AB6空分支，六面MainFront保留此发布版声明。
    if row.op==902 then return true end
    if Movement.command(a,v,row,call(a,'scale'),a.services)or G.command(a.guns,v,row)then return true end
    if LaserPackets.command(a,v,row,a.world,a.services)then return true end
    local result=State.command(a,v,row,a.world,a.services)
    if result then
        if row.op==514 and a.host.on_phase then a.host.on_phase(a,v,row)end
        if(row.op==522 or row.op==528 or row.op>=537 and row.op<=539)and a.host.on_spell_command then a.host.on_spell_command(a,v,row)end
        return result
    end
    result=Objects.command(a,v,row,a.world,a.services);if result then return result end
    result=Clearing.command(a,v,row,a.world,a.services);if result then return result end
    return call(a,'command',a,v,row)
end
local function update(a)
    if bit.band(a.flags_low,0x40000)~=0 then return 0 end
    a.flags_low=bit.bor(a.flags_low,0x40000)
    local motion_host={camera_delta=a.host.camera_delta,direction=a.host.direction,
        main_vm=function()local visual=vm(a,0);return visual and{scale=visual.scale,size=visual.sprite_size}end}
    if Motion.step(a,call(a,'scale'),motion_host)~=0 then return -1 end
    if not V.step(a.vm,call(a,'scale'))then return -1 end
    if a.func_from_ecl_func_set and A.func_set(a,a.func_from_ecl_func_set)~=0 then return -1 end
    if Logic.step(a,a.world,a.services)~=0 then return -1 end
    call(a,'update_fog',a)
    for i=0,13 do
        local visual=vm(a,i)
        if visual then
            local p=a.final_pos.pos;local offset=a.anm_pos_array[i]
            if bit.band(a.flags_low,0x4000000)==0 then
                local pos={f(offset[1]+p.x),f(offset[2]+p.y),f(offset[3]+p.z)}
                local parent=a.anm_parent_slot[i]>=0 and vm(a,a.anm_parent_slot[i])or nil
                if parent then for axis=1,3 do pos[axis]=f(pos[axis]+parent.pos[axis])end end
                visual.entity_pos=pos
                if bit.band(visual.flags_hi,128)~=0 then
                    visual.rotation[3]=f(math.atan2(a.final_pos.velocity.y,a.final_pos.velocity.x));visual.flags_lo=bit.bor(visual.flags_lo,4);a.rotation=visual.rotation[3]
                end
            else visual.entity_pos={tonumber(p.x),tonumber(p.y),tonumber(p.z)}end
        end
    end
    local scale=call(a,'scale')
    if a.set_invuln.current>0 then T.decrement(a.set_invuln,scale)end
    if a.no_hitbox_dur.current>0 then T.decrement(a.no_hitbox_dur,scale)end
    T.tick(a.time_alive,scale);T.tick(a.time_in_ecl,scale)
    if a.drop_season.bonus_timer.current>0 then T.decrement(a.drop_season.bonus_timer,scale)end
    return 0
end
function A.update(a)
    if a.slowdown<=0 then
        if bit.band(a.flags_high,1)~=0 then for i=0,15 do local visual=vm(a,i);if visual then visual.slowdown=0 end end end
        return update(a)
    end
    local speed=call(a,'scale');call(a,'set_scale',math.max(0,math.min(1,f(speed-f(a.slowdown*speed)))))
    for i=0,15 do local visual=vm(a,i);if visual then visual.slowdown=a.slowdown end end
    local ok,result=pcall(update,a);call(a,'set_scale',speed);if not ok then error(result)end
    a.flags_high=bit.bor(a.flags_high,1);return result
end
function A.initial_tick(a)
    A.update(a);a.death_sound=bit.band(a.id,1)+3
    if a.death_anm_script==0 then
        local scripts={[5]=40,[25]=40,[53]=40,[79]=40,[15]=52,[91]=52,[10]=48,[56]=48,[83]=48,[30]=58,[35]=57,[40]=56}
        a.death_anm_script=a.anm_slot_0_anm_index==2 and(scripts[a.anm_slot_0_script]or 44)or 44;a.death_anm_index=1
    end
    return a
end
return A
