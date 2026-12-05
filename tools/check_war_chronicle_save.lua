-- 一次性续玩点的白名单与生命周期；仅用内存存档，不访问User和replay。
local checks,writes=0,0
local function check(ok,label)assert(ok,label);checks=checks+1 end
local replay=false
ext={replay={IsReplay=function()return replay end}}
scoredata={};SaveScoreData=function()writes=writes+1 end
lstg={var={dead=3,upgrades={players={{bombs=7,bomb_fraction=12345,red=90000,blue=80000}}}}}
local A=dofile('mod/rogue_affixes.lua')
RogueTen={missLimit=function(run)return 3+(run.extra_lives or 0)-(run.affix_life_penalty or 0)end}
local C=dofile('mod/war_chronicle_save.lua')
local entry={key='TH31:1',title='测试卡'}
local run={mode='affixed',round=1,round_index=5,current=5,completed=4,extra_lives=2,
    seed=123,score=999,affix_bombs=2,affixes={rows={'hp_more','laser_array_2'}}}
C.enter(run,entry)
local saved=C.copy(assert(C.peek()))
check(C.available()and saved.pending,'通过前卡后的续玩点可用')
local allowed={version=true,state=true,pending=true,position=true,card=true,tags=true,
    life=true,bombs=true,gauge=true,misses=true,bombUses=true}
for key in pairs(saved)do check(allowed[key],'只保存白名单字段：'..key)end
check(saved.life==1 and saved.bombs==7 and saved.gauge==12345 and saved.misses==3 and saved.bombUses==2,'保存残雷与计数')
local before=writes
check(not C.interrupted()and C.available()and C.hasPending(),'有可恢复存档时不产生异常结算，待结算收益保留')
check(writes==before,'检查可恢复存档不能触发结算写盘')
lstg.var.dead=0;lstg.var.upgrades.players[1]={bombs=3,bomb_fraction=0,red=10000,blue=10000}
local resumed={mode='affixed'};C.restore(resumed,saved)
check(resumed.resume_current==5 and resumed.completed==4 and resumed.tech_baseline==4,'恢复正确卡位且旧进度不重复计科技')
check(RogueTen.missLimit(resumed)-1-lstg.var.dead==1 and resumed.affix_bombs==2,'恢复真实剩余残机与Bomb次数')
check(lstg.var.upgrades.players[1].bombs==7 and lstg.var.upgrades.players[1].bomb_fraction==12345
    and lstg.var.upgrades.players[1].red==10000 and lstg.var.upgrades.players[1].blue==10000,'只恢复雷数雷槽，不恢复强化')
resumed.current=5;C.enter(resumed,entry)
check(not C.available()and C.peek().state=='used','成功进入恢复卡后立即损毁续玩机会')
check(not pcall(C.enter,resumed,entry),'同一位置不能读取第二次')
local interrupted=C.interrupted()
check(interrupted.no_replay and interrupted.current==5 and interrupted.completed==4
    and interrupted.exit_reason=='unrecoverable','已消费且无法恢复的点才产生结算')
C.settled(interrupted)
check(not C.available()and not C.interrupted(),'无法恢复的存档只结算一次')
resumed.current,resumed.round_index,resumed.completed=6,6,5
resumed.affixes={rows={'hp_more'}};C.enter(resumed,entry)
check(C.available(),'进入下一卡自动建立新续玩点')
local before=writes;replay=true;C.enter(resumed,entry);C.discard();C.settled(resumed)
check(writes==before and C.available(),'录像播放不消耗或覆盖真实续玩点');replay=false
resumed.exit_reason='death';C.settled(resumed)
check(not C.available(),'死亡结算不能保留可读点')
for _,round in ipairs({1,2})do for _,special in ipairs({false,true})do
    if round==2 or not special then for _,infinite in ipairs({false,true})do
        local r={round=round,special_round=special,round_index=7,current=7,
            overtime=infinite and 'extend' or nil,overtime_index=4}
        local p=assert(C.decodePosition(C.position(r)))
        check(p.round==round and p.special_round==special and p.infinite==infinite,'周目和无尽标记包含在位置编号中')
        check(p.current==(infinite and round*38+4 or (round-1)*38+7),'位置转换为全局卡序')
    end end
