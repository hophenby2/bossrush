-- 怪绮谈按原MAIN的可攻击phase登记，双人战保留三组攻击及两条存活者路线。
local Scene=dofile('mod/GAME/original/pc98/th05_session.lua')
local F={cases={},by_id={},roads={}}
local function add(stage,role,name,phase,group,script)
    local row={id=490001+#F.cases,stage=stage,chapter=stage==6 and'EX'or tostring(stage+1),kind=role=='road'and'road'or'nonspell',role=role,boss=name,phase=phase,group=group,
        rank=stage==6 and 4 or 3,title=role=='road'and'完整道中'or('攻击阶段 '..phase..(group and(' · '..(group+1))or'')),script_phase=script==true,
        source={repo='N0zoM1z0/th05',commit='9cf452a093da15cb34f3f08092d1b464cf40d282',file=role=='boss'and('src/main/boss/'..name..'/update.cpp')or role=='road'and'src/main/runtime/gameplay_loop.cpp'or'src/main/midboss',phase=phase,group=group}}
    F.cases[#F.cases+1]=row;F.by_id[row.id]=row;if role=='road'then F.roads[stage]=row end
end
for stage=0,6 do
    add(stage,'road')
    if stage==0 then add(stage,'midboss',nil,3)
    elseif stage==1 then add(stage,'midboss',nil,1);add(stage,'midboss',nil,2)
    elseif stage~=5 then add(stage,'midboss',nil,1)end
    local name,phases
    if stage==0 then name,phases='sara',{2,3,4}
    elseif stage==1 then name,phases='louise',{2,4,5,7}
    elseif stage==2 then name,phases='alice',{2,3,5,6,8,9,11,12,14}
    elseif stage==3 then
        for group=0,2 do add(stage,'boss','mai_yuki',2,group)end
        for _,survivor in ipairs({'yuki','mai'})do for _,phase in ipairs({3,5,7,9})do add(stage,'boss',survivor,phase)end end
    elseif stage==4 then name,phases='yumeko',{2,4,5,7,8,10}
    elseif stage==5 then name,phases='shinki',{2,3,5,6,7,8,9,10,12}
    else name,phases='exalice',{2,4,6,8,10,12,14,16,17}end
    for _,phase in ipairs(phases or{})do add(stage,'boss',name,phase,nil,name=='alice'and(phase==2 or phase==5 or phase==8 or phase==11)or name=='shinki'and(phase==5 or phase==8))end
end
function F.group(w)local state=w.boss.phase_state;return state<9 and 0 or state<14 and 1 or 2 end
function F.matches(w,row)
    if w.c.stage_id~=row.stage then return false end
    if row.role=='road'then return w.c.frame==0 and w.c.boss_update==w.c.null_far end
    if row.role=='midboss'then return w.c.midboss_active~=0 and w.midboss.phase==row.phase end
    return w.c.boss_update~=w.c.null_far and w.boss_name==row.boss and w.boss.phase==row.phase and(row.group==nil or F.group(w)==row.group)
end
function F.prepare(s,row)
    local w=s.world;assert(row.rank==w.c.rank,'TH05练习难度不匹配')
    local sample,before,update=w.services.sample_damage,w.services.before_player,w.services.update_player
    s.preparing=true
    w.services.before_player=function(world)world.player.invincibility=203 end
    w.services.update_player=nil
    local attacks={};for _,r in ipairs(F.cases)do if r.role=='boss'and not r.script_phase then attacks[r.boss]=attacks[r.boss]or{};attacks[r.boss][r.phase]=true end end
    w.services.sample_damage=function(world,kind,owner)
        if kind=='enemy'or kind=='beam'or kind=='puppet'then return 0 end
        if kind=='boss'and not(attacks[world.boss_name]and attacks[world.boss_name][world.boss.phase])then return 0 end
        if kind=='boss'and world.boss_name=='mai_yuki'then
            if row.boss~='mai_yuki'and(row.boss=='mai'and owner~=world.boss2 or row.boss~='mai'and owner==world.boss2)then return 0 end
        end
        return 64
    end
    local ticks=0
    while not F.matches(w,row)do
        assert(not s.complete,'TH05原MAIN在练习入口前结束：'..row.id)
        if w.next_stage_requested then Scene.load_pending_stage(s)
        else
            local keys=w.pending and s.dialog.wait and s.dialog.wait.kind=='press'and 32 or 0
            Scene.refresh(s,keys,0);ticks=ticks+1
        end
        assert(ticks<300000,'TH05原MAIN未到达练习入口：'..row.id)
    end
    w.services.sample_damage,w.services.before_player,w.services.update_player=sample,before,update
    s.preparing=false;s.selected_case,s.practice_preroll,s.practice_result=row,ticks,nil;return ticks
end
function F.finished(s)
    local row=assert(s.selected_case);local w=s.world
    if s.practice_result then return true,s.practice_result end
    if s.complete then return true,s.result end
    if row.role=='road'then return w.pending~=nil or w.c.boss_update~=w.c.null_far,'script_boundary'end
    if F.matches(w,row)then return false end
    local result='timeout'
    if row.script_phase then result='script_boundary'
    elseif row.boss=='mai_yuki'then
        -- 双人战先读取上一帧留下的总HP，再处理本帧命中；换组帧可以没有新伤害。
        local total=(w.boss.hp+w.boss2.hp+32768)%65536-32768
        if row.group==0 and total<5500 or row.group==1 and total<2250 or w.boss.phase>=253 and w.boss.phase_state==1 then result='defeat'end
    else
        -- Alice人偶爆炸在若干帧后间接扣本体HP；结束帧可能没有新的Shots命中。
        -- 原击破奖金/phase_state才是结束原因，不能把当帧直击伤害当成必要条件。
        if row.role=='midboss'then
            if w.midboss.hp<=(row.stage==1 and row.phase==1 and 400 or 0)then result='defeat'end
        elseif w.boss.phase>=253 and w.boss.phase_state~=0 then result='defeat'
        else for _,e in ipairs(w.events)do if e.kind=='pointnum'and e.value.yellow and e.value.points==1000 then result='defeat';break end end end
    end
    s.practice_result=result;return true,result
end
F.prepare=dofile('mod/GAME/original/rogue_affix_bridge.lua').preparation(F.prepare)
return F
