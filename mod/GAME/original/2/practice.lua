-- 封魔录没有符卡系统；按原HP区间、状态机及函数表登记全部可达攻击。
local S=dofile('mod/GAME/original/pc98/th02_session.lua')
local F={cases={},by_id={},roads={}}
local names={'rika','meira','stones','marisa','mima','sigma'}
local function add(stage,kind,phase,pattern,mid_row)
    local row={id=470000+#F.cases+1,stage=stage,chapter=stage==5 and'EX'or tostring(stage+1),kind=kind=='midboss'and'nonspell'or kind,
        role=kind=='road'and'road'or kind=='midboss'and'midboss'or'boss',boss=names[stage+1],rank=stage==5 and 4 or 3,phase=phase,pattern=pattern,mid_row=mid_row,
        source={repo='N0zoM1z0/th02',commit='b54e333d5f9594928fceaf7150483399f9c8a0b0',file=kind=='road'and'src/main/units/main_01a.cpp'or('src/main/boss/'..names[stage+1]..'.cpp'),phase=phase,pattern=pattern}}
    row.title=kind=='road'and'完整道中'or kind=='midboss'and('道中头目'..(mid_row==0x660 and' · 第二次遭遇'or''))or('攻击阶段 '..phase..(pattern~=nil and(' · '..pattern)or''))
    row.script_phase=kind=='midboss'or stage~=0
    -- 魔法球只进行有限轮随机攻击，任意种子不保证遍历函数表。
    -- 独立入口从已验证的原MAIN种子自然前行；不改写攻击编号、球HP或随机数游标。
    if stage==3 and phase==2 then row.entry_seed=12345 end
    -- 里香三段只有HP门；明罗末段把每次回调结束后的pattern固定为1，直到击破。
    row.no_timeout=kind=='nonspell'and(stage==0 or stage==1 and phase==2 and pattern==1)
    if kind=='midboss'and stage==2 then row.source.file='src/main/midboss/m3.cpp'end
    F.cases[#F.cases+1]=row;F.by_id[row.id]=row;if kind=='road'then F.roads[stage]=row end
end
for stage=0,5 do
    add(stage,'road')
    if stage~=4 then add(stage,'midboss',nil,nil,stage==3 and 944 or nil)end
    if stage==0 then for phase=0,2 do add(stage,'nonspell',phase)end
    elseif stage==1 then for phase,n in ipairs({4,3,2})do for pattern=0,n-1 do add(stage,'nonspell',phase-1,pattern)end end
    elseif stage==2 then
        add(stage,'nonspell',1);add(stage,'nonspell',2)
        for _,q in ipairs({{4,6},{6,4},{8,6}})do for pattern=0,q[2]-1 do add(stage,'nonspell',q[1],pattern)end end
    elseif stage==3 then
        add(stage,'nonspell',0);add(stage,'nonspell',1)
        for pattern=-3,6 do add(stage,'nonspell',2,pattern)end
    elseif stage==4 then
        for _,q in ipairs({{1,3},{3,3},{5,3},{7,8},{9,3}})do for pattern=0,q[2]-1 do add(stage,'nonspell',q[1],pattern)end end
        -- phase 7的函数表第8项由原循环的 >7 回卷排除；phase 5仍覆盖同一18eb8攻击。
    else for _,q in ipairs({{1,3},{3,2},{5,2},{7,2},{9,3}})do for pattern=0,q[2]-1 do add(stage,'nonspell',q[1],pattern)end end end
end
add(3,'midboss',nil,nil,0x660)
function F.actor(w)return assert(w.actors[names[w.context.stage_id+1]])end
function F.phase(w)
    local id=w.context.stage_id;local a=F.actor(w)
    if id==0 then return w.common.damage<700 and 0 or w.common.damage<1400 and 1 or 2
    elseif id==4 then return a.word_26c68 else return a.phase end
end
function F.pattern(w)local a=F.actor(w);return w.context.stage_id==4 and a.word_26c6a or a.pattern end
function F.matches(s,row)
    local w=s.world;if not w.initialized or w.context.stage_id~=row.stage or w.clock.stage~=row.stage then return false end
    if row.kind=='road'then return not w.boss_active and w.clock.stage_frame==0 end
    if row.role=='midboss'then
        -- 第一次魔理沙退场会先写下次触发行，再由次帧清除mid_active，不能把该瞬间当成第二次遭遇。
        return w.mid_active and not w.boss_active and(row.mid_row==nil or row.mid_row==w.context.midboss_tile_row and w.clock.rows>=row.mid_row)
    end
    return w.boss_active and not s.in_dialog and w.common.killed==0 and F.phase(w)==row.phase and(row.pattern==nil or F.pattern(w)==row.pattern)
end
function F.prepare(s,row)
    assert(row.rank==s.world.context.rank,'TH02练习难度不匹配');local w=s.world;local previous=w.services.sample_damage;s.preparing=true
    w.services.sample_damage=function(world,x,y,width,height)
        if world.context.stage_id~=row.stage then return 2 end
        if row.role=='midboss'or row.kind=='road'then return 0 end
        if not world.boss_active then return 2 end
        if row.stage==3 and row.phase==2 then
            -- 原本体48×48和魔法球24×32使用不同命中调用。先保留本体，按原球HP开盾。
            if width==48 and height==48 then return 0 end
            if row.pattern>=1 then return 0 end;return 1
        end
        if F.phase(world)==row.phase then return 0 end;return 2
    end
    local ticks=0
    while not F.matches(s,row)do
        assert(not s.complete,'TH02原流程在练习入口之前结束：'..row.id)
        if w.next_stage_requested then S.next_stage(s)end
        w.player.invincibility=203;S.refresh(s,s.refreshes%16>=8 and 16 or 0);ticks=ticks+1
        assert(ticks<=300000,'TH02原流程未到达练习入口：'..row.id)
    end
    w.services.sample_damage=previous;s.preparing=false;s.selected_case=row;s.practice_preroll=ticks;s.practice_result=nil;s.practice_start_frame=w.completed_frames;return ticks
end
function F.finished(s)
    local row=assert(s.selected_case);local w=s.world;if s.practice_result then return true,s.practice_result end
    if s.complete then return true,s.result end
    local ended
    if row.kind=='road'then ended=w.clock.done
    elseif row.role=='midboss'then ended=not w.mid_active
    else ended=not F.matches(s,row)end
    if ended then
        s.practice_result=row.role=='boss'and(row.stage==0 or w.common.killed~=0)and'defeat'or'script_boundary';return true,s.practice_result
    end
    return false
end
F.prepare=dofile('mod/GAME/original/rogue_affix_bridge.lua').preparation(F.prepare)
return F
