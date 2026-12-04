-- 战记的一次性关卡续玩点。只保存位置、卡片/词条、残雷和本局Miss/Bomb计数。
-- 放入当前用户的Score.dat，沿用存档的原子提交；不保存对象、随机种子或完整lstg.var。
local C={KEY='war_chronicle_checkpoint'}
local function live()
    return not ext.replay.IsReplay() and not (GameNet and GameNet.active())
end
local function integer(n) return type(n)=='number' and n==math.floor(n) and n>=0 and n<1e12 end
function C.position(run)
    local round=run.special_round and 'S2' or tostring(run.round or 1)
    return round..(run.overtime and ':I:' or ':R:')..tostring(run.overtime and run.overtime_index or run.round_index or run.current)
end
function C.decodePosition(position)
    if type(position)~='string' then return end
    local round,branch,index=position:match('^(%w+):([RIC]):(%d+)$')
    index=tonumber(index)
    if (round~='1' and round~='2' and round~='S2') or not integer(index) or index<1
        or branch~='I' and index>38 or branch=='C' and index~=38 then return end
    local number=round=='1' and 1 or 2
    local current=(branch=='I' and number*38 or (number-1)*38)+index
    return {round=number,special_round=round=='S2',index=index,infinite=branch=='I',cleared=branch=='C',current=current}
end
function C.peek()
    local c=scoredata[C.KEY]
    if type(c)~='table' or c.version~=1 or (c.state~='ready' and c.state~='used')
        or type(c.pending)~='boolean' or not C.decodePosition(c.position) or type(c.card)~='table'
        or type(c.card.key)~='string' or type(c.card.name)~='string' or type(c.tags)~='table'
        or #c.tags<1 or #c.tags>4 then return end
    for _,key in ipairs({'life','bombs','gauge','misses','bombUses'})do if not integer(c[key])then return end end
    for _,id in ipairs(c.tags)do if type(id)~='string' or not RogueAffixes.terms[id]then return end end
    return c
end
function C.copy(c)
    local tags={};for i,id in ipairs(c.tags)do tags[i]=id end
    return {version=1,state=c.state,pending=c.pending,position=c.position,
        card={key=c.card.key,name=c.card.name},tags=tags,life=c.life,bombs=c.bombs,gauge=c.gauge,
        misses=c.misses,bombUses=c.bombUses}
end
function C.available() local c=C.peek();return c and c.state=='ready' or false end
function C.discard()
    if not live() then return end
    scoredata[C.KEY]=nil;SaveScoreData()
end
local function store(run,entry,position,state)
    local p=assert(lstg.var.upgrades.players[1])
    local tags={};for i,id in ipairs(run.affixes.rows)do tags[i]=id end
    scoredata[C.KEY]={version=1,state=state or (run.completed>0 and 'ready' or 'used'),pending=true,
        position=position or C.position(run),card={key=entry.key,name=entry.title},tags=tags,
        life=math.max(0,RogueTen.missLimit(run)-1-(lstg.var.dead or 0)),
        bombs=p.bombs,gauge=p.bomb_fraction,misses=lstg.var.dead or 0,bombUses=run.affix_bombs or 0}
    SaveScoreData()
end
function C.enter(run,entry)
    if not live() then return end
    if run.resume_current==run.current then
        local c=assert(C.peek(),'续玩点已失效')
        assert(c.state=='ready' and c.position==(run.resume_position or C.position(run)) and c.card.key==entry.key,'续玩点已经使用')
        c.state='used';c.pending=true;SaveScoreData()
        return
    end
    store(run,entry)
end
function C.cardCleared(run,entry)
    if not live() or run.overtime or run.round_index~=38 then return end
    -- 周目末尾没有下一张卡，仍落盘本次通过；重新打开时重打末卡，不重复计科技。
    -- 已消费的点即使再次击破也保持损毁，只有进入新的卡位才能重新获得可读点。
    store(run,entry,C.position(run):gsub(':R:',':C:'),run.resume_current==run.current and 'used' or 'ready')
end
function C.restore(run,c)
    local pos=assert(C.decodePosition(c.position))
    run.round,run.special_round,run.round_index=pos.round,pos.special_round,pos.index
    run.current,run.completed=pos.current-1,pos.current-1
    run.resume_current,run.restore_card,run.restore_tags=pos.current,c.card.key,c.tags
    run.resume_position=c.position
    run.tech_baseline=pos.current-(pos.cleared and 0 or 1)
    run.cleared=pos.round==2 or pos.infinite or pos.cleared
    run.affix_bombs=c.bombUses
    run.extra_lives=c.life+c.misses-(RogueTen.missLimit({})-1);run.affix_life_penalty=0
    if pos.infinite then
        run.overtime='extend';run.overtime_index=pos.index-1
        run.overtime_cycle,run.overtime_card_index=0,0
    end
    lstg.var.dead=c.misses
    local p=assert(lstg.var.upgrades.players[1]);p.bombs,p.bomb_fraction=c.bombs,c.gauge
end
-- 结算与状态标记随同一次Score.dat提交，闪退重启不会重复弹同一份结算。
function C.settled(run)
    if run.mode~='affixed' or not live()then return end
    local c=C.peek();if not c then return end
    c.pending=false
    if run.exit_reason~='quit' and not run.interrupted then c.state='used' end
end
local function result(c)
    local pos=C.decodePosition(c.position)
    return {mode='affixed',finished=true,no_replay=true,already_settled=not c.pending,
        round=pos.round,special_round=pos.special_round,round_index=pos.index,
        overtime=pos.infinite and 'extend' or nil,overtime_index=pos.infinite and pos.index or nil,
        current=pos.current,completed=pos.current-(pos.cleared and 0 or 1),won=pos.round==2 or pos.infinite or pos.cleared,
        score=0,captures=0,misses=c.misses,affix_bombs=c.bombUses,tech_earned=0}
end
function C.abandon()
    if not live() or not C.available()then return end
    local c=C.peek();local run=result(c);run.exit_reason='abandon'
    -- 先损毁续玩资格；尚未结算的局仍由原待结算标记接续。
    c.state='used';SaveScoreData()
    return run
end
function C.interrupted()
    local c=C.peek();if not c or not c.pending then return end
    local run=result(c);run.interrupted=true
    return run
end
WarChronicleSave=C
return C
