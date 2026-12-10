-- TH12 自机运行载体；每个动态 ANM 加入本作全局动画链，机身仍是内嵌 VM。
local M=dofile('mod/GAME/original/12/player_motion.lua')
local C=dofile('mod/GAME/original/12/player_shots.lua')
local Q=dofile('mod/GAME/original/12/anm_quad.lua')
local Areas=dofile('mod/GAME/original/12/player_areas.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local A=OriginalANM
local P={move=M.move,refresh=M.refresh,quantize=M.quantize,fire=C.fire,advance_shots=C.advance,sample_damage=C.sample_damage}
local function animation(p,id,embedded,archive,origin,layer)
    local context=assert(p.host.animation_context,'TH12 自机动画链未接入')(origin,layer,embedded)
    return A.new(12,archive or p.archive,id,nil,nil,assert(p.host.animation_random),nil,context)
end
local function release(p,vm)if vm then assert(p.host.release_animation)(vm)end end
local function signal(vm,id)if vm and not vm.native_deleted then A.signal(vm,id)end end
local function motion_event(name,p,...)
        local o,script=...
        if name=='option_animation'then release(p,o.vm);o.vm=animation(p,script,false,nil,{o.x/128,o.y/128,0},12)
        elseif name=='option_glow'then release(p,o.glow);o.glow=animation(p,script,false,nil,{o.x/128,o.y/128,0},12)
        elseif name=='option_signal'then signal(o.vm,script)
        elseif name=='option_glow_signal'then signal(o.glow,script)
        elseif name=='body_animation'then p.vm=animation(p,o,true)
        elseif name=='focus'then
            if o then if not p.focus_vm or p.focus_vm.native_deleted then p.focus_vm=animation(p,77,false,'bullet',{p.x,p.y,0},12)end
            else signal(p.focus_vm,1);p.focus_vm=nil end
        else error('TH12 自机内部事件未识别：'..name)end
end
function P.new(selection,host,options)
    assert(host)
    -- 固定点模块只持有内部动画分发表，外部资源事件交给射击宿主。
    local p=M.new(selection,assert(options.power),setmetatable({event=motion_event},{__index=host}),true)
    p.state=1;p.contact_timer={previous=-1,current=0,fraction=0};p.secondary_timer={previous=-1,current=0,fraction=0}
    p.vm=animation(p,0,true);M.refresh(p)
    p.areas=Areas.new()
    C.init(p,{scene=host.scene,event=function(name,_,...)
            if name=='circular_damage'then return Areas.circle(p.areas,...)end
            return assert(host.event)(name,p,...)
        end,random32=assert(host.random32),special_active=assert(host.special_active),
        extra_damage=function(x,y,width,height)return assert(host.special_damage)(x,y,width,height)+Areas.sample(p.areas,x,y,width,height)end,
        animation=function(_,b,id)return animation(p,id,false,nil,b.motion.position,23)end,
        release=function(vm)release(p,vm)end,signal=signal,quad=Q.animation})
    return p
end
function P.update_embedded(p,scale)
    Areas.update(p.areas,scale);A.step(p.vm,scale)
    C.tick_timer(p.contact_timer,f(scale or 1),1);C.tick_timer(p.secondary_timer,f(scale or 1),1)
    p.secondary_time=p.secondary_timer.current
end
function P.rebind(p,id)p.vm=animation(p,id,true)end
function P.effect(p,id,archive,origin,layer)return animation(p,id,false,archive,origin,layer)end
function P.circular_damage(p,...)return Areas.circle(p.areas,...)end
function P.update_offsets(p)
    for _,o in ipairs(p.options)do if o.active~=0 then
        local origin={f(o.x/128),f(o.y/128),0}
        if o.vm then o.vm.native_origin={unpack(origin)}end
        if o.glow then o.glow.native_origin={unpack(origin)}end
    end end
    if p.focus_vm then p.focus_vm.native_origin={p.x,p.y,0}end
end
function P.draw_body(p)if p.state~=2 then A.draw(p.vm,p.x,224-p.y)end end
function P.stop(p)
    for _,o in ipairs(p.options)do release(p,o.vm);release(p,o.glow)end
    release(p,p.focus_vm)
    for _,b in ipairs(p.shots)do release(p,b.vm);release(p,b.auxiliary);b.state=0 end
end
return P
