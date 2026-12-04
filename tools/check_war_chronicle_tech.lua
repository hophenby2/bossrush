-- 科技经济、连通解锁、存档切换、重放去重和真实伤害入口的专项检查。
local total=0
local function check(v,why)assert(v,why);total=total+1 end
local function near(a,b) return math.abs(a-b)<1e-6 end
scoredata={};local saves=0
SaveScoreData=function()saves=saves+1 end
local replay=false
ext={replay={IsReplay=function()return replay end}}
local T=dofile('mod/war_chronicle_tech.lua')
check(#T.nodes==58,'附图58个节点')
for _,n in ipairs(T.nodes)do check(n.cost==(n.big and 2 or 1),'大小节点成本')end
local d=T.data();check(T.points()==0 and d.clears==0,'新档零点')
local available=0
for _,n in ipairs(T.nodes)do if T.status(n.id)=='available'then available=available+1;check(n.id=='n01','只有顶部起点可用')end end
check(available==1,'初始仅一个高亮')
check(not T.purchase('n02')and not T.purchase('n01'),'不能绕过前置或余额')
local run={mode='affixed',tech=T.snapshot()}
for i=1,4 do check(T.cleared(run,i)==0 and T.points()==0,'每五关才得点')end
local before=saves
check(T.cleared(run,5)==0 and T.points()==0 and d.clears==0 and saves==before,'第五关只记局内进度，不提前入账或写盘')
run.finished,run.exit_reason=true,'death'
check(T.settle(run)==1 and T.points()==1,'真正结算时第五关得1点')
check(T.settle(run)==0 and d.clears==5,'同一局重复结算不重发科技')
check(T.settle({mode='affixed',tech=run.tech,completed=50,finished=true,exit_reason='quit'})==0
    and d.clears==5,'返回标题不得借用结算入口发点')
check(T.purchase('n01')and T.points()==0,'消耗1点点亮起点')
check(T.status('n02')=='available'and T.status('n03')=='locked','只激活相邻节点')
local second={mode='affixed',tech=T.snapshot()}
for i=1,33 do T.cleared(second,i)end
check(d.clears==5 and T.points()==0,'新局未结算进度不进入余额')
second.finished,second.exit_reason=true,'abandon';T.settle(second)
check(T.points()==6 and d.clears==38,'38关获得7点，扣已花的1点')
check(T.purchase('n02')and T.points()==4,'大节点消耗2点')
check(T.status('n03')=='available'and T.status('n11')=='available'and T.status('n56')=='available','分支解锁')
check(not T.purchase('n02')and T.points()==4,'已亮节点不重复扣点')
check(run.tech.effects.life==nil,'局中点亮不改变开局快照')
local nextRun={mode='affixed',tech=T.snapshot()}
check(nextRun.tech.effects.life==1 and nextRun.tech.effects.gravity_half==1,'下一局应用科技')
T.cleared(nextRun,1);check(T.points()==4,'跨局累计39关')
nextRun.filters={rules={disable_tech=true}}
check(next(T.effects(nextRun))==nil and nextRun.tech.effects.life==1,'停用科技不破坏已购节点快照')
T.cleared(nextRun,2);check(T.points()==4,'跨局第40关仍等到结算才得点')
nextRun.finished,nextRun.exit_reason=true,'clear'
check(T.settle(nextRun)==1 and T.points()==5,'跨局累计40关在结算时得到科技点')
nextRun.filters.rules.disable_tech=false
check(T.effects(nextRun).life==1 and T.effects(nextRun).gravity_half==1,'取消停用后恢复科技效果')
replay=true;T.settle({mode='affixed',tech=nextRun.tech,completed=12,finished=true,exit_reason='death'})
check(d.clears==40,'录像不增加科技进度');replay=false
T.cleared({mode='staged',tech=nextRun.tech},9);check(d.clears==40,'挑战与混沌不加科技点')
check(next(T.effects{mode='staged',tech=nextRun.tech})==nil,'其他模式无科技效果')
local copied=T.copy(nextRun.tech);copied.effects.life=100
check(nextRun.tech.effects.life==1,'录像/续玩快照独立复制')
local prior=scoredata;scoredata={};check(T.points()==0 and T.status('n01')=='available','更换存档无串档')
scoredata=prior;check(T.points()==5 and T.status('n02')=='unlocked','切回存档恢复进度')
local reached={n01=true};local queue={'n01'};local i=1
while queue[i]do for _,id in ipairs(T.neighbors[queue[i]])do if not reached[id]then reached[id]=true;queue[#queue+1]=id end end;i=i+1 end
check(#queue==58,'所有分支均连通，不存在无法解锁的节点')
-- 执行正式暂停重开入口，主动重开可重新积累关数，录像重放不新建科技流水。
local replayFile=assert(io.open('THlib/ext/ext_replay.lua','rb'));local replaySource=replayFile:read('*a');replayFile:close()
local restart=assert(replaySource:match('(function stage.Restart%(%)%s*.-)\r?\nend'))..'\nend'
lstg={var={stage_name='RogueAffixed@RogueAffixed',rogue_run=nextRun}}
stage={current_stage={group={_name='RogueAffixed'}},Set=function()end}
local rp={IsReplay=function()return replay end,IsRecording=function()return true end,GetReplayFilename=function()return 'memory'end}
assert(loadstring('return function(replay) '..restart..' end'))()(rp)
local serial=T.data().serial;stage.Restart()
check(T.data().serial==serial+1 and not lstg.var.rogue_run,'主动重开创建新流水')
serial=T.data().serial;replay=true;stage.Restart();replay=false
check(T.data().serial==serial,'录像重放不创建科技流水')
-- 复用真实HP和词条环境，检查不死减伤在移植后端嵌套伤害函数中只应用一次。
local f=assert(io.open('tools/check_rogue_affixes.lua','rb'));local setup=f:read('*a');f:close()
setup=setup:sub(1,assert(setup:find('for _,test in ipairs',1,true))-1)
local checks=[=[
run.tech={id=1,effects={life=2,power=.1,gravity_half=1,antigravity_half=1,immortal_half=1,visibility_relief=1,slide_brake=1}}
run.extra_lives=run.tech.effects.life
A.begin(run,6);run.affixes.rows={'gravity','immortal','poor_visibility_3','slippery'};A.activate(run)
check(A.gravityRate==-.5 and A.poor_visibility==2 and A.slideFriction==.1,'大节点减弱对应词条')
check(near(A.powerRate,1.1)and stage.current_stage.AllowMissCount==4,'小节点火力与初始残机生效')
run.source_hp,run.source_damage=true,1
local base={take_damage=function(o,dmg)o.hp=o.hp-dmg*(RogueAffixes and RogueAffixes.damageRate(o)or 1)end}
local child=setmetatable({init=function(o)o.hp,o.maxhp=100,100;o.IsBoss=true end,
    take_damage=function(o,dmg)base.take_damage(o,dmg)end},{__index=base})
local b=New(child);child.take_damage(b,20);check(near(b.hp,90),'不死Boss半伤且源类与宿主类不会重复减半')
local minion=New(child);minion.IsBoss=false;child.take_damage(minion,20);check(near(minion.hp,80),'使魔仍全伤')
run.tech.effects.immortal_half=nil;A.activate(run);child.take_damage(b,20);check(near(b.hp,90),'未点科技仍然不死')
-- 原作使魔可在自己的伤害回调中递归调用主人的原始受伤函数。
-- 嵌套期间只跳过伤害单位换算，不能跳过新目标的不死倍率。
local rawBoss={init=function(o)o.IsBoss=true;o.hp,o.maxhp=100,100 end,
    take_damage=function(o,dmg)o.hp=o.hp-dmg end}
local target=New(rawBoss)
local familiar={init=function(o)o.hp,o.maxhp=100,100 end,
    take_damage=function(o,dmg)o.hp=o.hp-dmg;rawBoss.take_damage(target,dmg*.5)end}
local f=New(familiar);familiar.take_damage(f,20)
check(near(target.hp,100)and near(f.hp,80),'不死本体不能被无原生减伤入口的使魔转伤绕过')
run.tech.effects.immortal_half=1;A.activate(run);familiar.take_damage(f,20)
check(near(target.hp,95)and near(f.hp,60),'减弱不死后使魔半伤再乘50%，使魔自身仍全伤')
run.tech.effects.immortal_half=nil;A.activate(run)
check(WarChronicleTech.byId.n45.effect=='bomb_unseal' and WarChronicleTech.byId.n45.icon=='bulb','残机节点替换为破封灯泡')
run.tech.effects.bomb_unseal=1;run.affixes.rows={'bomb_seal'};A.activate(run)
check(A.bomb_seal and A.bomb_unseal and A.inputKey('spell',true),'破封科技允许封印期间输入手动雷')
run.filters={rules={disable_tech=true}};A.activate(run)
check(not A.bomb_unseal and not A.inputKey('spell',true),'关闭科技后恢复封印')
run.filters=nil
local prior=run.tech
for _,nodeId in ipairs({'n17','n33','n49'})do
    local node=assert(WarChronicleTech.byId[nodeId])
    check(node.icon=='bulb' and not node.big and node.cost==1,'反转免疫替换普通节点，保留原消耗')
    run.tech={id=1,effects={[node.effect]=node.value}}
    for _,axis in ipairs({'x','y','xy'})do
        run.affixes.rows={'reverse_'..axis};A.activate(run)
        local blocked=node.effect=='reverse_'..axis..'_null'
        check(A.reverse==(not blocked and axis or nil),'每个科技只使对应的反转无效')
        local p={x=0,y=0,death=0}
        local dx=(not blocked and (axis=='x' or axis=='xy')) and -4 or 4
        local dy=(not blocked and (axis=='y' or axis=='xy')) and -3 or 3
        local x,y=A.playerMotion(p,4,3)
        check(near(x,dx) and near(y,dy),'键盘移动应用对应反转免疫')
        x,y=A.touchDelta(4,3,p)
        check(near(x,dx) and near(y,dy),'触控移动应用对应反转免疫')
    end
    run.filters={rules={disable_tech=true}}
    local axis=assert(node.effect:match('^reverse_(.-)_null$'))
    run.affixes.rows={'reverse_'..axis};A.activate(run)
    check(A.reverse==axis,'关闭科技后恢复对应反转')
    run.filters=nil
end
run.tech={id=1,effects={barrier_relief=1}}
run.affixes.rows={'delay_barrier','bullet_fast'};run.affixes.barrier={l=-50,r=50,b=-50,t=50};A.activate(run)
local p={x=0,y=0,death=0}
local x,y=A.playerMotion(p,10,10)
check(near(x,8) and near(y,8) and A.barrierRate(p)==.8,'结界科技使自机减速为0.8倍')
x,y=A.touchDelta(10,10,p)
check(near(x,8) and near(y,8),'触控灵敏度同步应用0.8倍')
local bullet={x=0,y=0,group=GROUP.ENEMY_BULLET}
check(near(A.motionRate(bullet),.8*1.2),'敌弹结界0.8倍与弹速词条相乘')
check(near(A.motionRate({x=0,y=0,group=GROUP.PLAYER_BULLET}),.8),'自机弹结界内0.8倍')
check(near(A.motionRate(bullet,70,0),1.2),'离开结界恢复原速')
check(near(A.motionRate({x=0,y=0,IsLaser=true,group=GROUP.ENEMY_BULLET}),1.2),'激光不受结界减速')
run.filters={rules={disable_tech=true}};A.activate(run)
x,y=A.playerMotion(p,10,10)
check(near(x,5) and near(y,5) and near(A.motionRate(bullet),.5*1.2),'关闭科技后自机与子弹结界恢复0.5倍')
run.filters=nil;run.tech=prior
run.affixes.rows={'antigravity','poor_visibility'};A.activate(run)
check(A.gravityRate==.15 and A.poor_visibility==0,'反重力单独减半且lv1视野解除')
run.filters={rules={disable_tech=true}}
run.affixes.rows={'gravity','immortal','poor_visibility_3','slippery'};A.activate(run)
check(A.powerRate==1 and A.gravityRate==-1 and A.poor_visibility==3,'停用后不应用火力、重力与视野科技')
child.take_damage(b,20);check(near(b.hp,90),'停用后不死Boss恢复无伤')
run.mode='staged';A.activate(run);check(A.powerRate==1 and A.gravityRate==0,'不影响挑战模式')
print('科技真实伤害与词条检查通过：'..n..'项')
]=]
assert(loadstring(setup..checks))()
print('科技进度与图结构检查通过：'..total..'项')
