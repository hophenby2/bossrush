-- TH12 SecondaryActorConstruction/Globals/Thresholds/Instructions/StateUpdate。
-- 本作0x400000为Boss、0x800000为超时、0x20000为每帧更新门；不能套用TH11标志。
local ffi=require('ffi')
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local Motion=dofile('mod/GAME/original/12/actor_motion.lua')
local G=dofile('mod/GAME/original/12/emitters.lua')
local f=V.f32
local A={}
local function flag(a,n)return bit.band(a.flags,n)~=0 end
local function set(a,n,value)a.flags=value and bit.bor(a.flags,n)or bit.band(a.flags,bit.bnot(n))end
local function event(a,name,...)return assert(a.host.event,'TH12对象事件未接入：'..name)(name,a,...)end
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function copy(v)local r={};for k,n in pairs(v)do r[k]=type(n)=='table'and copy(n)or n end;return r end
local function read(a,index,kind)
    local n
    if index==-9997 or index==-9977 then n=a.world.position[1]
    elseif index==-9996 or index==-9976 then n=a.world.position[2]
    elseif index==-9995 or index==-9975 then n=a.local_motion.position[1]
    elseif index==-9994 or index==-9974 then n=a.local_motion.position[2]
    elseif index==-9993 or index==-9973 then n=a.offset.position[1]
    elseif index==-9992 or index==-9972 then n=a.offset.position[2]
    elseif index==-9988 then n=kind=='f'and a.frame_fraction or a.frame
    elseif index==-9986 then n=flag(a,0x800000)and 1 or 0
    elseif index>=-9985 and index<=-9982 then n=tonumber(a.integers[index+9985])
    elseif index>=-9981 and index<=-9978 then n=tonumber(a.reals[index+9981])
    elseif index>=-9935 and index<=-9932 then n=tonumber(a.reals[index+9939])
    elseif index==-9971 then n=a.local_motion.speed
    elseif index==-9970 then n=a.offset.speed
    elseif index==-9969 then n=a.local_motion.angle
    elseif index==-9968 then n=a.offset.angle
    elseif index==-9967 then n=a.local_motion.radius
    elseif index==-9966 then n=a.offset.radius
    elseif index==-9954 then n=a.life
    elseif index==-9959 then n=a.difficulty
    elseif index==-9957 then n=1
    elseif index>=-9953 and index<=-9950 then n=a.difficulty==index+9953 and 1 or 0
    else return assert(a.host.read_global,'TH12对象全局变量未接入：'..index)(a,index,kind)end
    return kind=='i'and trunc(n)or f(n)
end
local function write(a,index,n,kind)
    if kind=='i'and index>=-9985 and index<=-9982 then a.integers[index+9985]=n
    elseif kind=='f'and index>=-9981 and index<=-9978 then a.reals[index+9981]=n
    elseif kind=='f'and index>=-9935 and index<=-9932 then a.reals[index+9939]=n
    else return assert(a.host.write_global,'TH12对象全局目标未接入：'..index)(a,index,n,kind)end
    return true
end
local function vmhost(a)
    return{difficulty=2^a.difficulty,lookup=a.host.lookup,read_global=function(_,index,kind)return read(a,index,kind)end,
        write_global=function(_,index,n,kind)return write(a,index,n,kind)end,command=function(v,row)return A.command(a,v,row)end}
