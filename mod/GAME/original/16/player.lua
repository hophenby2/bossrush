-- TH16自机的原始ANM载体；移动及子机布局使用player_motion的本作规则。
local bit=require('bit')
local M=dofile('mod/GAME/original/16/player_motion.lua')
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local K=dofile('mod/GAME/original/16/collision.lua')
local Shots=dofile('mod/GAME/original/16/player_shots.lua')
local State=dofile('mod/GAME/original/16/player_state.lua')
local P={motion=M,collision=K,shots=Shots,state=State,update=State.update,contact=State.contact}
local function exists(p,v)return v and v.manager_id~=0 and A.get(p.animations,v.manager_id)~=nil end
local function signal(p,v,id)if exists(p,v)then A.interrupt_tree(v,id)end end
local function remove(p,v)if exists(p,v)then A.delete_tree(v)end end
local function position(v,pos)if v then v.entity_pos={pos.x,pos.y,pos.z}end end
local function animation(p,archive,id,pos,layer,front)
    return A.create(p.animations,archive,id,pos,0,layer,front)
end
function P.body(p,script)
    p.vm=A.copy_into(p.animations,p.archive,script,p.vm);p.vm.parent,p.vm.root=nil,nil
    VM.run(p.vm,assert(p.host.scale)(),false)
end
local function event(name,p,...)
    local a,b={...};a,b=a[1],a[2]
    if name=='body_animation'then P.body(p,a)
    elseif name=='option_animation'then
        remove(p,a.vm);a.vm=animation(p,a.season and p.season_archive or p.archive,b,{0,0,0},14,false);a.vm.entity_pos[2]=-32
    elseif name=='option_glow'then
        remove(p,a.glow);a.glow=animation(p,p.archive,b,nil,-1,true);a.glow.entity_pos[2]=-32
    elseif name=='option_signal'then signal(p,a.vm,b)
    elseif name=='option_glow_signal'then signal(p,a.glow,b);a.glow=nil
    elseif name=='option_place'then
        if exists(p,a.vm)then position(a.vm,b)end;if exists(p,a.glow)then position(a.glow,b)end
    elseif name=='focus'then
        if a then
            if not exists(p,p.focus_vm)then p.focus_vm=animation(p,'effect',26,nil,14,false)end
            p.focus_vm.scale_2={b,b};p.focus_vm.flags_lo=bit.bor(p.focus_vm.flags_lo,8)
        else signal(p,p.focus_vm,1);p.focus_vm=nil end
    elseif name=='focus_place'then if exists(p,p.focus_vm)then position(p.focus_vm,a)end
    elseif name=='timed_effect'then
        if not exists(p,p.timed_vm)then p.timed_vm=animation(p,'effect',27,nil,14,false)end;position(p.timed_vm,a)
    elseif name=='timed_effect_signal'then signal(p,p.timed_vm,a);p.timed_vm=nil
    else error('TH16自机内部动画事件未知：'..name)end
end
function P.new(animations,character,subseason,power,season_level,host)
    local h={};for k,v in pairs(host)do h[k]=v end;h.event=event
    local p=M.new(character,subseason,power,season_level,h,true);p.animations=animations
    P.body(p,0);M.refresh(p);K.refresh(p);return p
end
function P.update_body(p,scale)
    VM.run(p.vm,scale,false);p.vm.entity_pos={p.pos.x,p.pos.y,p.pos.z}
end
function P.attach(p,world,services)
    local host={};for k,v in pairs(services)do host[k]=v end
    host.body=function(script)P.body(p,script)end
    host.update_body=function(scale)VM.run(p.vm,scale,false)end
    host.option_signal=function(o,id)event('option_signal',p,o,id)end
    host.option_glow_signal=function(o,id)event('option_glow_signal',p,o,id)end
    host.effect=function(script,tracked)
        local slot
        if tracked then slot=assert(host.reserve_effect)();if slot<0 then return end end
        local v=animation(p,'effect',script,{p.pos.x,p.pos.y,p.pos.z},-1,false)
        if tracked then assert(host.store_effect)(slot,v)end;return v
    end
    host.afterimage=function(red)
        local script=({10,9,13,16})[p.character+1]
        local v=animation(p,p.archive,script,{p.pos.x,p.pos.y,p.pos.z},-1,false);A.bind(p.animations,v,p.vm.sprite_id)
        if red then v.color_1={255,0,0,255}end
    end
    p.host.dialogue=assert(host.dialogue);p.host.contact=State.contact
    State.init(p,world,host);Shots.init(p,host);return p
end
function P.draw(p)
    if p.state~=2 then
        p.vm.entity_pos={p.pos.x,p.pos.y,p.pos.z};p.vm.flags_hi=bit.bor(bit.band(p.vm.flags_hi,bit.bnot(0x80000)),0x40000)
        assert(p.host.draw,'TH16自机绘制未接入')(p.vm)
    end
end
function P.withdraw(p)
    p.flags=bit.bor(p.flags,2)
    for _,list in ipairs({p.main_options,p.season_options})do for _,o in ipairs(list)do signal(p,o.vm,3);signal(p,o.glow,3)end end
    p.stage_end_time=0
end
function P.stop(p)
    if p.shots then Shots.stop(p)end
    remove(p,p.focus_vm);remove(p,p.timed_vm)
    for _,list in ipairs({p.main_options,p.season_options})do for _,o in ipairs(list)do remove(p,o.vm);remove(p,o.glow);o.vm,o.glow=nil,nil end end
    for _,child in ipairs(p.vm.children)do A.delete_tree(child)end
end
return P
