-- TH04练习按原MAIN/HP分组入口登记；旧作没有符卡名，保留源码phase编号。
local Session=dofile('mod/GAME/original/pc98/th04_session.lua')
local World=dofile('mod/GAME/original/pc98/th04_world.lua')
local F={cases={},by_id={},roads={}}
local function add(stage,kind,boss,phase,group,character)
    local chapter=stage==6 and'EX'or tostring(stage+1)
    local title=kind=='road'and'完整道中'or kind=='midboss'and'道中头目'or('攻击阶段 '..phase..(group and(' · '..(group+1))or''))
    local row={id=480000+#F.cases+1,stage=stage,chapter=chapter,kind=kind=='midboss'and'nonspell'or kind,role=kind=='road'and'road'or kind=='midboss'and'midboss'or'boss',
        boss=boss,phase=phase,group=group,character=character,rank=stage==6 and 4 or 3,title=title,
        source={repo='N0zoM1z0/th04',commit='8468c6ff9d80b2d4b9afe419c05900f412f10c93',file='port64/'..(boss or'main_state')..'.cpp',phase=phase,group=group}}
    F.cases[#F.cases+1]=row;F.by_id[row.id]=row
    if kind=='road'then F.roads[stage]=row end
    row.script_phase=boss=='yuuka5'and(phase==13 or phase==16)or boss=='yuuka6'and(phase==6 or phase==10)or boss=='mugetsu'and phase==4 or false
end
for stage=0,6 do
    add(stage,'road')
    if stage<=3 or stage==6 then add(stage,'midboss')end
    if stage==0 then for _,phase in ipairs({2,3,4})do add(stage,'nonspell','orange',phase)end
    elseif stage==1 then for _,phase in ipairs({2,3,4,5})do add(stage,'nonspell','kurumi',phase)end
    elseif stage==2 then for group=0,4 do add(stage,'nonspell','elly',3,group)end
    elseif stage==3 then
        for group=0,3 do add(stage,'nonspell','marisa',2,group,0)end
        for _,phase in ipairs({2,4,6,8,9,11})do add(stage,'nonspell','reimu',phase,nil,1)end
    elseif stage==4 then for _,phase in ipairs({2,4,5,7,8,10,11,13,14,16,17})do add(stage,'nonspell','yuuka5',phase)end
    elseif stage==5 then for _,phase in ipairs({2,4,6,8,10,12,14,16})do add(stage,'nonspell','yuuka6',phase)end
    else
        for _,phase in ipairs({2,4,6})do add(stage,'nonspell','mugetsu',phase)end
        for _,phase in ipairs({2,3,4,5,7,8})do add(stage,'nonspell','gengetsu',phase)end
    end
end
-- 四面同一头目在2800/5600帧各出现一次；追加第二入口，不重排既有ID。
add(3,'midboss');local second=F.cases[#F.cases];second.mid_start=5600;second.title='道中头目 · 第二次遭遇';second.source.start_frame=5600
for _,row in ipairs(F.cases)do if row.role=='midboss'and row.stage==6 then row.script_phase=true end end
function F.group(w)
    if w.boss_name=='elly'then return w.actor.pattern_group
    elseif w.boss_name=='marisa'then return w.actor.variant end
end
function F.matches(w,case)
    if w.stage_id~=case.stage then return false end
    if case.kind=='road'then return w.frame==0 and not w.boss_active end
    if case.role=='midboss'then return w.midboss.actor.active and(case.mid_start==nil or case.mid_start==w.midboss.actor.start_frame)end
    return w.boss_active and w.boss_name==case.boss and World.boss(w).phase==case.phase and(case.group==nil or F.group(w)==case.group)
end
function F.prepare(s,case)
    assert(case.rank==s.world.rank,'TH04练习难度不匹配')
    assert(case.character==nil or case.character==s.route_character,'TH04四面练习需要对应的原作路线')
    local w=s.world;local host,hits=w.host,w.consume_player_hits
    s.preparing=true;w.consume_player_hits=false
    -- 仅在前置段沿原命中调用提供伤害，转段、取消、掉落与HP阈值仍由原作处理。
    -- 一次64点处于原作BYTE命中范围，避免跨过阶段初始化。
    local attacks={}
    for _,row in ipairs(F.cases)do if row.phase then
        attacks[row.boss]=attacks[row.boss]or{};attacks[row.boss][row.phase]=true
    end end
    w.host={sample_damage=function(_,kind)
        local phase=World.boss(w).phase
        local active=kind=='midboss'or kind=='boss'and attacks[w.boss_name][phase]
        if w.boss_name=='mugetsu'and phase==4 then active=false end
        return{damage=active and 64 or 0,sparks={}}
    end}
    local ticks=0
    while not F.matches(w,case)do
        assert(not s.complete,'TH04原MAIN在练习入口前结束：'..case.id)
        if w.next_stage_requested then Session.load_pending_stage(s)
        else
            local keys=s.dialog and(s.script.status=='release'and 0 or 32)or 0
            Session.refresh(s,keys,false);ticks=ticks+1
        end
        assert(ticks<250000,'TH04原MAIN未到达练习入口：'..case.id)
    end
    w.host,w.consume_player_hits=host,hits;s.preparing=false;s.selected_case=case;s.practice_preroll=ticks;s.practice_result=nil
    return ticks
end
function F.finished(s)
    local case=assert(s.selected_case);local w=s.world
    if s.practice_result then return true,s.practice_result end
    if s.complete then return true,s.result end
    if case.kind=='road'then return World.dialog_ready(w)or w.dialog_pending=='before','script_boundary'end
    if case.role=='midboss'then
        local a=w.midboss.actor;local terminal=({[0]=254,2,3,3,[6]=256})[w.stage_id]
        local ended=not a.active or a.phase>=terminal
        return ended,case.script_phase and'script_boundary'or a.hp<=0 and'defeat'or'timeout'
    end
    if F.matches(w,case)then return false end
    local result='timeout'
    if case.script_phase then result='script_boundary'
    elseif(w.frame_damage or 0)>0 then
        -- 原作HP转段发放1280点粒子；最终击破先设置patterns_or_bonus，32帧后才发放。
        -- Elly的计时分组会自行写入HP=0并发奖；没有当帧命中的边界仍记录为超时。
        for _,e in ipairs(w.events)do if e.kind=='boss_3'then result='defeat';break end end
        local b=World.boss(w);local final={orange=4,kurumi=5,elly=3,marisa=2,reimu=11,yuuka5=17,yuuka6=16,mugetsu=6,gengetsu=8}
        if final[case.boss]==case.phase and b.phase~=case.phase and b.patterns_or_bonus==1 then result='defeat'end
    end
    s.practice_result=result;return true,result
end
F.prepare=dofile('mod/GAME/original/rogue_affix_bridge.lua').preparation(F.prepare)
return F
