-- 有剩余卡的作品等权抽取；已耗尽或原本缺面的作品抽签作废。
local function entry(source,id,stage,spell)
    return {key=source..':'..id,source=source,cardId=id,stage=stage,spell=spell}
end
local small={entry('A',1,1,false)}
local large={}
for stage=1,6 do for id=1,3 do for _,spell in ipairs({false,true}) do
    large[#large+1]=entry('B',stage*100+id*2+(spell and 1 or 0),stage,spell)
end end end
local counts={4,5,6,7,7,9}
local pool={sources={{code='A'},{code='B'}},STAGE_COUNTS=counts}
function pool.spellAt(number,index) return index%2==0 or index==counts[number] end
function pool.stageStatus()
    return {valid=true},{{{code='A',cards=small},{code='B',cards=large}}}
end
function pool.buildEndless() return {{cards={small[1]}},{cards={unpack(large)}}},#large+1 end
local draw,calls,checks=1,{},0
Rand=function() return {Seed=function()end,Int=function(_,low,high)
    calls[#calls+1]={low,high}
    if #calls%2==1 then
        return math.min(draw,high)
    end
    return high
end} end
local M=assert(loadfile('mod/rogue_staged.lua'))(pool)
for _,source in ipairs({1,2}) do
    draw,calls=source,{}
    local run={};run.cards=M.draw(1,{},run)
    assert(#run.cards==38 and #calls==76,'每张卡仅各抽一次有效作品和卡片，无空转重抽')
    assert(calls[1][2]==2 and calls[2][2]==(source==1 and 1 or 3),'作品等权，不能按候选卡数量加权')
    if source==1 then
        assert(run.cards[1]==small[1] and run.cards[3].source=='B','A非符已耗尽，仍有B非符时不能刷新A')
        assert(calls[5][2]==1,'有效抽签排除耗尽作品，等价于作废后重抽')
    end
    local step=0
    for number,count in ipairs(counts)do for index=1,count do
        step=step+1;local card=run.cards[step]
        assert(card.stage==number and card.spell==pool.spellAt(number,index),'其余作品尚有候选时不能跨面或换类型补抽')
        M.record(run,card);checks=checks+1
    end end
    local before=run.card_history
    local round2=M.draw(2,{},run)
    assert(run.card_history==before,'二周目生成不丢弃原池')
    if source==1 then assert(round2[1].source=='B','二周目仍排除上周目已耗尽的A一面非符')end
end
-- 单一作品、单一类型：该类型全池只有一张，耗尽后允许刷新且不会死循环。
local original=pool.stageStatus
pool.stageStatus=function()return {valid=true},{{{code='A',cards=small}}}end
draw,calls=1,{}
local sparse=M.draw(1,{})
for _,card in ipairs(sparse)do assert(card==small[1],'总池缺面/类型时仍可补足38战');checks=checks+1 end
pool.stageStatus=original
print('作品等权、耗尽抽签作废、跨作品统一刷新与二周目沿用检查通过：'..checks)
