-- TH16 EnemyLife(41A6D0)与生命/时间中断(424F00/425010)。
local bit=require('bit')
local T=dofile('mod/GAME/original/16/timer.lua')
local L={}
local function trunc(x)return x<0 and math.ceil(x)or math.floor(x)end
function L.new(value)
    return{current=value,maximum=value,remaining_for_cur_attack=value,current_scaled_by_seven=0,
        starting_value_for_next_attack=0,total_damage_including_ignored=0,is_spell=0}
end
function L.receive(life,damage)
    life.total_damage_including_ignored=bit.tobit(life.total_damage_including_ignored+damage)
    if bit.band(life.is_spell,1)~=0 then
        life.current_scaled_by_seven=bit.tobit(life.current_scaled_by_seven-damage)
        local base=life.starting_value_for_next_attack
        life.current=bit.tobit(trunc(bit.tobit(life.current_scaled_by_seven-bit.tobit(base*7))/7)+base)
    else life.current=bit.tobit(life.current-damage)end
    return life.current
end
function L.check_life(a,world)
    local life=a.life;local current=life.current
    life.remaining_for_cur_attack,life.starting_value_for_next_attack=current,0
    for i=0,7 do local slot=a.interrupts[i]
        if slot.life>=0 then
            life.remaining_for_cur_attack=bit.tobit(current-slot.life);life.starting_value_for_next_attack=slot.life
            if current>slot.life then return end
            if a.chapter_count~=0 and a.own_chapter==world.chapter then
                world.enemies_destroyed_in_chapter=bit.tobit(world.enemies_destroyed_in_chapter+a.chapter_count);a.chapter_count=0
            end
            life.current=slot.life;slot.life=-1;T.reset(a.time_in_ecl)
            a.flags_low=bit.band(a.flags_low,bit.bnot(0x1000000));return slot.sub_for_set_next
        end
    end
end
function L.check_time(a,world)
    for i=0,7 do local slot=a.interrupts[i]
        if slot.life>=0 and slot.time>0 then
            if bit.band(a.flags_low,0x800000)~=0 then
                local remaining=bit.tobit(slot.time-a.time_in_ecl.current);local seconds=trunc(remaining/60)
                world.gui.boss_timer_seconds=seconds>99 and 99 or seconds
                world.gui.boss_timer_hundredths=seconds>99 and 99 or trunc((remaining-seconds*60)*100/60)
            end
            if a.time_in_ecl.current<slot.time then return end
            a.life.current=slot.life;slot.life=-1;T.reset(a.time_in_ecl);a.flags_low=bit.bor(a.flags_low,0x1000000)
            local spell=world.spell
            if bit.band(spell.flags,8)==0 then
                a.flags_low=bit.band(a.flags_low,bit.bnot(0x1000000));spell.flags=bit.bor(spell.flags,0x80)
                if bit.band(spell.flags,1)~=0 then
                    if spell.time.current>=60 then spell.bonus=0;spell.flags=bit.band(spell.flags,bit.bnot(0x22))
                    elseif world.main_bomb.in_use==1 then spell.flags=bit.bor(spell.flags,0x20)end
                end
                world.manager.can_still_capture_spell=0
            elseif bit.band(spell.flags,9)==9 then
                world.enemies_destroyed_in_chapter=bit.tobit(world.enemies_destroyed_in_chapter+a.chapter_count)
            end
            a.chapter_count=0;return slot.sub_for_set_timeout
        end
    end
end
return L