end
function A.new(data,name,host,spawn)
    spawn=spawn or {};local life=spawn.life or 0
    local a={data=data,host=assert(host),difficulty=assert(host.difficulty),flags=spawn.mirrored and 0x40000 or 0,
        local_motion=Motion.new(spawn.x,spawn.y,spawn.z),offset=Motion.new(),world=Motion.new(),snapshot=Motion.new(),
        life=life,total_life=life,life_remaining=life,baseline=0,scaled_life=0,counter_flags=0,score=spawn.score or 0,
        frame=0,frame_fraction=0,invulnerability=2,invulnerability_fraction=2,contact_delay=0,contact_delay_fraction=0,index=-1,enabled=1,unknown234=0,hit_sound=-1,
        extent={24,24,24,24},hit_width=0,hit_height=0,selection=0,script_base=0,direction=0,animations={},animation_offsets={},animation_parents={},
        integers=ffi.new('int32_t[4]'),reals=ffi.new('float[8]'),tweens={},pairs={},slots={},bounds={0,0,0,0},
        effect={id=spawn.item or 0,width=32,height=32,values={}},done=false,name=name}
    for i=0,7 do a.slots[i]={life=-1,time=-1}end
    for i=0,15 do a.animation_parents[i]=-1;a.animation_offsets[i]={0,0,0}end
    if spawn.integers then for i=0,3 do a.integers[i]=spawn.integers[i]end end
    if spawn.reals then for i=0,7 do a.reals[i]=spawn.reals[i]end end
    if spawn.flags and bit.band(spawn.flags,1)~=0 then set(a,0x2000000,true)end
    if life>=1000 then set(a,0x20000000,true)end
    a.guns=G.new({difficulty=a.difficulty,rank=function()return assert(host.rank)()end,
        position=function()local p=a.world.position;return{x=p[1],y=p[2],z=p[3]}end,
        emit=function(r)return assert(host.emit,'TH12对象发弹宿主缺失')(a,r)end})
    a.vm=V.start(data,name,vmhost(a));return a
end
local function change(a,name,immediate)
    a.frame,a.frame_fraction=0,0;a.vm=V.start(a.data,name,vmhost(a));a.name=name
    event(a,'transition',name,a.reason,immediate)
    if immediate then return V.step(a.vm,a.host.scale or 1)end;return true
end
function A.transition(a)
    a.life_remaining,a.baseline=a.life,0
    for i=0,7 do local slot=a.slots[i]
        if slot.life>=0 then
            a.life_remaining,a.baseline=bit.tobit(a.life-slot.life),slot.life
            if a.life<=slot.life then
                a.life=slot.life;slot.life=-1;a.frame,a.frame_fraction=0,0;set(a,0x800000,false);a.reason='defeat';return slot.life_script
            end
            break
        end
    end
    for i=0,7 do local slot=a.slots[i]
        if slot.life>=0 and slot.time>0 then
            local remaining=bit.tobit(slot.time-a.frame);local seconds=trunc(remaining/60)
            local fraction=trunc((remaining-seconds*60)*100/60)
            event(a,'clock',seconds>99 and 99 or seconds,seconds>99 and 99 or fraction)
            if a.frame<slot.time then return end
            a.life=slot.life;slot.life=-1;a.frame,a.frame_fraction=0,0;set(a,0x800000,true)
            a.reason='timeout';event(a,'timeout');return slot.time_script
        end
    end
end
function A.damage(a,damage)
    if flag(a,0x21)then return end
    if not flag(a,0x10)and a.invulnerability<=0 then
        if bit.band(a.counter_flags,1)~=0 then
            a.scaled_life=bit.tobit(a.scaled_life-damage)
            a.life=bit.tobit(trunc(bit.tobit(a.scaled_life-bit.tobit(a.baseline*7))/7)+a.baseline)
        else a.life=bit.tobit(a.life-damage)end
    end
    local name=A.transition(a);if name then change(a,name,true)end
    if a.life<=0 and not flag(a,0x80)then a.done=true;event(a,'death')end
    set(a,0x100000,true)
