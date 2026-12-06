-- 直接执行正式抽卡模块，覆盖类型不足、跨周目、无尽换轮和续玩历史。
local function entry(source,stage,id,spell)
    return {key=source..':'..stage..':'..id,source=source,stage=stage,spell=spell,title='测试卡'}
end
local works={A={},B={}}
local stages,groups={},{}
for number=1,6 do
    stages[number]={}
    for _,code in ipairs({'A','B'}) do
        local cards={};stages[number][#stages[number]+1]={code=code,cards=cards}
        for id=1,code=='A' and 4 or 7 do
            local card=entry(code,number,id,id>(code=='A' and 1 or 2))
            cards[#cards+1]=card;works[code][#works[code]+1]=card
        end
        for _,card in ipairs(cards)do
            local key=number..':'..(card.spell and 'spell' or 'nonspell')
            groups[key]=groups[key]or {};groups[key][#groups[key]+1]=card
        end
    end
end
local pool={sources={{code='A'},{code='B'}},STAGE_COUNTS={4,5,6,7,7,9}}
GameQuiz={clearSelection=function()end}
pool.stageStatus=function() return {valid=true},stages end
pool.spellAt=function(number,index)return index%2==0 or index==pool.STAGE_COUNTS[number]end
local endless={}
for _,code in ipairs({'A','B'}) do
    local cards={}
    for _,card in ipairs(works[code]) do if card.stage==6 and card.spell then cards[#cards+1]=card end end
    for id=1,3 do cards[#cards+1]=entry(code,7,id,true) end
    endless[#endless+1]={code=code,cards=cards}
end
pool.buildEndless=function()
    local total=0;for _,bucket in ipairs(endless)do total=total+#bucket.cards end
    return endless,total
end
Rand=function()
    local value=1
    return {Seed=function(_,seed)value=seed%2147483646+1 end,
        Int=function(_,a,b)value=value*48271%2147483647;return a+math.floor(value/2147483647*(b-a+1))end}
end
local M=assert(loadfile(arg[1] or 'mod/rogue_staged.lua'))(pool)
local checks=0
local function check(ok,label)assert(ok,label);checks=checks+1 end
local function signature(history)
    local keys={}
    for group,seen in pairs(history and history.groups or {}) do for key in pairs(seen)do keys[#keys+1]=group..'/'..key end end
    table.sort(keys);return table.concat(keys,',')..'/'..tostring(history and history.last)
end
local function audit(seen,card,universe)
    local group=card.stage..':'..(card.spell and 'spell' or 'nonspell')
    local used=seen[group] or {};seen[group]=used
    if used[card.key] then
        for _,candidate in ipairs(universe[group])do
            check(used[candidate.key],'所有作品该面该类型尚未耗尽就重复：'..card.key..'，缺少'..candidate.key)
        end
        used={};seen[group]=used
    end
    used[card.key]=true
end
for seed=1,100 do
    local run={seed=seed,filters={},round=1}
    local used={}
    for round=1,2 do
        run.cards=M.draw(seed+round*524287,{},run)
        local step=0
        for number,count in ipairs(pool.STAGE_COUNTS)do for index=1,count do
            step=step+1;local card=run.cards[step]
            check(card.stage==number and card.spell==pool.spellAt(number,index),'非符/符卡牌池独立，不能换面或换类型避开耗尽')
            audit(used,card,groups);M.record(run,card)
        end end
    end
    local before=signature(run.card_history)
    M.draw(seed,{},run)
    check(signature(run.card_history)==before,'预抽路线不能将尚未进入的卡记为已出')
    local infiniteGroups={}
    for _,bucket in ipairs(endless)do for _,card in ipairs(bucket.cards)do
        local key=card.stage..':'..(card.spell and 'spell' or 'nonspell')
        infiniteGroups[key]=infiniteGroups[key]or {};infiniteGroups[key][#infiniteGroups[key]+1]=card
    end end
    M.beginEndless(run,true)
    for i=1,150 do audit(used,M.nextEndless(run),infiniteGroups)end
    check(run.overtime_cycle>1,'覆盖无尽重新建牌堆时继续保留去重记录')
end
-- 使用真实续玩白名单序列化，不保存预抽路线、种子或对象。
ext={replay={IsReplay=function()return false end}};scoredata={};SaveScoreData=function()end
lstg={var={dead=0,upgrades={players={{bombs=3,bomb_fraction=0}}}}}
RogueAffixes={terms={hp_more={}}};RogueTen={missLimit=function()return 3 end}
local C=dofile('mod/war_chronicle_save.lua')
local run={mode='affixed',seed=31,filters={},current=2,round_index=2,affixes={rows={'hp_more'}}}
run.cards=M.draw(31,{})
M.record(run,run.cards[1]);M.record(run,run.cards[2]);C.enter(run,run.cards[2])
local point=C.copy(C.peek());local stored=signature(point.deck)
check(point.version==3 and not point.seed and not point.cards,'第3版存档只新增轻量抽卡历史')
M.record(run,run.cards[3]);check(signature(point.deck)==stored,'存档历史不与运行表共享')
local resumed={mode='affixed',cards=M.draw(91,{}),seed=91,filters={}}
C.restore(resumed,point)
check(signature(resumed.card_history)==stored,'继续游戏恢复本局已经实际出过的卡')
local pending=resumed.cards
M.draw(91,{},resumed,resumed.round_index+1)
check(resumed.cards==pending and signature(resumed.card_history)==stored,'只重抽续玩卡之后的路线且不提前记账')
local restoredSeen={}
for _,card in ipairs({run.cards[1],run.cards[2]})do audit(restoredSeen,card,groups)end
for i=3,38 do audit(restoredSeen,resumed.cards[i],groups);M.record(resumed,resumed.cards[i])end
check(signature(point.deck)==stored,'恢复和后续抽卡均不修改原续玩点')
for _,version in ipairs({1,2})do
    local old=C.copy(point);old.version=version;old.deck=nil
    local legacy={mode='affixed'};C.restore(legacy,old)
    check(not legacy.card_history,'兼容缺少抽卡历史的旧存档，不编造旧局记录')
end
local bad=C.copy(point);bad.deck.groups['A:1']={bad='对象'};scoredata[C.KEY]=bad
check(not C.peek(),'拒绝非法历史字段')
local legacy=M.draw(17,{}, {deck_legacy=true})
check(#legacy==38,'旧录像仍能走原38张抽卡分支')
print('按面/类型全部作品耗尽才刷新、跨周目/无尽及续玩历史检查通过：'..checks..'项')
