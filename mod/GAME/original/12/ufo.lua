-- TH12 44A2D0/44A8A0/44ACA0/44AF00；运动与弹幕继续执行default.ecl中的原始UFO程序。
local bit=require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local Timer=dofile('mod/GAME/original/12/player_shots.lua')
local tables=dofile('mod/GAME/original/12/system_tables.lua')
local R=dofile('mod/GAME/original/12/resources.lua')
local U={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function event(u,name,...)return assert(u.host.event,'TH12 UFO事件未接入：'..name)(name,...)end
local function animation(u,file,id,p)return assert(u.host.animation,'TH12 UFO动画未接入')(file,id,p)end
local function release(u,vm)if vm then assert(u.host.release,'TH12 UFO动画回收未接入')(vm)end end
local function signal(vm,id)if vm and not vm.native_deleted then OriginalANM.signal(vm,id)end end
local function reset(t,n)Timer.reset_timer(t,n)end
function U.new(resources,chapter,host)
    local u={resources=assert(resources),chapter=chapter,host=assert(host),active=false,kind=0,actor=nil,actor_id=0,
        first_count=0,second_count=0,factor=0,deadline=0,notification_time=0,notification_amount=0,notification_factor=0,
        notification_position={0,0,0},time={}}
    reset(u.time,0);return u
end
function U.valid(u)return u.actor_id~=0 and assert(u.host.has_actor,'TH12 UFO序号校验未接入')(u.actor_id)end
function U.info(u)
    return{active=u.active,kind=u.kind,age=u.time.current,target_valid=U.valid(u),position=u.actor and u.actor.world.position}
end
function U.start(u,kind)
    if u.active then return end
    assert(kind==-1 or kind>=1 and kind<=3,'TH12 UFO生成模式错误')
    u.active=true;local p=u.resources.controller.player
    local script=assert(tables.ufo_scripts[kind==-1 and 4 or kind])
    local a=assert(u.host.spawn,'TH12 UFO敌机工厂未接入')(script,{x=0,y=128,z=0,life=assert(tables.ufo_life[trunc(p.power/p.power_unit)+1]),item=0,score=0})
    u.actor,u.actor_id,u.kind=a,a.id,kind;a.ending_hook=function()U.finish(u)end
    event(u,'token_hud',-1)
    event(u,'retained_effect',2,{0,128,0})
    local arrival=animation(u,'front',82,nil);signal(arrival,kind==-1 and 10 or kind+6)
    reset(u.time,0);event(u,'sound',52);event(u,'sound',54,a.world.position[1])
    u.ring=animation(u,'bullet',207,a.world.position);u.first_count,u.second_count,u.factor=0,0,0
    u.count_vm=animation(u,'front',134,nil);u.value_vm=animation(u,'front',136,nil);u.deadline=720
end
function U.absorb(u,kind)
    local mode=u.kind
    if kind==1 then if mode==-1 then u.second_count=bit.tobit(u.second_count+1)else u.first_count=bit.tobit(u.first_count+1)end
    elseif kind==2 then if mode==-1 then u.first_count=bit.tobit(u.first_count+1)else u.second_count=bit.tobit(u.second_count+1)end end
    if u.factor>=1 and(kind==1 or kind==2 or kind>=10 and kind<=12)then return end
    if mode==-1 or mode>=1 and mode<=3 then
        if kind==1 or kind==2 then u.factor=f(u.factor+.03200000151991844-u.chapter*.0020000000949949026)
        elseif kind>=10 and kind<=12 then u.factor=f(u.factor+.10000000149011612)end
    end
    if u.factor>=1 then
        u.factor=1;event(u,'sound',48,u.actor.world.position[1]);signal(u.ring,2)
        if mode==1 then event(u,'drop',4,u.actor.world.position,-1.5707963705062866,2.200000047683716)
        elseif mode==3 then event(u,'drop',7,u.actor.world.position,-1.5707963705062866,2.200000047683716)
        elseif mode==-1 then local color=u.resources.queue[3]
            if color>=1 and color<=3 then event(u,'drop',12+color,u.actor.world.position,-1.5707963705062866,2.200000047683716)end
        end
    end
end
local function notify(u,item,include_first)
    local p=u.actor.world.position;u.notification_position={f(p[1]+224),f(p[2]+16),p[3]}
    u.notification_factor=item.reward_factor;u.notification_time=120
    local base=R.point_base(u.resources)
    u.notification_amount=include_first and bit.tobit(trunc(bit.tobit(u.first_count*base)*item.reward_factor)+bit.tobit(u.second_count*base))
        or trunc(bit.tobit(u.second_count*base)*item.reward_factor)
end
function U.finish(u)
    local position=u.actor.world.position;assert(u.host.spawn)('UFO_EtBreak2',{x=position[1],y=position[2],z=0,life=3000,item=0,score=0})
    event(u,'sound',6,position[1]);animation(u,'bullet',208,position)
    for _=1,10 do event(u,'retained_effect',1,{f(position[1]+224),f(position[2]+16),position[3]})end
    local item
    if u.second_count~=0 then item=event(u,'drop',u.first_count~=0 and 18 or 17,position,-1.5707963705062866,0)
    elseif u.first_count~=0 then item=event(u,'drop',16,position,-1.5707963705062866,0)end
    if item then item.power_count,item.point_count,item.reward_kind=u.first_count,u.second_count,u.kind end
    local mode=u.kind
    if mode==1 then
        if item then item.reward_factor=u.resources.controller.player.power<u.resources.controller.player.maximum_power and 1 or 2;notify(u,item,true)end
        event(u,'drop',4,position,-1.5707963705062866,2.200000047683716);event(u,'drop',13,position,-1.5707963705062866,2.200000047683716)
    elseif mode==2 then
        if item then item.reward_factor=f(u.factor>=1 and 8 or u.factor>=.5 and 6 or 2+u.factor*8);notify(u,item,false)end
        event(u,'drop',14,position,-1.5707963705062866,2.200000047683716)
    elseif mode==3 then
        if item then item.reward_factor=2;notify(u,item,false)end
        event(u,'drop',5,position,-1.5707963705062866,2.200000047683716);event(u,'drop',15,position,-1.5707963705062866,2.200000047683716)
    elseif mode==-1 then
        local color=u.resources.queue[3];if color>=1 and color<=3 then event(u,'drop',12+color,position,-1.5707963705062866,2.200000047683716)end
        if item then
            item.reward_factor=f(u.factor>=1 and 4 or u.factor>=.5 and 3 or 2+u.factor*2)
            if u.second_count~=0 then notify(u,item,false)end
        end
    else assert(mode==0,'TH12 UFO结束模式错误')end
end
function U.update(u,scale)
    if u.actor_id~=0 then
        local remainder=u.time.current%16
        if remainder==1 then event(u,'token_flash',1)elseif remainder==9 then event(u,'token_flash',0)end
        if not U.valid(u)then
            u.actor_id,u.actor,u.active=0,nil,false
            local q=u.resources.queue;q[1],q[2],q[3],q.count,q.phase=0,0,0,0,0
            event(u,'stop_sound',54);event(u,'token_hud',-1);release(u,u.ring);u.ring=nil
            signal(u.count_vm,1);signal(u.value_vm,1);Timer.tick_timer(u.time,scale,1);return
        end
        if assert(u.host.dialogue_active)()then u.actor.counter_flags=bit.bor(u.actor.counter_flags,2)end
        if u.time.current==u.deadline-300 or assert(u.host.boss_present)()then u.actor.integers[0]=999
        elseif u.time.current<u.deadline-300 then u.actor.integers[0]=-999 end
        local p=u.actor.world.position;event(u,'sound_pan',54,p[1])
        -- 原始查找在环动画已释放时解引用空指针；已回收VM在宿主安全跳过。
        if u.ring and not u.ring.native_deleted then
            u.ring.native_origin={p[1],p[2],p[3]}
            local function child(vm)
                if vm.id==206 then vm.rotation[1]=f(u.factor*6.2831854820251465);return true end
                for _,v in ipairs(vm.children)do if child(v)then return true end end
            end
            assert(child(u.ring),'TH12 UFO环缺少原脚本206子VM')
        end
    elseif u.resources.queue.phase==3 and u.resources.queue.reset>=0 then U.start(u,u.resources.queue.result)end
    if u.notification_time>0 then u.notification_time=u.notification_time-1 end
    Timer.tick_timer(u.time,scale,1)
end
function U.stop(u)
    release(u,u.ring);release(u,u.count_vm);release(u,u.value_vm);u.active,u.actor_id,u.actor=false,0,nil
end
return U
