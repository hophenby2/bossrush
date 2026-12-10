-- SecondarySpellStage：符卡的原始分数、保护位、背景、追随动画与结束状态。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local A=OriginalANM
local f=V.f32
local P={}
local function effect(s,archive,script,position)
    local record={vm=A.new(11,archive,script,nil,nil,s.scene_random),position=position or {-224,-16,0}}
    s.effects[#s.effects+1]=record;return record
end
function P.start(s,a,id,duration,name)
    s.spell_phase,s.spell_active,s.spell_flags,s.spell_age=id,true,3,0
    if s.host.special_active and s.host.special_active()then s.spell_flags=bit.bor(s.spell_flags,0x20)end
    s.spell_duration,s.spell_name=duration,name
    local chapter=assert(tonumber(s.main.file:match('stage(%d+)')))
    s.spell_bonus=(chapter+s.actor_host.difficulty)*1000000
    s.spell_initial=math.min(99999999,s.spell_bonus)
    s.spell_followers={effect(s,'ascii',1),effect(s,'front',74),effect(s,'ascii',2)}
    s.spell_position={unpack(a.world.position)}
    s.spell_ring=effect(s,'bullet',139,s.spell_position)
    for _,child in ipairs(s.spell_ring.vm.children)do if child.id==137 or child.id==138 then child.vars[10002]=duration end end
    effect(s,'bullet',149)
    local progress=(s.transition or -1)+1
    local scripts=({{7,8,id<2 and 11 or 10},{7,8,10},{8,9,11},{12,13,15},{16,17,id>=122 and 19 or nil},
        progress<24 and{21,22,23}or{18,17,20},progress<24 and{11,12,13}or{7,8,10}})[chapter]
    local archive=assert(s.archives[2]);s.spell_background={}
    for n=1,2 do s.spell_background[n]=A.new(11,archive,scripts[n],nil,nil,s.text_random)end
    if scripts[3]then effect(s,archive,scripts[3])end
    assert(s.host.event)('bullet_sound',14,a.world.position[1])
end
local function release(vm)
    vm.visible,vm.finished=false,true
    for _,child in ipairs(vm.children)do release(child)end
end
function P.finish(s)
    if not s.spell_active then return end
    local flags=bit.band(s.spell_flags,bit.bnot(0x21))
    s.spell_result={id=s.spell_phase,score=s.spell_bonus,captured=bit.band(flags,2)~=0,frames=s.spell_age,name=s.spell_name}
    for _,record in ipairs(s.spell_followers or {})do A.signal(record.vm,1)end
    if s.spell_ring then release(s.spell_ring.vm)end
    s.spell_active,s.spell_flags=false,flags
end
function P.release(s)
    if s.spell_ring then release(s.spell_ring.vm);s.spell_ring=nil end
end
-- SecondaryPlayerDeath / SelectSecondaryActorTransition 共用的失败位处理。
function P.invalidate(s,timeout)
    if timeout and bit.band(s.spell_flags or 0,8)~=0 then return end
    if s.spell_active then
        if s.spell_age>=60 then
            s.spell_bonus=0;s.spell_flags=bit.band(s.spell_flags,bit.bnot(0x22))
        elseif s.host.special_active and s.host.special_active()then
            s.spell_flags=bit.bor(s.spell_flags,0x20)
        end
    end
    if timeout then s.master_flag=0 end
end
function P.update(s,scale)
    if not s.spell_active then return end
    if s.spell_age>=300 and bit.band(s.spell_flags,8)==0 then
        assert(s.spell_duration>300,'TH11符卡分数时长无效')
        local reduction=math.floor((s.spell_initial-math.floor(s.spell_initial/10))/(s.spell_duration-300))
        local value=s.spell_bonus-reduction;s.spell_bonus=value-value%10
    end
    for _,vm in ipairs(s.spell_background or {})do A.step(vm,scale)end
    if s.spell_age>=120 then
        local y=s.host.player()[2];local faded=bit.band(s.spell_flags,4)~=0
        if not faded and y<96 or faded and y>128 then
            for _,record in ipairs(s.spell_followers or {})do A.signal(record.vm,faded and 2 or 3)end
            s.spell_flags=faded and bit.band(s.spell_flags,bit.bnot(4))or bit.bor(s.spell_flags,4)
        end
    end
    local boss=s.boss_slots[0]
    if boss and s.spell_position then
        for n=1,3 do s.spell_position[n]=f(s.spell_position[n]+f(f(boss.world.position[n]-s.spell_position[n])*.05))end
    end
    if bit.band(s.spell_flags,0x20)~=0 and s.host.special_active and not s.host.special_active()then s.spell_flags=bit.band(s.spell_flags,bit.bnot(0x20))end
end
function P.draw(s)
    if s.spell_active then for _,vm in ipairs(s.spell_background or {})do A.draw(vm,-224,240)end end
end
return P
