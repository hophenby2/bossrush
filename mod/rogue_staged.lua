-- 模式2的分面抽卡、通关选择与无尽路线；可变状态放在run中，随本局和录像推进。
local pool=...
local M={}
function M.position(current)
    local index=math.max(1,math.floor(current or 1))
    for number,count in ipairs(pool.STAGE_COUNTS) do
        if index<=count then return number,index,count end
        index=index-count
    end
end
function M.label(run)
    if run.overtime then
        return (run.overtime=='extend' and '∞+#' or '∞#')..math.max(1,run.overtime_index or 1)
    end
    local number,index=M.position(run.round_index or run.current or run.completed)
    return number..'#'..index
end
local function drawLegacy(seed,filters)
    local status,stages=pool.stageStatus(filters)
    assert(status.valid,status.message)
    local gen=Rand();gen:Seed(seed)
    local cards,works,remaining={},{},{}
    for _,buckets in ipairs(stages) do for _,bucket in ipairs(buckets) do
        local work=works[bucket.code]
        if not work then work={};works[bucket.code]=work end
        for _,entry in ipairs(bucket.cards) do work[#work+1]=entry;remaining[entry.key]=true end
    end end
    -- 沿正式作品顺序建表；每张卡先抽作品，卡数和已抽次数都不改变作品权重。
    local order={}
    for _,source in ipairs(pool.sources) do if works[source.code] then order[#order+1]=works[source.code] end end
    local function choose(candidates)
        local available={}
        for _,entry in ipairs(candidates) do
            if remaining[entry.key] then available[#available+1]=entry end
        end
        if #available==0 then
            -- 只重置本次所需的候选，单一作品/类型也能完成固定38战。
            for _,entry in ipairs(candidates) do remaining[entry.key]=true;available[#available+1]=entry end
        end
        local previous=cards[#cards]
        if #available>1 and previous then
            for i=#available,1,-1 do if available[i].key==previous.key then table.remove(available,i) end end
        end
        local entry=available[gen:Int(1,#available)]
        remaining[entry.key]=nil
        return entry
    end
    for number,count in ipairs(pool.STAGE_COUNTS) do
        for index=1,count do
            local spell=pool.spellAt(number,index)
            local work=order[gen:Int(1,#order)]
            local same,other,localAny={},{},{}
            for _,entry in ipairs(work) do
                if entry.stage==number then
                    localAny[#localAny+1]=entry
                    if entry.spell==spell then same[#same+1]=entry end
                elseif entry.spell==spell then other[#other+1]=entry end
            end
            local candidates=#same>0 and same or #other>0 and other or #localAny>0 and localAny or work
            cards[#cards+1]=choose(candidates)
        end
    end
    return cards
end
local function groupKey(entry)
    return tostring(entry.stage or entry.originalDifficulty or 'unknown')..':'..(entry.spell and 'spell' or 'nonspell')
end
local function copyHistory(history)
    local out={groups={},last=history and history.last}
    for group,seen in pairs(history and history.groups or {}) do
        local values={};out.groups[group]=values
        for key in pairs(seen) do values[key]=true end
    end
    return out
end
-- 路线预抽只修改副本；实际进入卡片时才记账，续玩不会把尚未打到的卡算作已出。
function M.record(run,entry)
    if run.deck_legacy then return end
    local history=run.card_history or {groups={}};run.card_history=history
    local group=groupKey(entry)
    local seen=history.groups[group]
    if not seen or seen[entry.key] then seen={};history.groups[group]=seen end
    seen[entry.key]=true;history.last=entry.key
end
local function choose(gen,buckets,history)
    local groups={}
    for _,bucket in ipairs(buckets) do for _,entry in ipairs(bucket.cards) do
        local key=groupKey(entry)
        groups[key]=groups[key] or {};groups[key][#groups[key]+1]=entry
    end end
    for key,cards in pairs(groups) do
        local seen=history.groups[key]
        if seen then
            local exhausted=true
            for _,entry in ipairs(cards) do if not seen[entry.key] then exhausted=false;break end end
            -- 只刷新已被所有作品抽完的这一面、这一类，其他面和类型的剩余池保持原样。
            if exhausted then history.groups[key]=nil end
        end
    end
    local available={}
    for _,bucket in ipairs(buckets) do
        local cards={}
        for _,entry in ipairs(bucket.cards) do
            local seen=history.groups[groupKey(entry)]
            if not seen or not seen[entry.key] then cards[#cards+1]=entry end
        end
        if #cards>0 then available[#available+1]=cards end
    end
    assert(#available>0,'当前关卡类型没有可抽取的作品')
    -- 从未耗尽作品中等权选择，等价于抽到已耗尽作品时作废重抽，避免空转死循环。
    local cards=available[gen:Int(1,#available)]
    local candidates={};for _,entry in ipairs(cards) do candidates[#candidates+1]=entry end
    if #candidates>1 and history.last then
        for i=#candidates,1,-1 do if candidates[i].key==history.last then table.remove(candidates,i) end end
    end
    local entry=candidates[gen:Int(1,#candidates)]
    local holder={card_history=history};M.record(holder,entry)
    return entry
end
function M.draw(seed,filters,run,first)
    if run and run.deck_legacy then return drawLegacy(seed,filters) end
    local status,stages=pool.stageStatus(filters)
    assert(status.valid,status.message)
    local gen=Rand();gen:Seed(seed)
    local works,order={},{}
    for _,buckets in ipairs(stages) do for _,bucket in ipairs(buckets) do
        local work=works[bucket.code]
        if not work then work={};works[bucket.code]=work end
        for _,entry in ipairs(bucket.cards) do work[#work+1]=entry end
    end end
    for _,source in ipairs(pool.sources) do if works[source.code] then order[#order+1]={code=source.code,cards=works[source.code]} end end
    local history=copyHistory(run and run.card_history)
    local cards=first and run.cards or {}
    local step=0
    for number,count in ipairs(pool.STAGE_COUNTS) do for index=1,count do
        step=step+1
        if step>=(first or 1) then
            local spell=pool.spellAt(number,index)
            local candidates
            -- 原始对应面/类型全无时才允许稀疏池补抽，耗尽不能触发跨面或换类型。
            for priority=1,4 do
                local selected={}
                for _,bucket in ipairs(order) do
                    local values={}
                    for _,entry in ipairs(bucket.cards) do
                        if priority==1 and entry.stage==number and entry.spell==spell
                            or priority==2 and entry.spell==spell
                            or priority==3 and entry.stage==number or priority==4 then
                            values[#values+1]=entry
                        end
                    end
                    if #values>0 then selected[#selected+1]={cards=values} end
                end
                if #selected>0 then candidates=selected;break end
            end
            cards[step]=choose(gen,candidates,history)
        end
    end end
    return cards
end
local choicePalette={green={80,235,130,bullet=10},red={255,90,100,bullet=2},blue={110,190,255,bullet=6}}
function M.beginChoice(run)
    GameDrops.clearPending()
    local choices={{{color='green',text='是',scale=1}},{{color='red',text='否',scale=1}}}
    if run.mode=='affixed' then
        choices={{{color='red',text='fin',scale=1}},{{color='blue',text='infinite',scale=.9}}}
        if (run.round or 1)==1 then choices[3]={{color='green',text='round2',scale=.9}} end
    elseif run.extend_unlocked then choices[3]={{color='blue',text='extend?',scale=.9}} end
    run.endless_choice={age=0,duration=GameQuiz.TIME,linear=true,colorMask=true,
        palette=choicePalette,choices=choices}
end
function M.choiceFrame(run)
    local q=run.endless_choice
    if not q or q.answer then return end
    local p=player
    if not p or not IsValid(p) then return end
    p.protect=math.max(p.protect or 0,120)
    if p.lock or p.dialog or p.hide or p.realrealreal_lock or (p.death or 0)~=0 then return end
    local previous=q.previous or {x=p.x,y=p.y}
    local oldAge=q.age;q.age=q.age+1
    GameQuiz.selection('rogue-clear',q,run.mode=='affixed' and 'continue?' or '您已通关，是否进入无尽模式',q.choices)
    q.answer=GameQuiz.contact(previous,p,oldAge,q.age,#q.choices,q.duration,q.linear,q.colorMask)
    q.previous={x=p.x,y=p.y}
end
function M.clearChoice(run)
    GameQuiz.clearSelection('rogue-clear')
    if run then run.endless_choice=nil end
end
function M.beginEndless(run,extended)
    M.clearChoice(run)
    run.overtime=extended and 'extend' or 'six'
    run.overtime_index,run.overtime_cycle,run.overtime_card_index=0,0,0
end
local specialText='WELCOME TO SPECIAL ROUND'
M.SPECIAL_INTERVAL=5
M.SPECIAL_DURATION=#specialText*M.SPECIAL_INTERVAL+18
function M.beginRound2(run,cards,special)
    M.clearChoice(run)
    run.round,run.special_round,run.round_index=2,special==true,0
    run.cards=cards
    run.overtime,run.overtime_cards=nil,nil
    if special then run.special_intro={age=0} end
end
local function nextEndlessLegacy(run)
    local deck=run.overtime_cards
    if not deck or run.overtime_card_index>=#deck then
        local previous=deck and deck[#deck] or run.cards[#run.cards]
        local buckets,total=pool.buildEndless(run.filters,run.overtime=='extend')
        assert(total>0,'无尽模式符卡池为空')
        run.overtime_cycle=run.overtime_cycle+1
        local gen=Rand();gen:Seed((run.seed+run.overtime_cycle*130363)%2147483647)
        deck={}
        local originals={}
        for i,bucket in ipairs(buckets) do
            originals[i]={};for j,entry in ipairs(bucket.cards) do originals[i][j]=entry end
        end
        for _=1,total do
            local index=gen:Int(1,#buckets)
            local bucket=buckets[index]
            if #bucket.cards==0 then
                for j,entry in ipairs(originals[index]) do bucket.cards[j]=entry end
            end
            if #bucket.cards>1 and previous then
                -- 在选定作品内避免紧邻重卡，不交换不同作品的抽签结果。
                local candidates={}
                for j,entry in ipairs(bucket.cards) do if entry.key~=previous.key then candidates[#candidates+1]=j end end
                local chosen=candidates[gen:Int(1,#candidates)]
                deck[#deck+1]=table.remove(bucket.cards,chosen)
            else deck[#deck+1]=table.remove(bucket.cards,gen:Int(1,#bucket.cards)) end
            previous=deck[#deck]
        end
        run.overtime_cards,run.overtime_card_index=deck,0
    end
    run.overtime_card_index=run.overtime_card_index+1
    run.overtime_index=run.overtime_index+1
    return deck[run.overtime_card_index]
end
function M.nextEndless(run)
    if run.deck_legacy then return nextEndlessLegacy(run) end
    local deck=run.overtime_cards
    if not deck or run.overtime_card_index>=#deck then
        local buckets,total=pool.buildEndless(run.filters,run.overtime=='extend')
        assert(total>0,'无尽模式符卡池为空')
        run.overtime_cycle=run.overtime_cycle+1
        local gen=Rand();gen:Seed((run.seed+run.overtime_cycle*130363)%2147483647)
        local history=copyHistory(run.card_history)
        history.last=history.last or run.cards[#run.cards].key
        deck={}
        for _=1,total do
            deck[#deck+1]=choose(gen,buckets,history)
        end
        run.overtime_cards,run.overtime_card_index=deck,0
    end
    run.overtime_card_index=run.overtime_card_index+1
    run.overtime_index=run.overtime_index+1
    local entry=deck[run.overtime_card_index]
    M.record(run,entry)
    return entry
end
local titles=dofile('mod/rogue_titles.lua')
local DURATION=titles.STAGE_DURATION
function M.announce(run)
    if (run.mode~='staged' and run.mode~='affixed') or run.overtime then return end
    local number,index,count=M.position(run.round_index or run.current)
    local text=index==1 and ('Stage '..number) or index==count and 'Final Spell !'
    if not text then return end
    local event={text=text,stage=number,age=0}
    if run.mode=='affixed' and run.affixes then event.preview_rows=#run.affixes.rows end
    run.banner_queue=run.banner_queue or {}
    if run.stage_banner then run.banner_queue[#run.banner_queue+1]=event else run.stage_banner=event end
end
function M.frame(run)
    local intro=run.special_intro
    if intro then
        intro.age=intro.age+1
        if intro.age>=M.SPECIAL_DURATION then run.special_intro=nil end
    end
    local a=run.stage_banner
    if not a then return end
    a.age=a.age+1
    if a.age>=DURATION then run.stage_banner=table.remove(run.banner_queue,1) end
end
function M.renderIntro(run)
    local intro=run and run.special_intro
    if not intro then return end
    titles.canvas(function()
        SetImageState('white','',Color(255,0,0,0));RenderRect('white',0,screen.width,0,screen.height)
        local width=titles.textWidth(specialText)
        local size=math.min(2.4,(screen.width-64)/width)
        local alpha=255
        local typed=#specialText*M.SPECIAL_INTERVAL
        if intro.age>typed then alpha=255*math.abs(math.cos((intro.age-typed)*math.pi/18)) end
        local text=specialText:sub(1,math.min(#specialText,math.floor(intro.age/M.SPECIAL_INTERVAL)))
        ui:RenderText('title',text,(screen.width-width*size)/2,screen.height/2,size,
            Color(alpha,255,40,40),'left','vcenter')
    end)
end
function M.alpha(run)
    return 255
end
function M.render(run)
    local a=run.stage_banner
    if not a then return end
    titles.stage(a)
end
return M
