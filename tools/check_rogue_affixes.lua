-- 词条抽取、演出边界和真实HP/伤害入口；不访问玩家数据。
local n=0
local function check(v,label) assert(v,label);n=n+1 end
local function near(a,b) return math.abs(a-b)<1e-6 end
local function roll(...)
    local values={...};local index=0
    return {Int=function(_,a,b)
        index=index+1;local value=values[index]
        assert(value and value>=a and value<=b,'随机分支取值越界');return value
    end}
end
Rand=function()
    local g={x=1}
    function g:Seed(x) self.x=x%2147483646+1 end
    function g:Int(a,b) self.x=self.x*48271%2147483647;return a+math.floor(self.x/2147483647*(b-a+1)) end
    return g
end
lstg={world={l=-192,r=192,b=-224,t=224},var={__hp_scale_version=1,__drops_version=9},tmpvar={}}
stage={current_stage={stage_name='RogueAffixed@RogueAffixed',group={_name='RogueAffixed'},AllowMissCount=2}}
screen={width=960,height=540}
GROUP={ENEMY=2,NONTJT=6,ENEMY_BULLET=5,ENEMY_BULLET2=12,INDES=7,LASER=10}
IsValid=function(o) return o and not o.deleted end
Class=function(base,methods,sort)
    local c=setmetatable(methods or {},{__index=base})
    if sort then for i,key in ipairs({'init','del','frame','render','colli','kill'})do c[i]=c[key] end end
    return c
