-- TH16 EnemyEcl.cpp：敌机状态、章节、符卡及季节掉落指令。
local bit=require('bit')
local ffi=require('ffi')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local L=dofile('mod/GAME/original/16/enemy_life.lua')
local Motion=dofile('mod/GAME/original/16/actor_motion.lua')
local f=V.f32
local C={}
local function trunc(x)return x<0 and math.ceil(x)or math.floor(x)end
local function call(h,name,...)return assert(h[name],'TH16对象指令服务未提供：'..name)(...)end
local function flag(a,mask)return bit.band(a.flags_low,mask)~=0 end
local function assign(a,mask,value)
    a.flags_low=bit.bor(bit.band(a.flags_low,bit.bnot(mask)),bit.band(value,1)~=0 and mask or 0)
end
function C.new()
    local a=Motion.new();a.hurtbox_size={24,24};a.hitbox_size={24,24};a.rotation=0;a.life=L.new(0)
    a.time_in_ecl=T.new();a.time_alive=T.new();a.set_invuln=T.new();a.no_hitbox_dur=T.new();a.damaged_timer=T.new()
    for _,name in ipairs({'time_in_ecl','time_alive','set_invuln','no_hitbox_dur'})do T.set(a[name],0)end
    a.drop_season={bonus_timer=T.new(),max_time=0,min_count=0,damage_per_season_drop=0,damage_accounted_for_season_drops=0}
    a.drops={main_type=0,extra_counts={},area={32,32}};for i=0,16 do a.drops.extra_counts[i]=0 end
    a.interrupts={};for i=0,7 do a.interrupts[i]={life=-1,time=-1,sub_for_set_next='',sub_for_set_timeout=''}end
    a.flags_high=0;a.own_boss_id=-1;a.anm_layers=1;a.hit_sound=-1;a.death_sound=0;a.death_anm_script=0;a.death_anm_index=0
    a.hit_flash_timer=0;a.pending_damage=0;a.bomb_damage_multiplier=1;a.chapter_count=0;a.own_chapter=0
    a.anm_set_main=0;a.bombshield_on_anm_main=0;a.bombshield_off_anm_main=0;a.et_protect_range=0;a.kill_group=0;a.set_death=''
    a.ecl_int_vars=ffi.new('int32_t[4]');a.ecl_float_vars=ffi.new('float[8]')
    a.last_damage_pos={0,0,0};return a
end
local function drop(a,h)
    local s=a.drop_season
    if s.bonus_timer.current<=0 then a.drops.extra_counts[15]=s.min_count
    else
        assert(s.max_time~=0,'TH16季节掉落计时除数为零')
        local count=bit.tobit(a.drops.extra_counts[15]-s.min_count)
        a.drops.extra_counts[15]=bit.tobit(trunc(bit.tobit(count*s.bonus_timer.current)/s.max_time)+s.min_count)
    end
    call(h,'drop_items',a)
