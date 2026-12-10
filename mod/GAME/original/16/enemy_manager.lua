-- TH16 EnemyManager：创建首帧、活动链、Boss槽、killAll及每帧共享状态。
local bit,ffi=require('bit'),require('ffi')
local V=dofile('mod/GAME/original/modern_vm.lua')
local Actor=dofile('mod/GAME/original/16/actor.lua')
local Objects=dofile('mod/GAME/original/16/object_commands.lua')
local Anm=dofile('mod/GAME/original/16/anm_manager.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local f=V.f32
local M={}
local function external(m,name,...)return assert(m.host[name],'TH16敌机管理器服务未提供：'..name)(...)end
function M.load(file)
    local files,programs={},{}
    local function load(name)
        name=name:gsub('%.ecl$','');if files[name]then return files[name]end
        local data=dofile('mod/GAME/original/16/ecl/'..name..'.lua');assert(data.game==16);files[name]=data
        for sub,body in pairs(data.programs)do assert(not programs[sub],'TH16子程序名字重复：'..sub);programs[sub]=body end
        for _,include in ipairs(data.includes)do load(include)end
        return data
    end
    local root=load(file);return{game=16,file=root.file,anim=root.anim,programs=programs,files=files}
end
function M.find(m,id)
    if id==0 then return end
    id=id%4294967296
    local a,last=m.first
    while a do last=a;if a.id%4294967296==id then return a end;a=a.next end
    return last
end
function M.alive(m,id)
    if id==0 then return 0 end
    id=id%4294967296
    local a=m.first;while a do if a.id%4294967296==id then return 1 end;a=a.next end;return 0
end
function M.boss(m,index)return M.find(m,assert(m.boss_ids[index],'TH16 Boss槽不存在'))end
function M.enemy_count(m)
    local count,a=0,m.first
    while a do if bit.band(a.flags_low,0x31)==0 and a.set_invuln.current<=0 then count=count+1 end;a=a.next end
    return count
end
function M.new(data,world,host)
    assert(world.animations,'TH16动画管理器尚未接入')
    local m={data=assert(data),world=assert(world),host=assert(host),ecl_int_vars=ffi.new('int32_t[4]'),ecl_float_vars=ffi.new('float[8]'),
        miss_count=0,bomb_count=0,can_still_capture_spell=0,boss_ids={},life_bar_hidden=0,enemy_limit=99999,
        next_enemy_id=1,last_enemy_id=0,enemy_count_real=0,time_in_stage=T.new(),damage_this_frame={[0]=0,[1]=0},et_protect_range=0,archives={[0]='bullet',[1]='effect'}}
    T.set(m.time_in_stage,0);for i=0,15 do m.boss_ids[i]=0 end
    for i,name in ipairs(data.anim or{})do
        assert(i<=4,'TH16敌机ANM声明超出四槽');m.archives[i+1]=name:gsub('%.anm$','');Anm.load(world.animations,m.archives[i+1])
    end
    world.manager=m;m.services={};for key,value in pairs(host)do m.services[key]=value end
    local h=m.services
    h.random=assert(host.safe_random,'TH16敌机安全随机源未接入')
    h.player_position=function()return world.player.pos end
    h.spawn=function(name,params)return M.spawn(m,name,params)end
    h.enemy=function(id)return M.find(m,id)end;h.enemy_alive=function(id)return M.alive(m,id)end
    h.boss=function(index)return M.boss(m,index)end;h.enemy_count=function()return M.enemy_count(m)end
    h.set_boss=function(a,index)assert(index>=0 and index<16);m.boss_ids[index]=a.id end
    h.clear_boss=function(index)m.boss_ids[index]=0 end
    h.archive=function(index)return assert(m.archives[index],'TH16敌机ANM槽未绑定：'..index)end
    h.vm=function(a,slot)return Objects.vm(a,slot,world.animations)end
    h.direction=function(a,dir,offset)return Objects.direction(a,dir,offset,world.animations,h)end
    h.visibility=function(a,shown)for i=0,15 do Anm.show_tree(h.vm(a,i),shown)end end
    h.replace_main=function(a,script)local replacement=Anm.replace(world.animations,a.anm_ids[0],script);if replacement then a.anm_ids[0]=replacement.manager_id end end
    h.restart=function(a,sub)
        if m.host.on_transition then m.host.on_transition(a,sub,'restart')end
        a.vm=V.start(a.data,sub,a.vm.main.host);a.name=sub
    end
    h.kill_all=function()M.kill(m)end;h.kill_group=function(group)M.kill(m,group)end;h.kill_all_no_death=function()M.kill(m,nil,true)end
    h.emit=function(a,record,strings)
        m.et_protect_range=a.et_protect_range;local ok,value=pcall(external,m,'emit',a,record,strings);m.et_protect_range=0
        if not ok then error(value)end;return value
    end
    return m
end
function M.spawn(m,name,params)
    params=params or{};local id=m.next_enemy_id;m.last_enemy_id=id;m.next_enemy_id=(id+1)%4294967296;if m.next_enemy_id==0 then m.next_enemy_id=1 end
    params.id=id;local a=Actor.new(m.data,name,m.world,m.services,params)
    Actor.initial_tick(a)
    a.previous=m.last
    if m.last then m.last.next=a else m.first=a end
    m.last=a;m.enemy_count_real=m.enemy_count_real+1
    if m.host.on_spawn then m.host.on_spawn(a)end
    return a
end
function M.remove(m,a)
    if a.next then a.next.previous=a.previous else m.last=a.previous end
    if a.previous then a.previous.next=a.next else m.first=a.next end
    a.previous,a.next=nil,nil
    if bit.band(a.flags_high,4)==0 then
        m.enemy_count_real=m.enemy_count_real-1
        if bit.band(a.flags_low,0x800000)~=0 then m.boss_ids[a.own_boss_id]=0 end
        for i=0,15 do Anm.delete_tree(Objects.vm(a,i,m.world.animations));a.anm_ids[i]=0 end
    end
    external(m,'delete_fog',a);a.deleted=true
    if m.host.on_delete then m.host.on_delete(a)end
end
function M.update(m)
    m.damage_this_frame[0],m.damage_this_frame[1]=0,0
    local a=m.first
    while a do
        local next=a.next
        if bit.band(a.flags_low,0x2000000)==0 and Actor.update(a)==0 then a.flags_low=bit.band(a.flags_low,bit.bnot(0x40000))
        else M.remove(m,a)end
        a=next
    end
    local player=m.world.player
    player.flags=player.damage_multiplier>f(1.01)and bit.bor(player.flags,32)or bit.band(player.flags,bit.bnot(32));player.damage_multiplier=1
    T.tick(m.time_in_stage,external(m,'scale'))
end
function M.kill(m,group,no_death)
    local a=m.first
    while a do
        local next=a.next
        if(bit.band(a.flags_low,0xc004a0)==0 or bit.band(a.flags_low,0x100)~=0)and(group==nil or a.kill_group==group)then
            a.drops.main_type=0;for i=0,16 do a.drops.extra_counts[i]=0 end;a.drops.area={32,32}
            a.last_damage_pos[1],a.last_damage_pos[2],a.chapter_count=0,192,0
            if no_death then a.set_death=''end
            Actor.die(a);a.flags_low=bit.bor(a.flags_low,0x2000000)
        end
        a=next
    end
    T.tick(m.time_in_stage,external(m,'scale'))
end
function M.stop(m)
    local a=m.first
    while a do local next=a.next;M.remove(m,a);a=next end
    for i=0,15 do m.boss_ids[i]=0 end
end
return M
