-- 战记的一次性关卡续玩点，记录局内位置、库存、计数与结算流水。
-- 放入当前用户的Score.dat，沿用存档的原子提交；不保存对象、随机种子或完整lstg.var。
local C={KEY='war_chronicle_checkpoint'}
local endings={death=true,clear=true,fin=true,abandon=true,unrecoverable=true}
local function live()
    return not ext.replay.IsReplay() and not (GameNet and GameNet.active())
end
local function integer(n) return type(n)=='number' and n==math.floor(n) and n>=0 and n<1e12 end
local function copyDeck(deck)
    if deck==nil then return end
    if type(deck)~='table' or type(deck.groups)~='table' or deck.last~=nil and type(deck.last)~='string' then return end
    local out={groups={},last=deck.last}
    local count=0
    for group,seen in pairs(deck.groups) do
        if type(group)~='string' or type(seen)~='table' then return end
        local values={};out.groups[group]=values
        for key,value in pairs(seen) do
            count=count+1
            if count>10000 or type(key)~='string' or value~=true then return end
            values[key]=true
        end
    end
    return out
end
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
local function resultRecord()
    local c=scoredata[C.KEY]
    if type(c)~='table' or (c.version~=1 and c.version~=2 and c.version~=3) or (c.state~='ready' and c.state~='used')
        or type(c.pending)~='boolean' or not C.decodePosition(c.position) then return end
    for _,key in ipairs({'life','bombs','gauge','misses','bombUses'})do if not integer(c[key])then return end end
    if c.version>=2 and c.tech~=nil and (type(c.tech)~='table' or not integer(c.tech.id) or c.tech.id<1
        or not integer(c.tech.baseline) or c.tech.baseline>C.decodePosition(c.position).current) then return end
    if c.deck~=nil and not copyDeck(c.deck) then return end
    if c.ending and (type(c.ending)~='table' or not integer(c.ending.completed) or type(c.ending.won)~='boolean'
        or not ({death=true,clear=true,fin=true,abandon=true})[c.ending.reason]) then return end
    return c
end
function C.peek()
    local c=resultRecord()
    if not c or type(c.card)~='table'
        or type(c.card.key)~='string' or type(c.card.name)~='string' or type(c.tags)~='table'
        or #c.tags<1 or #c.tags>4 then return end
    for _,id in ipairs(c.tags)do if type(id)~='string' or not RogueAffixes.terms[id]then return end end
    return c
end
function C.copy(c)
    local tags={};for i,id in ipairs(c.tags)do tags[i]=id end
    return {version=c.version,state=c.state,pending=c.pending,position=c.position,
        card={key=c.card.key,name=c.card.name},tags=tags,life=c.life,bombs=c.bombs,gauge=c.gauge,
        misses=c.misses,bombUses=c.bombUses,
        deck=copyDeck(c.deck),
        tech=c.tech and {id=c.tech.id,baseline=c.tech.baseline} or nil,
        ending=c.ending and {reason=c.ending.reason,completed=c.ending.completed,won=c.ending.won} or nil}
end
function C.available() local c=C.peek();return c and c.state=='ready' or false end
function C.discard()
    if not live() then return end
    scoredata[C.KEY]=nil;SaveScoreData()
end
local function store(run,entry,position,state)
    local p=assert(lstg.var.upgrades.players[1])
    local tags={};for i,id in ipairs(run.affixes.rows)do tags[i]=id end
    scoredata[C.KEY]={version=3,state=state or 'ready',pending=true,
        position=position or C.position(run),card={key=entry.key,name=entry.title},tags=tags,
        life=math.max(0,RogueTen.missLimit(run)-1-(lstg.var.dead or 0)),
        bombs=p.bombs,gauge=p.bomb_fraction,misses=lstg.var.dead or 0,bombUses=run.affix_bombs or 0,
        deck=copyDeck(run.card_history),
        tech=run.tech and {id=run.tech.id,baseline=run.tech_baseline or 0} or nil}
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
    run.card_history=copyDeck(c.deck)
    -- 旧版已逐卡入账；新版沿用整局流水和已结算基线，把此前未兑现的过卡一起结算。
    run.tech_baseline=c.tech and c.tech.baseline or pos.current-(pos.cleared and 0 or 1)
    if c.tech and run.tech then run.tech.id=c.tech.id end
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
function C.finish(run)
    if run.mode~='affixed' or not endings[run.exit_reason] or not live() then return end
    local c=resultRecord();if not c then return end
    -- 先保存真实结束意图；若结算界面打开前闪退，重启后仍能完成这次结算。
    c.state='used'
    if run.tech then c.version=3;c.tech={id=run.tech.id,baseline=run.tech_baseline or 0} end
    c.ending={reason=run.exit_reason,completed=run.completed,won=run.won==true}
    SaveScoreData()
end
-- 结算与状态标记随同一次Score.dat提交，闪退重启不会重复弹同一份结算。
function C.settled(run)
    if run.mode~='affixed' or not endings[run.exit_reason] or not live()then return end
    local c=resultRecord();if not c then return end
    c.pending=false
    c.state='used'
end
local function result(c)
    local pos=C.decodePosition(c.position)
    local completed=c.ending and c.ending.completed or pos.current-(pos.cleared and 0 or 1)
    local won=pos.round==2 or pos.infinite or pos.cleared
    if c.ending then won=c.ending.won end
    return {mode='affixed',finished=true,no_replay=true,already_settled=not c.pending,
        round=pos.round,special_round=pos.special_round,round_index=pos.index,
        overtime=pos.infinite and 'extend' or nil,overtime_index=pos.infinite and pos.index or nil,
        current=pos.current,completed=completed,won=won,
        score=0,captures=0,misses=c.misses,affix_bombs=c.bombUses,tech_earned=0,
        tech=c.tech and {id=c.tech.id,effects={}} or nil,
        tech_baseline=c.tech and c.tech.baseline or pos.current-(pos.cleared and 0 or 1)}
end
function C.abandon()
    if not live() or not C.available()then return end
    local c=C.peek();local run=result(c);run.exit_reason='abandon'
    -- 先损毁续玩资格；尚未结算的局仍由原待结算标记接续。
    c.state='used';SaveScoreData()
    return run
end
function C.hasPending() local c=resultRecord();return live() and c and c.pending or false end
function C.interrupted(unrecoverable)
    if not live() then return end
    local c=resultRecord();if not c or not c.pending or not unrecoverable and C.available() then return end
    local run=result(c);run.interrupted=true;run.exit_reason=c.ending and c.ending.reason or 'unrecoverable'
    return run
end
WarChronicleSave=C
return C