end end
run.current,run.completed,run.round_index=1,0,1;C.enter(run,entry)
check(C.available()and C.peek().position=='1:R:1'and not C.interrupted(),'进入第一卡立即建立可读续玩点，不弹异常结算')
local first=C.copy(C.peek());local firstRun={mode='affixed'}
C.restore(firstRun,first)
check(firstRun.current==0 and firstRun.completed==0 and firstRun.resume_current==1 and firstRun.tech_baseline==0,
    '首卡恢复仍从第一卡开始，不凭空增加过卡或科技收益')
firstRun.current=1;C.enter(firstRun,entry)
check(not C.available()and C.peek().state=='used','第一卡同样只允许续玩一次')
run.current,run.completed,run.round_index=38,38,38
C.cardCleared(run,entry)
check(C.available()and C.peek().position=='1:C:38'and not C.interrupted(),'周目末卡有可恢复存档时也不提前结算')
local last=C.copy(C.peek());local r={mode='affixed'};C.restore(r,last)
check(r.resume_current==38 and r.tech_baseline==38 and r.cleared,'末卡仍重开该卡，但不重复计科技')
r.current=38;C.enter(r,entry);r.completed=38;r.affixes={rows=last.tags};C.cardCleared(r,entry)
check(not C.available()and C.interrupted().won,'重新击破同一末卡不能获得第二次读档机会')
-- 续玩期间禁止更改科技；已用的残留记录不再限制新局购买。
local T=dofile('mod/war_chronicle_tech.lua')
local d=T.data();d.clears=100
scoredata[C.KEY]=C.copy(saved)
local points,before=T.points(),writes
check(not T.editable()and T.status('n01')=='locked'and not T.purchase('n01'),'可读续玩点锁住科技状态和购买入口')
check(T.points()==points and not d.nodes.n01 and writes==before,'拒绝购买不扣点也不写盘')
local abandoned=C.abandon()
check(abandoned.no_replay and abandoned.exit_reason=='abandon'and not C.available(),'放弃存档立即损毁续玩资格并建立无录像结算')
check(T.editable()and T.purchase('n01'),'已用存档不再锁住科技')
C.settled(abandoned)
check(not C.interrupted(),'放弃结算后不再触发异常结算')
scoredata[C.KEY]=C.copy(saved);scoredata[C.KEY].pending=false
check(C.abandon().already_settled and not C.interrupted(),'已结算的存档放弃时不重发异常结算')
-- 新版保留尚未结算的整局流水；旧版逐卡已入账的进度不重复领取。
local modern={mode='affixed',round=1,round_index=7,current=7,completed=6,extra_lives=2,
    tech={id=77,effects={life=2}},tech_baseline=0,affixes={rows={'hp_more'}}}
C.enter(modern,entry)
local point=C.copy(C.peek());local continued={mode='affixed',tech={id=78,effects={life=2}}}
C.restore(continued,point)
check(point.version==2 and continued.tech.id==77 and continued.tech_baseline==0,
    '新版续玩沿用原局流水，保留所有尚未入账的过卡')
local old=C.copy(saved);old.version=1;old.tech=nil
local migrated={mode='affixed',tech={id=79,effects={}}};C.restore(migrated,old)
check(migrated.tech.id==79 and migrated.tech_baseline==4,'旧格式以此前已入账的四卡为基线')
local prior=writes;C.settled({mode='affixed',exit_reason='quit'})
check(C.available()and C.hasPending()and writes==prior,'普通返回标题不能消费待结算收益')
-- 普通二周目只有一次50%替换骰；里二周目固定3负面1灾厄，无额外骰。
for _,value in ipairs({1,2})do
    local calls=0;local gen={Int=function(_,a,b)calls=calls+1;check(a==1 and b==2,'仅一次二选一');return value end}
    local good,bad,calamity=A.counts(1,gen,{mode='affixed',round=2})
    check(calls==1 and good==0 and bad==(value==1 and 3 or 4)and calamity==(value==1 and 1 or 0),'普通二周目最多替换一个灾厄')
end
local good,bad,calamity=A.counts(7,{Int=function()error('里二周目不抽替换骰')end},{mode='affixed',round=2,special_round=true})
check(good==0 and bad==3 and calamity==1,'里二周目及其无尽固定3负面1灾厄')
print('战记最小存档、一次性读取、异常结算、位置恢复与周目概率通过：'..checks..'项')
