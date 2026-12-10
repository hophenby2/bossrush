-- 独立练习沿原始入口初始化；此前的阶段使用真实击破转段，选中阶段仍由原始时钟/HP结束。
local A=dofile('mod/GAME/original/11/actor.lua')
local F={}
F.catalog=dofile('mod/GAME/original/11/catalog.lua')
F.by_id={};for _,case in ipairs(F.catalog.cases)do F.by_id[case.id]=case end
function F.active(s,case)
    for i=#s.phase_history,1,-1 do local phase=s.phase_history[i]
        if not phase.finished and phase.program==case.program then return phase end
    end
end
function F.prepare(root,case,step)
    root.preparing=true
    if case.kind=='road'or case.script_phase then root.preparing=false;root.selected_case=case;return end
    local budget=0;local phase=F.active(root.scene,case)
    while not phase do
        assert(not root.root.done,'TH11原始入口已结束，阶段不可达：'..case.program)
        local boss=root.scene.boss_slots[0]
        if boss and boss.phase and not boss.phase.finished then
            A.damage(boss,1000000)
            phase=F.active(root.scene,case)
            if phase then break end
        end
        step(root);budget=budget+1
        assert(budget<=120000,'TH11原始入口没有到达选中的阶段：'..case.program)
        phase=F.active(root.scene,case)
    end
    root.selected_phase,root.selected_case,root.preparing=phase,case,false
    root.practice_preroll=budget
end
function F.finished(root)
    local case=assert(root.selected_case)
    if case.kind=='road'then return root.scene.transition==case.stop_transition,'script_boundary'end
    if case.script_phase then return root.root.done,'script_end'end
    local phase=assert(root.selected_phase)
    -- 保留选中符卡的原始退出脚本，等待343完成结算，不能在攻击转段瞬间截掉动画和分数。
    if phase.finished and case.kind=='spell'and root.scene.spell_active and root.scene.spell_phase==case.spell_id then return false end
    return phase.finished,phase.reason
end
F.prepare=dofile('mod/GAME/original/rogue_affix_bridge.lua').preparation(F.prepare)
return F