end
function A.update(a)
    if a.done then return false end
    if flag(a,0x20000)then return true end;set(a,0x20000,true);a.snapshot=copy(a.world)
    local scale=f(a.host.scale or 1);Motion.step(a,scale)
    event(a,'animation_bounds')
    local p=a.world.position
    if p[1]+a.hit_width*.5< -192 or p[1]-a.hit_width*.5>192 then
        if flag(a,0x8000)and not flag(a,4)then a.done=true;event(a,'outside');return false end
    elseif p[2]+a.hit_height*.5<0 or p[2]-a.hit_height*.5>448 then
        if flag(a,0x8000)and not flag(a,8)then a.done=true;event(a,'outside');return false end
    else set(a,0x8000,true)end
    if flag(a,0x8000000)then event(a,'selection_animation')end
    if not V.step(a.vm,scale)then a.done=true;event(a,'delete');return false end
    if a.update_hook and a.update_hook~=0 and assert(a.host.actor_callback)(a,a.update_hook)~=0 then a.done=true;event(a,'delete');return false end
    if flag(a,0x400000)and not flag(a,0x20)then event(a,'special_extent')end
    set(a,0x100000,false)
    if not flag(a,0x21)then
        local damage=assert(a.host.sample_damage,'TH12自机伤害采样未接入')(a)
        if a.pending_damage then damage=bit.tobit(damage+a.pending_damage);a.pending_damage=0 end
        if damage~=0 then A.damage(a,damage);if a.done then return false end end
    end
    if bit.band(a.counter_flags,2)~=0 then a.done=true;event(a,'death');return false end
    local name=A.transition(a);if name then change(a,name,false)end
    if not flag(a,0x22)and a.contact_delay<=0 and not flag(a,0x2000000)then event(a,'contact')end
    event(a,'after_update')
    -- 413840传给脚本的是入场倍率，末尾三个计时器重新读取全局；447可在同帧改倍率。
    scale=f(a.host.scale or 1)
    local step=scale>f(.99)and scale<f(1.01)and 1 or scale
    if a.invulnerability>0 then a.invulnerability_fraction=f(a.invulnerability_fraction-step);a.invulnerability=trunc(a.invulnerability_fraction)end
    if a.contact_delay>0 then a.contact_delay_fraction=f(a.contact_delay_fraction-step);a.contact_delay=trunc(a.contact_delay_fraction)end
    a.frame_fraction=f(a.frame_fraction+step);a.frame=trunc(a.frame_fraction)
    return true
