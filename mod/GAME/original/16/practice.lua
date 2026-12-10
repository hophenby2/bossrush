-- 使用原main及其spell_id分支进入符卡；非符沿原始转段推进，保留双Boss协同。
local bit=require('bit')
local Enemies=dofile('mod/GAME/original/16/enemy_manager.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local F={catalog=dofile('mod/GAME/original/16/catalog.lua'),by_id={}}
for _,case in ipairs(F.catalog.cases)do F.by_id[case.id]=case end
local function includes(case,phase)
    if case.kind=='spell'and phase.spell_id~=case.spell_id then return false end
    if phase.program==case.program then return true end
    for _,name in ipairs(case.source.slot_programs or{})do if phase.slot_program==name then return true end end
    for _,row in ipairs(case.companions or{})do
        if phase.program==row.program then return true end
        for _,name in ipairs(row.source.slot_programs or{})do if phase.slot_program==name then return true end end
    end
    return false
end
function F.active(m,case)
    local found,primary={},false
    for _,phase in ipairs(m.phase_history)do if not phase.finished and includes(case,phase)then
        found[#found+1]=phase
        if case.kind=='spell'or phase.program==case.program then primary=true end
    end end
    -- 五面副Boss会早一帧设定非符；等主阶段也就绪后才开放输入。
    if primary then return found end
end
function F.prepare(m,case,step)
    m.preparing=true;m.selected_case=case
    if case.kind=='road'then m.preparing=false;return end
    assert(case.kind~='spell'or m.world.spell_id==case.spell_id,'TH16符卡必须从原main的spell_id入口初始化')
    local frames=0;local phases=F.active(m,case)
    while not phases do
        assert(not m.complete,'TH16原入口在选中阶段前结束：'..case.program)
        -- 符卡走原生练习分支；非符只对前置Boss施加原pending_damage，转段/取消/掉落仍由原逻辑完成。
        if case.kind~='spell'then
            for index=0,1 do local a=Enemies.boss(m.manager,index)
                if a and a.practice_phase and not a.practice_phase.finished and not includes(case,a.practice_phase)
                    and a.life.current<100000 and bit.band(a.flags_low,0x31)==0 then a.pending_damage=1000000 end
            end
        end
        T.set(m.player.iframes,1000000);step(m);frames=frames+1
        assert(frames<=60000,'TH16原始入口未到达阶段：'..case.program);phases=F.active(m,case)
    end
    m.selected_phases,m.practice_preroll,m.preparing=phases,frames,false
end
function F.finished(m)
    local case=assert(m.selected_case)
    if case.kind=='road'then return m.dialogue_transition==case.stop_transition,'script_boundary'end
    local reason
    for _,phase in ipairs(assert(m.selected_phases))do
        if not phase.finished then return false end
        if phase.reason=='timeout'then reason='timeout'elseif not reason then reason=phase.reason end
    end
    if case.kind=='spell'and bit.band(m.spell.flags,1)~=0 and m.spell.spell_id==case.spell_id then return false end
    return true,reason
end
F.prepare=dofile('mod/GAME/original/rogue_affix_bridge.lua').preparation(F.prepare)
return F
