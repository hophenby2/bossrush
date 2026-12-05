-- 直接执行挑战抽卡模块：作品稀疏、缺面或耗尽时，也必须先等权抽作品。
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
        assert(low==1 and high==2,'作品已被缺面、卡数或耗尽过滤')
        return draw
    end
    return high
end} end
local M=assert(loadfile('mod/rogue_staged.lua'))(pool)
for _,source in ipairs({1,2}) do
    draw,calls=source,{}
    local route=M.draw(1,{})
    assert(#route==38 and #calls==76,'每张卡必须各调用一次作品和卡片随机')
    for i,e in ipairs(route) do
        assert(e.source==(source==1 and 'A' or 'B'),'未先按作品选择')
        if source==1 then assert(e==small[1],'稀疏作品应只在自己范围内补抽') end
        checks=checks+1
    end
end
draw,calls=1,{}
local run={seed=1,filters={},overtime='six',overtime_cycle=0,overtime_card_index=0,overtime_index=0,cards={small[1]}}
for i=1,80 do assert(M.nextEndless(run).source=='A','无尽路线因卡数少排除了选中作品');checks=checks+1 end
print('挑战与无尽先抽作品、再抽卡片检查通过：'..checks)
