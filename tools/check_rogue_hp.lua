-- 真实HP入口、原作life换算、阶段累乘和动画时序；不读写玩家存档。
local count=0
local function check(v,label) assert(v,label);count=count+1 end
local function near(a,b) return math.abs(a-b)<1e-8*math.max(1,math.abs(b)) end
lstg={var={__hp_scale_version=1,rogue_run={}},tmpvar={}}
screen={width=960,height=540}
GROUP={ENEMY=2,NONTJT=6,GHOST=0};IsValid=function(o) return o and o._live~=false end
New=function(c,...) local o={_live=true,group=2};if c.init then c.init(o,...) end;return o end
local H=dofile('THlib/rogue_hp.lua');H.init(lstg.var.rogue_run)
local state=lstg.var.rogue_run.hp_growth
check(H.enabled() and H.factor()==1 and state.shown==1,'初始累计倍率1，未进入阶段不增加HP')
H.enter(1)
check(near(H.factor(),1.01) and state.shown==1 and state.animation.factor==1.01,'第一阶段实际HP先乘1.01，显示等待动画')
local drawn={};Color=function(a,r,g,b) return {a=a,r=r,g=g,b=b} end
ui={RenderText=function(_,_,text,x,y,scale,color) drawn[#drawn+1]={text=text,x=x,y=y,scale=scale,color=color} end}
SetViewMode=function(mode)lstg.viewmode=mode end;SetRenderRect=function()end
GetImageScale=function()return 1 end;SetImageScale=function()end
boss={sc_name={renderLabel=function(text,p)ui:RenderText('sc_menu',text,p.x,p.y,p.size,p.color or Color(p.alpha,255,255,255))end}}
local titles=dofile('mod/rogue_titles.lua')
local function center(p)return p.x-titles.textWidth(p.text,'sc_menu')*p.scale/2 end
local age,total=state.animation.age,state.total;H.render(144,165)
check(#drawn==2 and drawn[1].text=='×1' and drawn[2].text=='×1.01' and near(center(drawn[2]),480) and drawn[2].y==270,'第一阶段从屏幕中央显示×1.01')
check(state.animation.age==age and state.total==total,'渲染保持只读，逻辑帧决定动画')
screen.width,screen.height=540,1200;drawn={};H.render(270,100)
check(near(center(drawn[2]),270) and drawn[2].y==600,'竖屏倍率动画从实际屏幕中央出发')
screen.width,screen.height=960,540
for _=1,42 do H.frame() end
drawn={};H.render(144,165)
check(center(drawn[2])<480 and center(drawn[2])>144 and drawn[2].y<270 and drawn[2].y>165,'倍率文字按卡名时序向左下移动')
for _=43,H.DURATION-6 do H.frame() end
drawn={};H.render(144,165)
check(drawn[1].color.a==255 and state.shown==1,'落定前保留原位置累计倍率，飞行增量不提前更新累计值')
for _=H.DURATION-5,H.DURATION-1 do H.frame() end
check(state.shown==1,'消失前不提前更新左下累计倍率')
H.frame();check(near(state.shown,1.01) and not state.animation and state.shown_stage==1,'动画结束时更新显示及颜色')
H.enter(1);check(near(H.factor(),1.01),'重复进入同一阶段不重复乘血')
local c={is_combat=true,t1=60,t3=3600,hp=1000}
local boss={current_card=c,_bosssys={},_live=true};H.beginCard(boss)
local f=assert(io.open('THlib/enemy/boss_system.lua','rb'));local source=f:read('*a');f:close()
local start=assert(source:find('function system:setHP(maxhp, hp)',1,true))
local ending=assert(source:find('---设置掉落物',start,true));local system={boss=boss}
assert(loadstring('local system=...\n'..source:sub(start,ending-1)))(system)
system:setHP(1000,400)
check(near(boss.maxhp,1010) and near(boss.hp,404) and c.hp==1000,'正式Boss.setHP按倍率放大实际血量，原卡不变')
boss.hp=300;H.verify(boss);check(boss.hp==300 and near(boss.maxhp,1010),'每帧验证不会再次乘血或回血')
boss.maxhp,boss.hp=2000,500;H.verify(boss)
check(near(boss.maxhp,2020) and near(boss.hp,505),'脚本重新设置HP仍采用本阶段快照')
local actor={init=function(o,hp) o.hp,o.maxhp=hp,hp end}
local first=New(actor,100);check(near(first.hp,101),'普通敌机同样使用阶段HP倍率')
H.enter(2);check(near(H.factor(),1.0302) and near(H.factor(first),1.01),'跨阶段累计，已出生单位保留自身倍率')
local second=New(actor,100);check(near(second.hp,103.02),'新敌机使用新的累计倍率')
H.enter(3);check(near(H.factor(),1.061106) and #state.queue==1,'快速连续推进不漏动画，第三阶段累计正确')
for _=1,H.DURATION do H.frame() end
check(near(state.shown,1.0302) and state.animation.stage==3,'第二次动画落定后才切入第三次')
for _=1,H.DURATION do H.frame() end
check(near(state.shown,1.061106) and state.shown_stage==3,'左侧显示真实累计值')
local M=dofile('mod/GAME/th32_hp.lua')
local red={_live=true};M.main(red,{hp=1000,spell=true},4000)
check(near(red.hp,1061.106) and near(M.raw(red),4000),'红魔乡主机HP放大，ECL仍读取原始life')
red.hp=2000*red._th06_hp_scale
check(near(M.raw(red),2000),'原始life阈值不随额外HP漂移')
local before=red.hp;H.verify(red);check(red.hp==before,'代理血槽不重复放大')
local minion={_live=true,group=2};M.unit(minion,200,true)
local rawMax=M.raw(minion);minion.hp=minion.hp/2
M.spell({spell=true,actors={{object=minion,main=false}}},false)
check(near(M.raw(minion),rawMax/2),'切换符卡状态保留残血比例，不因阶段倍率回血')
local baseline=dofile('mod/GAME/original/low_speed_hp.lua');OriginalBalance=baseline
local calibrated=New({init=function(o) o.hp,o.maxhp=100,100;baseline.unit(o,8,false) end})
check(near(calibrated.hp,100*baseline.scale[8].normal*H.factor()),'原作自机TTK校准和阶段倍率各作用一次')
local survival={current_card={t1=100,t3=100},hp=1000};H.beginCard(survival)
local maxhp,hp=H.health(survival,1000);check(hp==1000 and maxhp==1000,'耐久阶段不改时限或占位HP')
check(New(actor,999999).hp==999999,'不可击破结构不作为真实血槽缩放')
local boundaries={{1,255,255,255},{9,255,255,255},{10,110,235,145},{19,110,235,145},
    {20,110,190,255},{29,110,190,255},{30,255,235,100},{39,255,235,100},
    {40,255,165,75},{49,255,165,75},{50,255,90,100},{90,255,90,100}}
for _,row in ipairs(boundaries) do
    local r,g,b=H.rgb(row[1]);check(r==row[2] and g==row[3] and b==row[4],'倍率配色边界：'..row[1])
end
local product=H.factor()
for index=4,100 do H.enter(index);product=product*(1+index/100);check(near(H.factor(),product),'逐阶段累乘：'..index) end
-- 已累计到很大数值时，左下颜色仍取最新乘入的倍率，而不是累计值。
state.shown=1000;state.shown_stage=9;state.animation=nil;drawn={};H.render(144,165)
check(drawn[1].color.r==255 and drawn[1].color.g==255 and drawn[1].color.b==255,'累计值1000、本次1.09时仍显示白色')
for _,value in ipairs({1.01,10000,123456789012345,1e30,1e100,1e300}) do
    local label=H.format(value)
    check(not label:find('[eE]') and label:sub(1,#'×')=='×','倍率始终使用普通十进制：'..value)
    local lines,scale,gap=H.layout(value,288,157)
    check(table.concat(lines)==label,'换行不丢失、重复或省略数字：'..value)
    check(#lines*22*scale<=157 and (#lines<=1 or gap>0),'超长倍率全部留在左侧高度内：'..value)
    if value>=1e30 then check(#lines>1,'一行放不下时增加行数：'..value) end
    state.shown=value;state.animation=nil;drawn={};H.render(144,165,288)
    check(#drawn==#lines,'所有数字行实际进入绘制：'..value)
    for i,row in ipairs(drawn) do
        check(row.text==lines[i] and row.y>=8 and row.y<=165,'各行从倍率位置向下排列：'..value)
        check(row.scale==scale and row.color.r==255 and row.color.b==255,'换行保留最新倍率颜色：'..value)
    end
end
-- 新作真实 HP 不改数值域；继承/部件转伤只折算一次，重设血槽仍沿用本阶段倍率。
local run=lstg.var.rogue_run
local oldPlatform,oldMode=AndroidPlatform,run.mode
AndroidPlatform,run.mode=true,'affixed';drawn={};H.render(144,165)
check(#drawn==0,'安卓战记模式仍提交基础倍率文字')
run.mode='staged';drawn={};H.render(144,165)
check(#drawn>0,'隐藏战记倍率影响了挑战模式')
AndroidPlatform=false;run.mode='affixed';drawn={};H.render(144,165)
check(#drawn>0,'安卓显示规则影响了Windows')
AndroidPlatform,run.mode=oldPlatform,oldMode
run.source_hp,run.source_damage=true,2
local base={take_damage=function(o,d) o.hp=o.hp-d end}
local child={base=base,init=function(o) o.hp=100;o.maxhp=100 end}
child.take_damage=function(o,d) base.take_damage(o,d*2) end
local linked={base=base,init=child.init,take_damage=function(o,d) child.take_damage(o.master,d) end}
local a=New(child);local b=New(linked);b.master=a
local factor=H.factor(a)
check(a.hp==100 and a.maxhp==100,'新作保留原作 HP 与阈值数值域')
child.take_damage(a,10);check(near(a.hp,100-40/factor),'继承调用只折算一次伤害单位和阶段倍率')
a.hp=100;linked.take_damage(b,10)
check(near(a.hp,100-40/factor) and b.hp==100,'部件转伤只对本次输入折算一次')
a.hp,a.maxhp=240,240;H.verify(a);child.take_damage(a,10)
check(near(a.hp,240-40/factor) and a.maxhp==240,'原脚本重设 HP 不丢失倍率或重复放大')
local maxhp,hp=H.health(a,1000,350)
check(maxhp==1000 and hp==350,'宿主 Boss 的新作原始血槽也保留相同数值域')
run.source_damage,run.source_boss_damage=32,22
local root=New(child);root.IsBoss=true;H.apply(root)
local part=New(linked);part.owner=root;H.apply(part)
local mob=New(child)
check(root._hp_growth_source_rate==22 and part._hp_growth_source_rate==22 and mob._hp_growth_source_rate==32,'永夜篇本体/部件使用共享上限，普通敌机使用原始主炮单位')
run.source_hp=false
local legacy=New(actor,100)
check(near(legacy.hp,100*factor),'切回旧作恢复原有实体血量缩放')
-- 七作完整输出TTK表接入真实受伤包装；Like Dreamer既有×52只参与一次。
local calibration=dofile('mod/rogue_ttk_hp.lua')
H.init(run);run.enhanced=false
for level=35,41 do
    run.source_hp=true
    run.source_damage=calibration.damageUnits[level]
    run.source_boss_damage=calibration.bossDamageUnits[level]
    local backend=level==40 and 52 or 1
    local damageBase={take_damage=function(o,d) o.hp=o.hp-d*backend end}
    local cls={base=damageBase,init=function(o) o.hp=9000;o.maxhp=9000;o.IsBoss=true end}
    local target=New(cls)
    local expected=115.5/calibration.scale[level]
    damageBase.take_damage(target,115.5)
    check(near(9000-target.hp,expected),'完整火力换算只生效一次：'..level)
    check(target.maxhp==9000,'原作血量阈值保持数值域：'..level)
end
run.enhanced=true;run.source_hp=false;H.init(run);H.enter(1)
lstg.world={scrl=288,scrr=672,scrb=18,scrt=522}
titles.announce(run,{title=string.rep('长符卡',20)})
run.stage_banner={}
for _=1,3 do titles.frame(run);H.frame()end
check(run.card_title.age==0 and run.hp_growth.animation.age==0,'阶段大字期间两条提示均等待')
run.stage_banner=nil
for i=1,H.DURATION-1 do
    titles.frame(run);H.frame()
    check(run.card_title.age==i and run.hp_growth.animation.age==i,'卡名与倍率共用时钟：'..i)
    if i==6 or i==31 or i==59 then
        local rows=titles.nameLayout(run);drawn={};H.render(144,165)
        if i==6 then
            check(near(drawn[2].scale,rows[1].size),'倍率入场与卡名共用字号')
            check(near(rows[1].y-drawn[2].y,rows[1].size*32),'倍率从中央卡名下方开始飞')
        end
    end
end
-- 落点分别对齐横屏常驻倍率的中心和竖屏常驻倍率的右端，而非卡名锚点。
run.card_title.age=H.DURATION;run.hp_growth.animation.age=H.DURATION
for _,layout in ipairs({{144,165,288,157,'centerpoint'},{481,792,165,44,'right'}})do
    drawn={};H.render(unpack(layout))
    local fly=drawn[2]
    local right=layout[5]=='right' and layout[1] or layout[1]+titles.textWidth(fly.text,'sc_menu')*fly.scale/2
    check(near(fly.x,right) and near(fly.y,layout[2]),'倍率飞行终点与实际显示锚点一致')
    check(near(fly.scale,drawn[1].scale),'落位字号与常驻组件一致')
end
run.card_title.age=H.DURATION-1;run.hp_growth.animation.age=H.DURATION-1
titles.frame(run);H.frame()
check(run.card_title.age==H.DURATION and not run.hp_growth.animation and near(run.hp_growth.shown,1.01),'两条提示在同一帧落位')
drawn={};H.render(144,165)
check(near(drawn[1].x,144) and near(drawn[1].y,165) and drawn[1].color.a==255,
    '飞行增量落位后更新原位置累计倍率，不把累计组件移到卡名下方')
lstg.var.__hp_scale_version=nil
check(not H.enabled() and H.factor()==1 and New(actor,100).hp==100,'非随机模式不启用阶段HP倍率')
drawn={};H.render(144,165);check(#drawn==0,'非随机模式不插入倍率动画')
print(('阶段血量倍率回归通过：%d 项。'):format(count))
