-- 正式关卡协程跑完一、二周目，并覆盖读档、异常结算与录像确认；不访问玩家数据。
local f=assert(io.open('tools/check_roguelike.lua','rb'));local setup=f:read('*a');f:close()
setup=setup:sub(1,assert(setup:find('local bossFilters=R.defaultFilters',1,true))-1)
setup=setup:gsub('New=function%(class,cards%)','New=function(class,cards,...)')
setup=setup:gsub('if cards then','if type(cards)=="table" and cards[1] then')
setup=setup:gsub('elseif class.init then class.init%(obj%);','elseif class.init then class.init(obj,cards,...);')
local checks=[=[
local A,C=RogueAffixes,WarChronicleSave
ui={}
local M=assert(loadfile('mod/rogue_staged.lua'))({STAGE_COUNTS=R.STAGE_COUNTS})
local option=stage.Option
function stage:Option()
    option(self)
    lstg.var.upgrades={players={{bombs=3,bomb_fraction=0,blue=10000},{bombs=3,bomb_fraction=0,blue=10000}}}
end
A.prepare=function()end;A.effects.frame=function()end;A.awardLife=function()end
RogueBossHUD.updateHeaders=function()end
GameDrops.clearPending=function()end
GameQuiz={TIME=120,clearSelection=function()end}
ObjList=function()return function()end end
EnumRes2=function()return {}end
local recording=true
stage.stages.menu.init=function()R.interruptedResult()end
ext.replay.IsRecording=function()return recording end
local filters=R.defaultFilters('affixed');filters.stages={TH31=true}
local create=New
local phases={}
New=function(class,...)
    local cards=...
    if class==replay_saver then local o={};class.init(o,...);return o end
    if type(cards)=='table'and cards[1] then
        local run=lstg.var.rogue_run
        phases[run.current]={round=run.round,rows=run.affixes.rows,key=run.encounter.key}
    end
    return create(class,...)
end
local function enterScene()
    local scene=assert(stage.next_stage);stage.next_stage=nil;stage.current_stage=scene
    scene.timer=0;task.Clear(scene);scene:init();return scene
end
local function start()
    stage.current_stage=stage.stages.menu;lstg.var={ran_seed=1234,player_name='reimu_player'};lstg.tmpvar={}
    recording=true;phases={}
    check(R.start('affixed',filters),'战记可开始');return enterScene()
end
local function tick(scene)
    if not RogueEncounter.preloadFrame() then task.Do(scene);scene:frame();scene.timer=scene.timer+1 end
    for _,row in ipairs(spawned)do if row.obj._live then row.obj.life=row.obj.life-1;if row.obj.life<=0 then row.obj._live=false end end end
end
local function untilCard(scene,index)
    for _=1,40000 do
        tick(scene);local run=lstg.var.rogue_run
        if run.current==index and run.affixes and run.affixes.active then return run end
    end
    error('未到达指定卡位：'..index)
end
for _,case in ipairs({{special=true},{miss=true},{bomb=true,special=true,infinite=true},{miss=true,bomb=true,infinite=true}})do
    local scene=start();local run=lstg.var.rogue_run
    local intros,secondChoice,changed=0,false,false
    for _=1,40000 do
        tick(scene)
        if run.current==5 and not changed then
            if case.miss then lstg.var.dead=1 end
            if case.bomb then A.bombUsed()end
            changed=true
        end
        if run.special_intro then
            intros=intros+1
            check(case.special and run.round==2 and not run.affixes,'里二周目黑屏期间不启动卡片或词条')
        end
        if run.endless_choice then
            local q=run.endless_choice
            check(C.peek().position:match(':C:38$'),'末卡通过后未自动保存通关位置')
            if run.round==1 then
                check(#q.choices==3 and q.choices[1][1].text=='fin'and q.choices[2][1].text=='infinite'
                    and q.choices[3][1].text=='round2','首周目三个选择肢')
                q.answer=3
            else
                secondChoice=true
                check(#q.choices==2 and q.choices[1][1].text=='fin'and q.choices[2][1].text=='infinite','二周目不能再进三周目')
                q.answer=case.infinite and 2 or 1
            end
        end
        if case.infinite and run.current>=80 and run.affixes and run.affixes.active then R.finish(scene,false);break end
        if stage.next_stage then break end
    end
    check(run.finished and run.won and secondChoice,'实际协程完成两个38战周目')
    check(run.special_round==case.special or not run.special_round and not case.special,'一周目无Miss即进入里二周目，使用Bomb不影响资格')
    check((intros>0)==not not case.special,'黑屏逐字报幕仅里二周目出现')
    if case.special then check(intros>=M.SPECIAL_DURATION-1,'逐字显示和统一闪烁完整播放')end
    for index=39,case.infinite and 80 or 76 do
        local row=assert(phases[index]);local good,bad,calamity=0,0,0
        for _,id in ipairs(row.rows)do local kind=A.terms[id].kind
            if kind=='positive'then good=good+1 elseif kind=='negative'then bad=bad+1 else calamity=calamity+1 end
        end
        check(row.round==2 and good==0 and bad+calamity==4,'二周目和随后无尽固定四词条且没有正面')
        if case.special then check(bad==3 and calamity==1,'里二周目固定3负面1灾厄')
        else check(calamity<=1,'普通二周目最多一个灾厄')end
    end
    local result=enterScene();check(not C.available(),'正常结束后续玩点不可再读')
end
-- 主动退出保留未读取的点；读档的这一张未过关时不能再次读。
local scene=start();local run=untilCard(scene,7)
lstg.var.upgrades.players[1].bombs=8;lstg.var.upgrades.players[1].bomb_fraction=12345
-- 下一张建立的点记录当时的状态。
run=untilCard(scene,8);local savedPoint=C.copy(assert(C.peek()))
local clears=scoredata.war_chronicle_tech.clears
local played=scoredata.rogue_affixed.played
local getOrder=ext.GetPauseMenuOrder
ext.GetPauseMenuOrder=function()return '返回标题菜单'end
scene:frame();ext.GetPauseMenuOrder=getOrder
check(run.suspended and run.card_title==nil and run.stage_banner==nil and #run.banner_queue==0
    and run.special_intro==nil and #RogueBossHUD.current==0 and #RogueBossHUD.headers==0,
    '主动返回标题必须在释放Boss前清除报幕和HUD')
local result=enterScene()
check(result==stage.stages.menu and not stage.next_stage and C.available()and C.hasPending(),
    '主动返回标题保留未读存档，不弹结算')
check(scoredata.war_chronicle_tech.clears==clears and scoredata.rogue_affixed.played==played,
    '返回标题不结算科技点或局数')
recording=false
check(R.continueGame(),'继续游戏可进入');scene=enterScene();run=lstg.var.rogue_run
check(C.available(),'资源尚未准备成功前不提前消耗续玩点')
run=untilCard(scene,8)
check(not C.available()and run.encounter.key==savedPoint.card.key
    and table.concat(run.affixes.rows,',')==table.concat(savedPoint.tags,','),'读档重开准确卡片与原词条并消耗点')
check(lstg.var.upgrades.players[1].bombs==8 and lstg.var.upgrades.players[1].bomb_fraction==12345,'实际关卡恢复雷数与雷槽')
R.finish(scene,false,'quit');enterScene();result=enterScene()
check(not C.available()and result.run.exit_reason=='unrecoverable','已消费且不能恢复的存档按无法恢复结算')
-- 有存档的异常退出不结算；沿同一科技流水继续，到无法恢复时才统一发放。
scene=start();run=untilCard(scene,6)
local before=scoredata.war_chronicle_tech.clears
check(not R.interruptedResult()and C.available()and C.hasPending(),'有可读存档的重启不弹结算')
check(scoredata.war_chronicle_tech.clears==before,'闪退恢复前不得提前发科技点')
local techId=run.tech.id
check(R.continueGame(),'异常退出后可直接读取原点');scene=enterScene();run=untilCard(scene,6)
check(not C.available(),'读取后点失效')
check(run.tech.id==techId,'续玩必须沿用原局科技流水')
run=untilCard(scene,7)
check(C.available()and C.peek().position=='1:R:7','读档后通过下一张重新建立点')
check(scoredata.war_chronicle_tech.clears==before,'续玩过卡仍不提前发科技点')
check(R.continueGame(),'新点可读');scene=enterScene();run=untilCard(scene,7)
check(R.interruptedResult(),'已消费点异常退出仍应结算');result=enterScene()
check(not C.available()and result.run.no_replay,'已消费点异常退出没有第二次恢复机会')
check(scoredata.war_chronicle_tech.clears==before+6,'无法恢复时一次性结算原局全部六张过卡进度')
check(not R.interruptedResult(),'已经结算的异常退出不得重复弹出')
-- 真正结束到界面初始化之间闪退：保留结束原因和最新完成数，结算一次后不再弹。
scene=start();run=untilCard(scene,7)
before=scoredata.war_chronicle_tech.clears
run.completed=7 -- 覆盖已通过本卡、下一张续玩点尚未落盘的窗口。
R.finish(scene,false,'death')
check(not C.available()and C.hasPending()and C.peek().ending.completed==7,'结束意图或最新进度未落盘')
check(scoredata.war_chronicle_tech.clears==before,'界面打开前不提前发点')
stage.next_stage=nil;stage.current_stage=stage.stages.menu
check(R.interruptedResult(),'结算界面前闪退不能恢复原局，应继续真正结束的结算')
result=enterScene()
check(result.run.exit_reason=='death'and scoredata.war_chronicle_tech.clears==before+7,'结束进度丢失或没有一次性结算')
local playedAfter=scoredata.rogue_affixed.played
result:init()
check(scoredata.rogue_affixed.played==playedAfter and scoredata.war_chronicle_tech.clears==before+7,
    '重复初始化结算界面重复计局或发点')
-- 主动重开视为放弃；死亡发生后同帧返回标题仍必须按死亡结算。
for _,order in ipairs({'重新开始','推把','返回标题菜单'})do
    scene=start();run=untilCard(scene,6);before=scoredata.war_chronicle_tech.clears
    if order=='返回标题菜单'then lstg.var.dead=R.missLimit(run)end
    ext.GetPauseMenuOrder=function()return order end
    scene:frame();ext.GetPauseMenuOrder=getOrder
    check(stage.next_stage==stage.stages[R.modes.affixed.result],'主动放弃或死亡必须进入结算')
    result=enterScene()
    check(result.run.exit_reason==(order=='返回标题菜单'and 'death'or 'abandon')
        and scoredata.war_chronicle_tech.clears==before+5,'暂停操作的结算原因或科技进度不正确')
    check(not C.hasPending()and not R.interruptedResult(),'暂停操作结束后不能再次弹同局结算')
end
for _,bad in ipairs({'card','tags'})do
    scene=start();run=untilCard(scene,6);before=scoredata.war_chronicle_tech.clears
    if bad=='card'then C.peek().card.key='已经移除的卡片' else C.peek().tags={'已经移除的词条'} end
    check(R.interruptedResult(),'资源更新后无法恢复的存档应进入结算：'..bad)
    result=enterScene()
    check(result.run.exit_reason=='unrecoverable'and scoredata.war_chronicle_tech.clears==before+5,
        '无法恢复时应结算尚未入账的完整进度')
    check(not C.hasPending()and not R.interruptedResult(),'无法恢复的记录重复结算')
end
-- 录像保存是先弹界面，再无条件回主菜单；中断结算直接回主菜单。
local returned,savers=0,0
stage.group.ReturnToTitle=function(save)check(not save,'返回标题不能再次弹录像界面');returned=returned+1 end
menu={FadeIn=function(o)o.opened=true end}
replay_saver={init=function(o,names,finish,callback)o.callback=callback;savers=savers+1 end}
stage.stages.menu.save_replay={R.modes.affixed.battle}
R.confirmResult(result)
check(returned==1 and savers==0,'异常结算确定后无录像直接回标题')
result={run={mode='affixed',won=true,replay_available=true},group={title='menu'}}
R.confirmResult(result)
check(returned==1 and savers==1 and result.replay_saver.opened,'录像写入器关闭后仍能打开保存界面')
result.replay_saver.callback()
check(returned==2,'录像保存或取消后必回主菜单')
R.confirmResult(result);check(savers==1,'确定按钮不能重复触发')
-- 菜单复用SimpleChoose；取消保留存档，确认先结算，不能绕过为新局。
SimpleChoose={init=function(o,parent,yes,no,title,text)
    o.yes_func,o.no_func,o.title,o.text=yes,no,title,text
end}
local opened=0
local function open()opened=opened+1 end
for _,pending in ipairs({true,false})do
    stage.next_stage=nil;scoredata[C.KEY]=C.copy(savedPoint);C.peek().pending=pending
    local played=scoredata.rogue_affixed.played
    local dialog=assert(R.requestNewGame({},open))
    check(dialog.pos==2 and dialog.yes_text=='是'and dialog.no_text=='否'
        and dialog.text=='是否放弃当前存档并开启新游戏？','复用双按钮确认框并默认否')
    dialog.no_func()
    check(C.available()and opened==0 and not stage.next_stage,'取消不得损毁存档或打开新游戏')
    dialog.yes_func();result=enterScene()
    check(not C.available()and result.run.exit_reason=='abandon'and result.run.no_replay,'确认放弃先进入无录像结算')
    check(scoredata.rogue_affixed.played==played+(pending and 1 or 0),'已结算的存档不重复增加局数')
    R.confirmResult(result);check(savers==1,'放弃旧点不能保存无效录像')
end
R.requestNewGame({},open)
check(opened==1,'无存档时直接开启新游戏选择')
print('战记两周目、无Miss里周目、无尽延续、实际续玩与结算录像通过：'..total..'项')
]=]
assert(loadstring(setup..'\n'..checks))()
