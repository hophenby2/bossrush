-- TH16 EnemyData::step_logic(41C330)：弹盾、伤害、转段、体术与主动画闪烁。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local L=dofile('mod/GAME/original/16/enemy_life.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local f=V.f32
local M={}
local function trunc(x)return x<0 and math.ceil(x)or math.floor(x)end
local function integer(x)
    if x~=x or x>=2147483648 or x< -2147483648 then return -2147483648 end
    return bit.tobit(trunc(x))
end
local function flag(a,n)return bit.band(a.flags_low,n)~=0 end
local function set(a,n,value)a.flags_low=value and bit.bor(a.flags_low,n)or bit.band(a.flags_low,bit.bnot(n))end
local function call(h,name,...)return assert(h[name],'TH16敌机服务未提供：'..name)(...)end
function M.step(a,world,h)
    local bomb=world.main_bomb.in_use==1 or world.subseason_bomb.in_use==1
    if flag(a,0x10000000)and bomb and not flag(a,0x20000000)then
        a.anm_set_main=a.bombshield_on_anm_main;call(h,'replace_main',a,a.anm_set_main);set(a,0x20000001,true)
    elseif not bomb and flag(a,0x20000000)then
        a.anm_set_main=a.bombshield_off_anm_main;call(h,'replace_main',a,a.anm_set_main);set(a,0x20000001,false)
    end
    if flag(a,0x800)then
        local result,hit=call(h,'sample_damage',a,true)
        if result~=0 and hit~=0 and call(h,'die',a)~=0 then return 1 end
    end
    local sub=L.check_time(a,world)
    if sub then
        T.set(a.time_in_ecl,0)
        if call(h,'transition',a,sub,'timeout')~=0 then return -1 end
    end
    set(a,0x200000,false)
    local hit=0
    if not flag(a,0x21)then
        local damage=0
        if a.hurtbox_size[1]>0 then
            damage,hit=call(h,'sample_damage',a,false);damage=integer(f(f(damage)*world.player.damage_multiplier))
        end
        if a.func_from_ecl_flag_ext_dmg and a.func_from_ecl_flag_ext_dmg~=0 then damage=bit.tobit(damage+call(h,'extra_damage',a,damage))end
        if a.pending_damage>0 then damage=bit.tobit(damage+a.pending_damage);a.pending_damage=0 end
        if world.player.state==2 or world.player.state==0 then damage=trunc(damage/5)end
        if world.gui.msg then damage=0 end
        if damage>0 then
            local index=hit~=0 and 0 or 1;local count=damage
            if hit~=0 and damage>=a.life.current then count=bit.tobit(trunc(bit.tobit(damage-a.life.current)/4)+a.life.current)end
            world.manager.damage_this_frame[index]=bit.tobit(world.manager.damage_this_frame[index]+count)
        end
        local life_damage=damage
        if world.main_bomb.in_use==1 and a.bomb_damage_multiplier<1 then
            if damage~=0 and a.bomb_damage_multiplier<=0 then call(h,'sound',36,a.final_pos.pos.x)end
            life_damage=integer(f(f(damage)*a.bomb_damage_multiplier))
        end
        if life_damage~=0 then
            if bit.band(world.spell.flags,0x21)==0x21 then life_damage=trunc(life_damage/30)end
            if not flag(a,0x10)and a.set_invuln.current<=0 then L.receive(a.life,life_damage)
            else a.life.total_damage_including_ignored=bit.tobit(a.life.total_damage_including_ignored+life_damage)end
            local drops=a.drop_season
            if drops.damage_per_season_drop>0 then
                while drops.damage_accounted_for_season_drops<a.life.total_damage_including_ignored do
                    drops.damage_accounted_for_season_drops=bit.tobit(drops.damage_accounted_for_season_drops+drops.damage_per_season_drop)
                    -- 原始调用按右到左计算实参：先速度随机数，再角度随机数。
                    local speed=f(R.float01(assert(h.safe_random))+f(1.2));local angle=R.signed_angle(h.safe_random)
                    call(h,'season_item',a,angle,speed)
                end
            end
            T.set(a.damaged_timer,30);sub=L.check_life(a,world)
            if sub then
                T.set(a.time_in_ecl,0)
                if call(h,'transition',a,sub,'defeat')~=0 then return -1 end
            end
            if a.life.current<=0 and not flag(a,0x80)and call(h,'die',a)~=0 then return 1 end
            set(a,0x200000,true)
        end
    end
    if bit.band(a.life.is_spell,2)~=0 and call(h,'die',a)~=0 then return 1 end
    if not flag(a,0x4000022)and a.no_hitbox_dur.current<=0 then
        if a.hit_check_callback and a.hit_check_callback~=0 then call(h,'contact_extension',a)
        else
            local result
            if not flag(a,0x1000)then result=call(h,'contact_circle',a.final_pos.pos,f(a.hitbox_size[1]*.5),0)
            else
                local vm=call(h,'main_vm',a);local half=f(a.hitbox_size[2]*.5);local x,y=0,half
                if vm then
                    local angle=V.normalize(f(vm.rotation[3]+f(math.pi/2)));local s,c=f(math.sin(angle)),f(math.cos(angle))
                    x,y=f(f(c*0)-f(s*half)),f(f(c*half)+f(s*0))
                end
                local p=a.final_pos.pos
                result=call(h,'contact_rect',{x=f(p.x+x),y=f(p.y+y),z=p.z},a.rotation,a.hitbox_size[1],a.hitbox_size[2],0)
            end
            if flag(a,0x200)and result==2 and a.time_in_ecl.current%6==0 then call(h,'graze')end
        end
    end
    local vm=call(h,'main_vm',a)
    if vm then
        local function color(mode,value)
            vm.flags_lo=bit.band(vm.flags_lo,bit.bnot(0x60000))
            if mode then vm.flags_lo=bit.bor(vm.flags_lo,0x20000);vm.color_2=value end
        end
        if a.hit_flash_timer==0 then
            if flag(a,0x80000000)then color(a.time_in_ecl.current%4==0,{255,0,255,255})end
            local low=flag(a,0x40800000)and bit.band(world.spell.flags,9)~=9
            local spell=bit.band(world.spell.flags,1)~=0
            local remaining=a.life.remaining_for_cur_attack
            if flag(a,0x200000)and not flag(a,0x2000)then
                color(true,{0,0,255,255});a.hit_flash_timer=4
                local sound=a.hit_sound
                if sound<0 then sound=low and remaining<(spell and 200 or 900)and 35 or 34 end
                call(h,'sound',sound,a.final_pos.pos.x)
            elseif a.time_in_ecl.current%4==0 then
                if low and remaining<(spell and 100 or 500)then color(true,{0,0,255,255})end
            else color(false)end
        else color(false);a.hit_flash_timer=a.hit_flash_timer-1 end
    end
    if a.damaged_timer.current>0 then T.decrement(a.damaged_timer,call(h,'scale'))end
    return 0
end
return M