end
function A.command(a,v,row)
    if Motion.command(a,v,row)or G.command(a.guns,v,row)then return true end
    local op,args=row.op,row.args
    local function I(n)return V.argument(v,args[n],'i',n)end
    local function F(n)return V.argument(v,args[n],'f',n)end
    local function E(name,...)event(a,name,...);return true end
    if op==256 or op==257 or op==260 or op==261 or op==265 or op==266 or op==267 or op==268 or op==270 or op==271 or op==280 then
        if(op>=265 and op<=268 or op==271)and assert(a.host.boss)(0)then return true end
        local x,y,z=F(2),F(3),0;local three=op==270 or op==271
        if three then
            local offset=assert(a.host.scene_offset)();x,y,z=f(x+offset[1]),f(y+offset[2]),F(4)
        elseif op==256 or op==260 or op==265 or op==267 or op==280 then
            x,y=f(a.world.position[1]+x),f(a.world.position[2]+y)
            if flag(a,0x2000000)then x,y,z=assert(a.host.project,'TH12三维对象投影未接入：'..a.name)(a,x,y,a.world.position[3])end
        end
        local first=three and 5 or 4
        assert(a.host.spawn)(args[1].value,{x=x,y=y,z=z,life=I(first),score=I(first+1),item=I(first+2),flags=three and 1 or 0,
            mirrored=op==260 or op==261 or op==267 or op==268,integers=a.integers,reals=a.reals})
    elseif op==258 then a.selection=I(1)
    elseif op==259 then
        local slot,script=I(1),I(2)
        if script<0 then event(a,'animation',slot,a.selection,-1,false)
        else
            script=I(2);event(a,'animation',slot,a.selection,script,true)
            if slot==0 then a.saved_file,a.saved_script=a.selection,I(2)end
        end
    elseif op==262 or op==269 or op==274 then
        local slot,script=I(1),op==269 and a.script_base+5 or op==274 and a.script_base+I(2)+5 or I(2)
        if op==262 and slot==0 then a.script_base,a.direction=script,0;set(a,0x80000,true)end
        event(a,'animation',slot,a.selection,script,true)
        if slot==0 and(op==259 or op==262)then a.saved_file,a.saved_script=a.selection,script end
    elseif op==276 then set(a,0x80000,false);a.direction=0;a.saved_file,a.saved_script=a.selection,a.script_base;event(a,'animation',0,a.selection,a.script_base,false)
    elseif op==275 then return E('animation_interrupt',I(1),I(2))
    elseif op==277 then return E('animation_rotation',I(1),F(2))
    elseif op==278 then local slot=I(1);if a.animations[slot]then return E('animation_scale',slot,F(2),F(2))end
    elseif op==279 then a.animation_offsets[I(1)]={F(2),F(3),0}
    elseif op==281 then local value=I(2);a.animation_parents[I(1)]=value
    elseif op==263 or op==264 or op==272 or op==273 then
        local file,script
        if op==264 then file,script=I(1),I(2)else script=I(2);file=I(1)end
        return E('animation_effect',file,script,op,op==273 and F(3)or nil)
    elseif op==400 or op==401 then local index=op==400 and 1 or 3;a.extent[index],a.extent[index+1]=F(1),F(2)
    elseif op==402 or op==403 then a.flags=op==402 and bit.bor(a.flags,I(1))or bit.band(a.flags,bit.bnot(I(1)));event(a,'visibility',not flag(a,0x20))
    elseif op==406 then a.effect.values={}
    elseif op==407 then
        local index,value=I(1),I(2)
        if index==0 then a.effect.id=value else assert(index>=1 and index<=19,'TH12 掉落计数索引越界');a.effect.values[index]=value end
    elseif op==408 then local height=F(2);a.effect.width,a.effect.height=F(1),height
    elseif op==409 then return E('drop')
    elseif op==410 then a.effect.id=I(1)
    elseif op==411 then
        a.life=I(1);a.total_life,a.life_remaining,a.scaled_life=a.life,a.life,bit.tobit(a.life*7)
        if flag(a,0x400000)then set(a,0x20000000,true);for slot=0,3 do event(a,'hud_gauge',slot,0,0)end end
    elseif op==412 then
        local slot=I(1);event(a,'hud_flag',0)
        if slot<0 then if flag(a,0x400000)then event(a,'boss_slot',-1,a.index)end;set(a,0x400000,false)
        else a.index=slot;set(a,0x400000,true);event(a,'boss_slot',slot)end
    elseif op==413 then a.frame,a.frame_fraction=0,0
    elseif op==414 then local limit,value=I(3),I(2);local index=I(1);local slot=assert(a.slots[index]);slot.life=value
        if value>=0 then slot.time,slot.life_script,slot.time_script=limit,args[4].value,args[4].value;event(a,'slot',index,slot.life,slot.time,slot.life_script)end
    elseif op==421 then assert(a.slots[I(1)]).time_script=args[2].value
    elseif op==415 then a.invulnerability=I(1);a.invulnerability_fraction=f(a.invulnerability)
    elseif op==441 then a.contact_delay=I(1);a.contact_delay_fraction=f(a.contact_delay)
    elseif op==416 then return E('sound',I(1))
    elseif op==417 then local value2,value1=I(3),I(2);return E('screen_effect',I(1),value1,value2)
    elseif op==418 then event(a,'scene_transition',I(1));event(a,'clear_actors')
    elseif op==510 then return E('clear_rectangle',true)
    elseif op==512 or op==513 or op==532 or op==533 then return E('clear_radius',F(1),op==512 or op==532,op==532 or op==533)
    elseif op==425 then return E('clear_actors')
    elseif op==419 then if assert(a.host.dialogue_active)()and assert(a.host.retention_value)()==0 then return'yield'end
    elseif op==420 then if assert(a.host.boss)(0)then return'yield'end
    elseif op==422 or op==428 or op==437 or op==438 or op==439 then
        local id=I(1);local value,duration=I(3),I(2)
        if op==437 then id=bit.tobit(id+a.difficulty)elseif op==438 then id=bit.tobit(id+a.difficulty-1)elseif op==439 then id=bit.tobit(id+a.difficulty-2)end
        a.counter_flags=bit.bor(a.counter_flags,1);a.scaled_life=bit.tobit(a.life*7);a.frame,a.frame_fraction=0,0
        event(a,'spell',id,duration,value,args[4].value)
    elseif op==423 then a.counter_flags=bit.band(a.counter_flags,bit.bnot(1));return E('spell_end')
    elseif op==424 then return E('stage_setting',I(1))
    elseif op==442 then return E('spell_survival')
    elseif op==443 then return E('spell_animation_release')
    elseif op==426 then local n=F(1);a.bullet_cutoff=f(n*n)
    elseif op==427 then local value=F(2);local color=I(3);return E('hud_gauge',I(1),f(value/f(a.total_life)),color)
    elseif op>=429 and op<=434 then
        local rank=assert(a.host.rank)();local kind=op>=432 and'i'or'f';local n
        local function value(index)return V.argument(v,args[index],kind,index)end
        if op==431 then local low,high=F(2),F(3);n=f((rank+1024)*(high-low)/2048+low)
        elseif op==434 then local low,high=I(2),I(3);n=bit.tobit(trunc(bit.tobit(bit.tobit(high-low)*bit.tobit(rank+1024))/2048)+low)
        elseif op==429 or op==432 then n=value(rank>=512 and 3 or 1)
        else n=value(rank>=600 and 5 or rank>=200 and 4 or rank>=-200 and 3 or rank>=-400 and 2 or 1)end
        V.write(v,args[1],n,kind)
    elseif op==440 then return E('hud_state',I(1))
    elseif op==444 then set(a,0x4000000,I(1)%2~=0)
    elseif op==445 then return E('mark_lasers')
    elseif op==446 then
        set(a,0x8000000,I(1)%2~=0);set(a,0x10000000,false);a.selection_script,a.previous_script=I(2),a.script_base
    elseif op==447 then a.host.scale=F(1)
    elseif op==448 then v.time=f(v.time-I(math.min(a.difficulty,3)+1))
    elseif op==449 then set(a,0x40000000,I(1)%2~=0)
    elseif op==450 then a.unknown234=I(1)
    elseif op==451 then return E('clear_actor_group',I(1))
    elseif op==452 then a.enabled=I(1)
    elseif op==453 then a.hit_sound=I(1)
    elseif op==454 then return E('host_animation')
    elseif op==455 then V.write(v,args[1],assert(a.host.actor_exists)(I(2))and 1 or 0,'i')
    elseif op==456 then
        local selected=assert(a.host.actor_by_id)(I(3));local p=assert(selected,'TH12坐标查询对象不存在').world.position
        V.write(v,args[1],p[1],'f');V.write(v,args[2],p[2],'f')
    elseif op==520 then
        local player=assert(a.host.player)(a);local dx,dy=f(player[1]-F(2)),f(player[2]-F(3))
        V.write(v,args[1],f(math.atan2(dy,dx)),'f')
    elseif op==526 then
        a.mesh_limit,a.mesh_progress,a.mesh_color,a.mesh_phase_x,a.mesh_phase_y=F(1),16,I(2),0,0
        return E('mesh',a.mesh_limit,a.mesh_color)
    elseif op==527 then return E('stage_label',I(1))
    elseif op==528 then return E('master_flag',I(1)%2)
    elseif op==529 then a.update_hook=I(1)
    elseif op==530 then a.damage_hook=I(1)
    elseif op==531 then a.contact_hook=I(1)
    elseif op==534 then assert(a.host.actor_callback)(a,I(1))
    elseif op==535 then return E('score',I(1),true)
    else return assert(a.host.command,'TH12未实现原生对象指令：'..op)(a,v,row)end
    return true
end
A.motion=Motion
return A