end
local objects={}
New=function(class,...)
    local o=setmetatable({group=2,class=class},{__index=class});if class.init then class.init(o,...) end
    objects[#objects+1]=o;return o
end
ObjList=function(group)
    local i=0
    return function() repeat i=i+1 until not objects[i] or objects[i].group==group
        if objects[i] then return i,objects[i] end end
end
item={init=function(o,x,y,style) o.x,o.y,o.style,o.group=x,y,style,4 end}
PlaySound=function() end
GetResourceStatus=function()return 'global'end
SetResourceStatus=function()end
CheckRes=function()return false end
LoadSound=function()end
GameQuiz={clearSelection=function() end}
local H=dofile('THlib/rogue_hp.lua')
local A=dofile('mod/rogue_affixes.lua')
local D=dofile('THlib/drops.lua')
local run={mode='affixed',seed=513,current=1,enhanced=false,extra_lives=0}
lstg.var.rogue_run=run;D.reset();H.init(run)
for _,test in ipairs({{1,{1,100},1,1,0},{1,{2,100},1,0,0},{1,{2,1},0,0,1},
    {1,{2,2},0,1,0},{1,{2,26},0,1,0},{1,{2,27},1,0,0},
    {2,{100},1,1,0},{2,{1},0,1,1},{2,{26},0,2,0},
    {3,{1,100},1,2,0},{3,{2,100},1,1,0},
    {4,{100},1,2,0},{4,{26},0,3,0},
    {5,{1,100},1,3,0},{5,{2,100},1,2,0},{5,{1,26},0,4,0},{5,{1,1},0,3,1},
    {6,{1,100},1,2,1},{6,{10,100},1,3,0},{6,{1,1},0,2,2},
    {6,{10,26},0,4,0},{6,{10,1},0,3,1},{6,{1,26},0,3,1},
    {7,{1},0,3,1},{7,{4},0,4,0},{8,{1},0,3,1},{8,{4},0,4,0}}) do
    local p,m,c=A.counts(test[1],roll(unpack(test[2])))
    check(p==test[3] and m==test[4] and c==test[5],'各Stage数量及概率分支')
end
-- 穷举概率骰子的所有等概率结果，核对50%额外负面及25%/1%互斥替换。
for _,test in ipairs({{1,2,148,150,2},{2,1,74,125,1},{3,2,148,350,2},{4,1,74,225,1},
    {5,2,148,550,2},{6,10,740,3150,110},{7,4,0,15,1},{8,4,0,15,1}})do
    local number,outcomes=test[1],test[2];local totals={0,0,0}
    for base=1,outcomes do for conversion=1,number<=6 and 100 or 1 do
        local gen
        if number==2 or number==4 then gen=roll(conversion)
        elseif number<=6 then gen=roll(base,conversion)else gen=roll(base)end
        local good,bad,calamity=A.counts(number,gen)
        totals[1]=totals[1]+good;totals[2]=totals[2]+bad;totals[3]=totals[3]+calamity
        check(good+bad+calamity<=4,'替换不增加总数且最多四条')
    end end
    check(totals[1]==test[3] and totals[2]==test[4] and totals[3]==test[5],'完整概率空间的正面/负面/灾厄数量精确匹配')
end
local originalRand=Rand
Rand=function()
    local rolls=roll(1,1);local calls=0
    return {Seed=function()end,Int=function(_,a,b)
        calls=calls+1;if calls<=2 then return rolls:Int(a,b)end;return a
    end}
end
local twoDisasters=A.draw(1,1,6);Rand=originalRand
local bad,calamity=0,0
for _,id in ipairs(twoDisasters)do
    if A.terms[id].kind=='negative'then bad=bad+1 elseif A.terms[id].kind=='calamity'then calamity=calamity+1 end
end
check(#twoDisasters==4 and bad==2 and calamity==2,'两个独立替换来源实际抽出两灾厄且不增行')
for seed=1,100 do for number=1,8 do
    local a=A.draw(seed,19,number);local b=A.draw(seed,19,number)
    check(table.concat(a,',')==table.concat(b,','),'词条同种子可重建')
    check(#a>=1 and #a<=4,'每阶段最多四个词条')
    local seen={}
    for _,id in ipairs(a) do
        local key=A.terms[id].axis or id
        check(not seen[key],'没有重复或相反词条');seen[key]=true
    end
end end
local draw=A.draw
for count=1,4 do
    local selected={'bullet_slow','player_fast','hp_less','immortal'}
    for i=4,count+1,-1 do selected[i]=nil end
    A.draw=function()return selected end
    local duration=A.begin(run,1)
    local s=run.affixes
    check(duration==({187,227,267,307})[count] and s.duration==duration,'实际战斗等待随词条数量缩短')
    local rows=A.layout(s);check(rows[1].alpha==0,'原作裁切入场时完全隐藏')
    for i=1,count do
        s.age=(i-1)*30+36;rows=A.layout(s);check(rows[i].alpha==0,'逐行延迟30帧后开始擦入')
        s.age=s.age+1;rows=A.layout(s);check(rows[i].alpha==255 and rows[i].clip<25,'先局部擦入')
        s.age=(i-1)*30+50;rows=A.layout(s);check(rows[i].clip==25,'50帧完整入场')
        s.age=duration-1-(i-1)*10;check(A.layout(s)[i].alpha==0,'裁切仍从末行向首行擦除')
    end
    local lastEntry=(count-1)*30+49
    s.age=lastEntry+127;check(A.layout(s)[count].clip==25,'末行入场后的停留间隔相同')
    s.age=s.age+1;rows=A.layout(s)
    check(rows[count].clip<25 and rows[count].clip>-25,'停留结束后从末行开始退场')
    s.age=duration-2;check(A.layout(s)[1].alpha==255,'演出结束前首行仍在擦除')
    s.age=162;rows=A.layout(s)
    for _,r in ipairs(rows)do check(near(r.x,480),'逐行错位后收敛到同一横坐标')end
    s.age=s.duration;check(A.layout(s)[1].alpha==0,'擦除完成才开始战斗')
    screen.width,screen.height=540,1200;s.age=162
    rows=A.layout(s);check(near(rows[1].x,270) and rows[1].y>0 and rows[#rows].y<1200,'竖屏仍在屏幕中部')
    screen.width,screen.height=960,540
end
A.draw=draw
run.filters={rules={disable_tags=true}}
A.draw=function()error('禁用tag后仍抽取词条')end
A.begin(run,1,{'slippery','bomb_seal'})
check(#run.affixes.rows==0 and not run.affixes.calamity,'禁用tag仍恢复了旧词条')
A.activate(run);A.frame(run)
check(not A.slippery and not A.bomb_seal and A.bulletRate==1 and A.hpRate==1,'禁用tag后仍有词条效果')
run.filters=nil;A.draw=draw
local selected={'bullet_fast','player_slow','hp_more','power_less'}
A.draw=function()return selected end
A.begin(run,1)
check(not run.affixes.active and run.affixes.effects_active,'报幕期间仍保留演出状态，但立即启用词条')
check(A.bulletRate==1.2 and A.playerRate==.8 and A.hpRate==1.2 and A.powerRate==.8,'报幕当帧就应用最终倍率')
A.frame(run)
check(not run.affixes.active and run.affixes.age==1 and run.affixes.combatAge==1,'报幕与词条效果时钟同时推进')
A.begin(run,1,{'slow_only','bomb_seal','delay_barrier'})
check(A.inputKey('slow',false) and not A.inputKey('spell',true),'报幕当帧生效低速限制与禁雷')
A.frame(run)
check(A.barrier==run.affixes.barrier and A.barrier~=nil and not run.affixes.active,'报幕期间已建立结界效果')
A.draw=draw
run.affixes.rows={'bullet_fast','player_slow','hp_more','power_less'};A.activate(run)
check(A.bulletRate==1.2 and A.playerRate==.8 and A.hpRate==1.2 and A.powerRate==.8,'倍率均为阶段最终值')
H.enter(1);H.enter(38);check(H.factor()==1,'本模式不累计敌方强化')
check(near(H.targetFactor(),1.2) and D.bombPower()==1,'血量词条独立于Bomb伤害倍率')
check(near(D.power(player),.8) and near(D.damage(10),8),'普通火力词条应用一次')
check(not D.award({is_combat=true,current_card={}}),'不掉落常规强化')
local target=New({init=function(o) o.hp,o.maxhp=100,100 end})
check(near(target.hp,120),'宿主敌机HP倍率应用一次')
H.verify(target);check(near(target.hp,120),'每帧验证不再次乘血')
run.source_hp,run.source_damage=true,1
local sourceClass={take_damage=function(o,dmg) o.hp=o.hp-dmg end,init=function(o) o.hp,o.maxhp=100,100 end}
local b=New(sourceClass);b.IsBoss=true
sourceClass.take_damage(b,12);check(near(b.hp,90),'原作单位HP以逆伤害等效缩放')
run.affixes.rows={'immortal'};A.activate(run)
sourceClass.take_damage(b,20);check(near(b.hp,90),'不死Boss不受伤')
local minion=New(sourceClass);sourceClass.take_damage(minion,20)
check(near(minion.hp,80),'不死阶段使魔仍受伤')
run.source_hp=false
local p={death=0};run.affixes.rows={'player_fast'};A.activate(run)
local dx,dy=A.playerMotion(p,4,0);check(near(dx,4.8) and dy==0,'键盘移动最终乘一次')
p._touch_movement_used=true;dx=A.playerMotion(p,4.8,0);check(near(dx,4.8),'触控目标不重复缩放')
p._touch_movement_used=nil;run.affixes.rows={'slippery'};A.activate(run)
for _=1,10 do dx=A.playerMotion(p,4,0) end
local before=dx;dx=A.playerMotion(p,0,0);check(dx>0 and dx<before,'松开方向仍保留衰减惯性')
local fresh={death=0,hspeed=4,lspeed=2}
check(near(A.playerMotion(fresh,4,0),2.2),'起步取正常输入与原惯性各一半')
for _=1,200 do dx=A.playerMotion(fresh,4,0)end
check(near(dx,4),'减半打滑不把高速稳态移速减半')
local sx=(lstg.world.r-lstg.world.l)/A.le04.FIELD_WIDTH
local original={x=fresh._affix_slide.x,y=fresh._affix_slide.y}
local coast=A.le04.slideStep(original,0,0,4/sx,4/((lstg.world.t-lstg.world.b)/A.le04.FIELD_HEIGHT),A.slideFriction)
check(near(A.playerMotion(fresh,0,0),coast*sx*.5),'松手滑行位移精确减半')
local previousExt=ext;ext={replay={IsReplay=function()return true end}}
local old={death=0,hspeed=4};lstg.var.__rogue_motion_version=nil
check(near(A.playerMotion(old,4,0),.4),'旧录像保留全强度惯性')
old._affix_slide=nil;lstg.var.__rogue_motion_version=1
check(near(A.playerMotion(old,4,0),2.2),'新版录像使用半强度打滑')
ext=previousExt;lstg.var.__rogue_motion_version=nil
p.lock=true;A.playerMotion(p,0,0);check(not p._affix_slide,'锁定清除惯性')
objects={};run.affixes.rows={'bullet_fast'};A.activate(run)
local o={group=5,x=0,y=0,vx=2,vy=-3,ax=0,ay=0};objects[1]=o
A.beforeObjects();o.x,o.y=2,-3
local newborn={group=5,x=12,y=0,vx=2,vy=0,ax=0,ay=0};objects[2]=newborn
A.afterObjects()
check(near(o.x,2.4) and near(o.y,-3.6) and o.vx==2,'引擎最终位移乘1.2，不累计速度字段')
check(near(newborn.x,12.4),'同帧出生弹也应用倍率')
A.beforeObjects();local x,y=o.x,o.y;A.afterObjects();check(o.x==x and o.y==y,'冻结且未积分的旧弹保持原地')
A.addLife(run);check(run.extra_lives==1 and stage.current_stage.AllowMissCount==3,'多一残机而不篡改死亡次数')
A.awardLife(run);local drop=objects[#objects]
check(drop.class[1]==drop.class.init,'运行中创建的奖励类立即登记引擎初始化回调')
check(drop.style==7,'使用残机道具贴图');drop:collect();drop:collect()
check(run.extra_lives==2,'实际拾取只增加一次残机')
A.clear(run);check(not run.affixes and A.bulletRate==1 and A.hpRate==1 and A.powerRate==1 and not A.immortal,'清卡恢复全部效果')
GROUP.GHOST=0;hinter={};kill_timer={};hinter_bonus={};kill_timer2={};card_percent={}
object={RawDel=function(o)o.deleted=true end}
local bonus={class=hinter,group=0,img='hint.bonusfail'}
local clock={class=kill_timer,group=0};local background={class={},group=0}
local lifeHint={class=hinter,group=0,img='hint.extend'}
objects={bonus,clock,background,lifeHint};A.begin(run,2)
check(bonus.deleted and clock.deleted and bonus.hide,'词条演出清除重叠的上卡结算提示')
check(not background.deleted and not lifeHint.deleted,'不清除背景或其他提示')
-- 实际词条时钟：预告期间累计combatAge，不能跳过开战后的笼子横向入场。
A.begin(run,2,{'bomb_seal'})
local duration=run.affixes.duration
for _=1,duration do A.frame(run)end
check(run.affixes.combatAge==duration and run.affixes.activeAge==0,'预告不推进正式开战计时')
A.activate(run)
local status=dofile('THlib/UI/affix_status.lua')
check(status.progress()==0,'正式开战第一帧从未盖合开始')
for _=1,15 do A.frame(run)end
check(status.progress()>0 and status.progress()<1 and run.affixes.activeAge==15,'笼子横向入场保留中间帧')
for _=1,15 do A.frame(run)end
check(status.progress()==1 and run.affixes.activeAge==30,'30个正式战斗帧后完成盖合')
print('词条模式检查通过：'..n..'项')