end
C.drop=drop
function C.command(a,v,row,world,h)
    local op,args=row.op,row.args
    if not(op>=500 and op<=572 and op~=504 and op~=505 or op>=629 and op<=634 or op>=637 and op<=639 or op==1000 or op==1001)then return false end
    local function N(n)return V.argument(v,args[n],'i',n)end
    local function F(n)return V.argument(v,args[n],'f',n)end
    local function S(n)return assert(args[n].value,'TH16字符串参数缺失')end
    if op==500 then
        a.hurtbox_size={F(1),F(2)}
        if a.chapter_count==0 then a.chapter_count=1;world.enemies_spawned_in_chapter=bit.tobit(world.enemies_spawned_in_chapter+1)end
    elseif op==501 then a.hitbox_size={F(1),F(2)}
    elseif op==502 then a.flags_low=bit.bor(a.flags_low,N(1));if flag(a,0x20)then call(h,'visibility',a,false)end
    elseif op==503 then a.flags_low=bit.band(a.flags_low,bit.bnot(N(1)));if not flag(a,0x20)then call(h,'visibility',a,true)end
    elseif op==506 then local count=a.drops.extra_counts[15];for i=0,16 do a.drops.extra_counts[i]=0 end;a.drops.extra_counts[15]=count
    elseif op==507 then local index=N(1)-1;assert(index>=0 and index<=16);a.drops.extra_counts[index]=N(2)
    elseif op==508 then a.drops.area={F(1),F(2)}
    elseif op==509 then if not world.spell_practice then drop(a,h)end
    elseif op==562 then call(h,'drop_items',a)
    elseif op==510 then a.drops.main_type=N(1)
    elseif op==511 then
        local value=N(1);local life=a.life;life.current,life.maximum,life.remaining_for_cur_attack=value,value,value
        if flag(a,0x800000)then a.flags_low=bit.bor(a.flags_low,0x40000000)end
        life.current_scaled_by_seven=bit.tobit(value*7)
    elseif op==572 then local value=N(1);a.life.current=value;a.life.current_scaled_by_seven=bit.tobit(value*7)
    elseif op==512 then
        local id=N(1);world.manager.life_bar_hidden=0
        if id<0 then
            if flag(a,0x800000)then call(h,'clear_boss',a.own_boss_id)end
            a.flags_low=bit.band(a.flags_low,bit.bnot(0x800000))
        else a.flags_low=bit.bor(a.flags_low,0x800000);call(h,'set_boss',a,id);a.own_boss_id=id end
    elseif op==513 then T.set(a.time_in_ecl,0)
    elseif op==514 then
        local index=N(1);assert(index>=0 and index<8);local slot=a.interrupts[index]
        if world.spell_practice and flag(a,0x800000)then
            local name=world.stage_num==7 and world.chapter<41 and(a.own_boss_id==0 and'MBossDead'or'MBossBDead')or'BossDead'
            slot.life,slot.time,slot.sub_for_set_next,slot.sub_for_set_timeout=0,N(3),name,'BossEscape'
        else
            slot.life=N(2)
            if slot.life>=0 then local time,name=N(3),S(4);slot.time,slot.sub_for_set_next,slot.sub_for_set_timeout=time,name,name end
        end
    elseif op==515 then T.set(a.set_invuln,N(1))
    elseif op==516 then call(h,'sound',N(1),a.final_pos.pos.x)
    elseif op==517 then call(h,'screen_shake',N(1),N(2),N(3))
    elseif op==518 then call(h,'dialogue',N(1));call(h,'clear_bullets',0);call(h,'clear_lasers',0,0);call(h,'kill_all')
    elseif op==519 then if world.gui.msg and world.gui.msg.ecl_resume_timer==0 then return'yield'end
    elseif op==520 then if call(h,'boss',0)or call(h,'boss',1)or call(h,'boss',2)then return'yield'end
    elseif op==521 then local index=N(1);assert(index>=0 and index<8);a.interrupts[index].sub_for_set_timeout=S(2)
    elseif op==522 or op==528 or op>=537 and op<=539 then
        local id=N(1)
        if op>=537 then id=bit.tobit(id+world.difficulty-(op-537))end
        local boss,time=N(3),N(2);call(h,'spell_start',id,S(4),time,boss)
        a.life.is_spell=bit.bor(a.life.is_spell,1);a.life.current_scaled_by_seven=bit.tobit(a.life.current*7);T.set(a.time_in_ecl,0)
    elseif op==523 then call(h,'spell_end');a.life.is_spell=bit.band(a.life.is_spell,bit.bnot(1))
    elseif op==524 then local chapter=N(1);world.chapter=chapter;call(h,'set_chapter',chapter);a.own_chapter=chapter;a.chapter_count=0
    elseif op==525 then call(h,'kill_all')
    elseif op==526 then local value=F(1);a.et_protect_range=f(value*value)
    elseif op==527 then local maximum=a.life.maximum;local color=N(3);local ratio=f(F(2)/f(maximum));call(h,'life_marker',a.own_boss_id,N(1),ratio,color)
    elseif op==529 or op==530 or op==532 or op==533 then
        -- 原作rankF3/I3在低/中档均读取第0参数，F5/I5也从第0参数开始。
        local rank=world.rank;local index
        if op==529 or op==532 then index=rank>=512 and 3 or 1
        else index=rank>=600 and 5 or rank>=200 and 4 or rank>=-200 and 3 or rank>=-400 and 2 or 1 end
        local kind=op<=530 and'f'or'i';V.write(v,args[1],kind=='f'and F(index)or N(index),kind)
    elseif op==531 then
        local low,high=F(2),F(3);V.write(v,args[1],f(f(f(f(high-low)*f(world.rank+1024))/2048)+low),'f')
    elseif op==534 then
        local low,high=N(2),N(3);V.write(v,args[1],bit.tobit(trunc(bit.tobit(bit.tobit(high-low)*bit.tobit(world.rank+1024))/2048)+low),'i')
    elseif op==535 or op==536 then
        local d=math.min(world.difficulty,3);V.write(v,args[1],op==535 and N(d+2)or F(d+2),op==535 and'i'or'f')
    elseif op==540 then world.gui.boss_star_count=N(1)
    elseif op==541 then T.set(a.no_hitbox_dur,N(1))
    elseif op==542 then world.spell.flags=bit.bor(world.spell.flags,8)
    elseif op==543 then world.spell.flags=bit.bor(world.spell.flags,0x10);call(h,'hide_boss_effect')
    elseif op==544 then assign(a,0x8000000,N(1))
    elseif op==545 then call(h,'cancel_lasers')
    elseif op==546 then
        assign(a,0x10000000,N(1));a.bombshield_on_anm_main=N(2)
        a.flags_low=bit.band(a.flags_low,bit.bnot(0x20000001));a.bombshield_off_anm_main=a.anm_set_main
    elseif op==547 then call(h,'set_scale',F(1))
    elseif op==548 then v.time=f(v.time-N(math.min(world.difficulty,3)+1))
    elseif op==549 then assign(a,0x80000000,N(1))
    elseif op==550 then a.kill_group=N(1)
    elseif op==551 then call(h,'kill_group',N(1))
    elseif op==552 then a.anm_layers=N(1)
    elseif op==553 then a.hit_sound=N(1)
    elseif op==554 then call(h,'stage_logo')
    elseif op==555 then V.write(v,args[1],call(h,'enemy_alive',N(2)),'i')
    elseif op==556 then a.set_death=S(1)
    elseif op==557 then call(h,'stage_fog',N(1),N(2),N(3),F(4),F(5))
    elseif op==558 then assign(a,0x80000,N(1))
    elseif op==559 then world.manager.enemy_limit=N(1)
    elseif op==560 then call(h,'bounce_rect',F(1),F(2))
    elseif op==561 then call(h,'death_effect',a)
    elseif op==563 then assign(a,0x1000,N(1))
    elseif op==564 then a.rotation=F(1)
    elseif op==565 then a.bomb_damage_multiplier=F(1)
    elseif op==566 then if call(h,'die',a)~=0 then v.done=true end
    elseif op==567 then world.spell.flags=bit.bor(bit.band(world.spell.flags,bit.bnot(0x100)),bit.lshift(bit.band(N(1),1),8))
    elseif op==568 then a.life.is_spell=bit.bor(bit.band(a.life.is_spell,bit.bnot(1)),bit.band(N(1),1))
    elseif op==569 then
        if a.chapter_count==0 then
            a.chapter_count=N(1);if a.chapter_count>0 then world.enemies_spawned_in_chapter=bit.tobit(world.enemies_spawned_in_chapter+a.chapter_count)end
        elseif a.chapter_count==1 then a.chapter_count=N(1);world.enemies_spawned_in_chapter=bit.tobit(world.enemies_spawned_in_chapter+a.chapter_count-1)end
    elseif op==570 then
        if a.chapter_count~=0 and a.own_chapter==world.chapter then world.enemies_destroyed_in_chapter=bit.tobit(world.enemies_destroyed_in_chapter+a.chapter_count);a.chapter_count=0 end
    elseif op==571 then call(h,'kill_all_no_death')
    elseif op==629 then call(h,'fog',a,F(1),N(2))
    elseif op==630 then call(h,'std_jump',N(1))
    elseif op==631 then world.manager.life_bar_hidden=bit.band(N(1),1)
    elseif op==632 or op==639 then
        local index=N(1);assert(index>=0 and index<=2);a.func_from_ecl_func_set=index~=0 and index or nil;a.is_func_set_2=op==639 and 1 or 0
    elseif op==633 then local index=N(1);assert(index>=0 and index<=2);a.func_from_ecl_flag_ext_dmg=index~=0 and index or nil
    elseif op==634 then assert(N(1)==0,'TH16碰撞回调表只有空项');a.hit_check_callback=nil
    elseif op==637 then local index=N(1);assert(index>=1 and index<=2);call(h,'func_set',a,index)
    elseif op==638 then call(h,'score_add',a,N(1))
    elseif op==1000 then
        local s=a.drop_season;s.max_time=N(1);T.set(s.bonus_timer,s.max_time);a.drops.extra_counts[15]=N(2);s.min_count=N(3)
    elseif op==1001 then a.drop_season.damage_per_season_drop=N(1);a.drop_season.damage_accounted_for_season_drops=a.life.total_damage_including_ignored
    else error('TH16敌机状态指令遗漏：'..op)end
    return true
end
return C
