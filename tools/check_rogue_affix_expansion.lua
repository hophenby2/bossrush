-- 扩展词条：移动/输入、NMNB奖励、局部减速及效果对象的真实接口。
local f=assert(io.open('tools/check_rogue_affixes.lua','rb'));local setup=f:read('*a');f:close()
setup=setup:sub(1,assert(setup:find('for _,test in ipairs',1,true))-1)
local checks=[=[
PlayerRespawn=dofile('THlib/player/respawn.lua')
GROUP.GHOST,GROUP.PLAYER_BULLET=0,3
object={RawDel=function(o)o.deleted=true end}
local seen={}
for seed=1,1500 do
    local lasers=0
    for _,id in ipairs(A.draw(seed*104729,19,7))do
        seen[id]=true
        if A.terms[id].axis=='laser'then lasers=lasers+1 end
    end
    check(lasers<=1,'同卡只抽取一个激光阵等级')
    for _,id in ipairs(A.draw(seed*104729,1,1))do seen[id]=true end
    for _,id in ipairs(A.draw(seed,6,3,{level=29,cardId=468}))do check(A.terms[id].axis~='visibility','原生夜盲卡不抽视野不良')end
end
for _,id in ipairs({'laser_array','laser_array_2','laser_array_3','laser_array_4',
    'poor_visibility','poor_visibility_2','poor_visibility_3','gravity','antigravity','extend','bomb_seal',
    'delay_barrier','black_bullets','fast_only','slow_only','reverse_x','reverse_y','reverse_xy',
    'high_fire_1','oil_leak','giant_bullets'})do
    check(seen[id],'新增词条均可抽取：'..id)
end
for _,id in ipairs({352,466,467,468,469})do check(A.hasNightblind{level=29,cardId=id},'核对原生夜盲来源')end
check(not A.hasNightblind{level=29,cardId=464},'不通过卡名中的黑暗字样误判夜盲')
local function phase(rows)
    A.begin(run,6);run.affixes.rows=rows;A.activate(run)
end
local p={x=0,y=0,death=0};player=p
for _,test in ipairs({{'reverse_x',-4,3},{'reverse_y',4,-3},{'reverse_xy',-4,-3}})do
    phase({test[1]});local x,y=A.playerMotion(p,4,3)
    check(near(x,test[2])and near(y,test[3]),'键盘方向反转')
    x,y=A.touchDelta(4,3);check(near(x,test[2])and near(y,test[3]),'拖动目标按同一轴反转')
    p._touch_movement_used=true;x,y=A.playerMotion(p,x,y)
    check(near(x,test[2])and near(y,test[3]),'拖动反转不重复应用');p._touch_movement_used=nil
end
lstg.world={l=-192,r=192,b=-224,t=224}
phase({'gravity'});local _,y=A.playerMotion(p,0,0);check(near(y,-448/460),'重力按460到448换算')
phase({'antigravity'});_,y=A.playerMotion(p,0,0);check(near(y,.3*448/460),'反重力按460到448换算')
phase({'gravity','reverse_y'});_,y=A.playerMotion(p,0,4);check(near(y,-4-448/460),'反转输入不反转重力')
p.lock=true;_,y=A.playerMotion(p,0,0);check(y==0,'控制锁期间不推离原位');p.lock=nil
phase({'fast_only'});check(A.inputKey('slow',true)==false,'高速锁不能切低速')
phase({'slow_only'});check(A.inputKey('slow',false)==true,'低速锁不能切高速')
-- 执行正式按键事件入口，不能只检查查询函数。
local input=assert(io.open('THlib/player/player_system.lua','rb'));local source=input:read('*a');input:close()
local start=assert(source:find('function system:updateKeyState()',1,true))
local finish=assert(source:find('function system:doKeyEvent',start,true))
local System={};assert(loadstring('return function(system) '..source:sub(start,finish-1)..' end'))()(System)
local inputState={player={key={slow=false,spell=true}},_keys={slow=true,spell=true},_keys_remove={},keyState={},keyStatePre={},doKeyEvent=function()end}
System.updateKeyState(inputState);check(inputState.keyState.slow==true,'正式按键系统收到强制低速')
phase({'fast_only','bomb_seal'});System.updateKeyState(inputState)
check(not inputState.keyState.slow and not inputState.keyState.spell,'正式事件入口封印慢速和Bomb')
local casts=0;lstg.system={castCharge4=function()casts=casts+1 end};D.reset()
local before=D.bombState(p)
check(not D.bombInput(p,{spell=true},{spell=false}) and D.bombState(p)==before and casts==0,'Bomb封印不消耗库存也不施放')
phase({'extend'});check(A.lifeRewards(run)==1,'本卡NMNB奖励一残机')
check(D.bombInput(p,{spell=true},{spell=false})and casts==1,'正常词条下Bomb仍可使用')
check(A.lifeRewards(run)==0,'成功使用Bomb使extend失败')
phase({'extend'});lstg.var.dead=1;check(A.lifeRewards(run)==0,'Miss使extend失败');lstg.var.dead=0
phase({'extend','immortal'});run.affixes.calamity=true
check(A.lifeRewards(run)==2,'灾厄奖励与NMNB奖励叠加')
p.__deathbomb_pending=true;check(A.lifeRewards(run)==1,'待决死的命中不提前发NM奖励');p.__deathbomb_pending=nil
local w={l=-192,r=192,b=-224,t=224};lstg.world=w
phase({'delay_barrier','bullet_fast'});run.affixes.barrier={l=-40,r=40,b=-40,t=40};A.activate(run)
local bullet={x=0,y=0,group=GROUP.ENEMY_BULLET}
check(near(A.motionRate(bullet),.6),'结界内敌弹0.5与全局1.2相乘')
check(near(A.motionRate(bullet,60,0),1.2),'离开结界立即恢复速度')
check(near(A.motionRate({x=0,y=0,IsLaser=true,group=GROUP.ENEMY_BULLET}),1.2),'曲激光不受局部半速影响')
check(near(A.motionRate({x=0,y=0,group=GROUP.PLAYER_BULLET}),.5),'自机弹也受局部半速影响，但不套敌弹加速')
local mx,my=A.playerMotion(p,4,2)
check(near(mx,2)and near(my,1),'结界内键盘移动半速')
mx,my=A.touchDelta(4,2);p._touch_movement_used=true;mx,my=A.playerMotion(p,mx,my)
check(near(mx,2)and near(my,1),'结界内触控灵敏度半速且不重复应用');p._touch_movement_used=nil
local f=assert(io.open('THlib/lib/Linput.lua','rb'));local input=f:read('*a');f:close()
local first=assert(input:find('function TouchInputMovement(',1,true))
local last=assert(input:find('function ApplyPendingTouchMovement(',first,true))
assert(loadstring(input:sub(first,last-1)))();TouchInputTimeScale=function()return 1 end
mx,my=TouchInputMovement(p,{touch_x=50,touch_y=0,touch_unlimited=false},4)
check(near(mx,2)and my==0,'限速触控的大幅拖动同样半速追赶')
mx=TouchInputMovement(p,{touch_x=1,touch_y=0,touch_unlimited=false},4)
check(near(mx,1),'小幅拖动目标不再次减半')
mx=TouchInputMovement(p,{touch_x=50,touch_y=0,touch_unlimited=true},4)
check(near(mx,50),'无限速触控消费已经减半的目标增量');p._touch_movement_used=nil
check(near(A.motionRate({x=41,y=0,a=2,b=2,group=GROUP.ENEMY_BULLET}),.6),'判定圆碰到结界即减速')
run.affix_time=100;A.frame(run)
local clock=run.affix_time;phase({'delay_barrier'});A.frame(run)
check(run.affix_time==clock+1 and near(run.affixes.barrier.l,A.le04.barrierStep({},lstg.world,clock+1).l),'换卡后结界相位使用本局连续时钟')
local b={}
for age=1,2000 do A.effects.barrierStep(b,w,age)
    check(b.l>=w.l-1e-6 and b.r<=w.r+1e-6 and b.b>=w.b-1e-6 and b.t<=w.t+1e-6,'四条边独立伸缩且留在场地')
end
-- 援护激光实际帧回调：100帧预警、10帧展开伤害、10帧收束，120帧回收。
laser={init=function(o,index,x,y,rot,l1,l2,l3,width)o.x,o.y,o.rot,o.w0,o.group,o.IsLaser=x,y,rot,width,GROUP.LASER,true end,frame=function()end}
cos=function(x)return math.cos(math.rad(x))end;sin=function(x)return math.sin(math.rad(x))end
GetResourceStatus=function()return 'global'end;SetResourceStatus=function()end
CheckRes=function()return true end
LoadTexture=function()end;LoadSound=function()end
lstg.world=w;w.scrl,w.scrr,w.scrb,w.scrt=100,500,50,500
objects={};phase({'laser_array'});run.affixes.combatAge=1;A.effects.spawnLaser(run,run.affixes)
local l=objects[#objects];check(l._affix_laser and l.class[1] and l.class[3],'运行中创建的激光回调立即可用')
for t=0,119 do l.timer=t;l.class.frame(l)
    check(l.colli==(t>=100 and t<110),'预警和收束阶段不能碰撞')
end
l.timer=120;l.class.frame(l);check(l.deleted,'激光不会无限累积')
-- 四个等级互斥，实际发射频率固定由词条决定，不再跟随抽到的作品/卡片难度。
local spawn,encounter=A.effects.spawnLaser,run.encounter
for level,id in ipairs({'laser_array','laser_array_2','laser_array_3','laser_array_4'})do
    check(A.terms[id].text=='激光阵 lv'..level and A.terms[id].axis=='laser','等级文字与互斥分组')
    for _,difficulty in ipairs({'lunatic','extra','phantasm','unreal'})do
        run.encounter={difficulty=difficulty};phase({id})
        check(A.laser_array==level,'词条激活后保存正确等级')
        local shots={};A.effects.spawnLaser=function(_,s)shots[#shots+1]=s.combatAge end
        for age=0,360 do run.affixes.combatAge=age;A.effects.frame(run,run.affixes)end
        local period=({100,80,60,40})[level];local first=({100,160,120,120})[level]
        check(shots[1]==first and #shots==math.floor((360-first)/period)+1,'起始保护及实际发射数量')
        for i=2,#shots do check(shots[i]-shots[i-1]==period,'四档固定发射间隔')end
    end
end
A.effects.spawnLaser,run.encounter=spawn,encounter
-- 激光阵的发射和既有光束共用作品时间；冻结在边界时也不能提前实弹化。
local savedSound=PlaySound
for _,level in ipairs({35,37}) do
    phase({'laser_array'});objects={};run.encounter={level=level}
    local c={slow=.5}
    boss_group={level==35 and {mhj_controller=c} or {mhj3_card={actors={{controller=c}}}}}
    local shots={}
    A.effects.spawnLaser=function(_,s)shots[#shots+1]=s.laserClock end
    local function advance(n)
        for _=1,n do run.affixes.combatAge=run.affixes.combatAge+1;A.effects.frame(run,run.affixes) end
    end
    advance(100);check(#shots==0 and run.affixes.laserClock==50,'半速发射时钟')
    c.slow=level==37 and .01 or 0
    advance(120);check(#shots==0 and run.affixes.laserClock==50,'时停期间不继续发射')
    c.slow=.5;advance(100);check(#shots==1 and shots[1]==100,'恢复后从原时钟继续发射')
    A.effects.spawnLaser=spawn
    local fires=0
    PlaySound=function(name)if name=='rogue_le04_support_fire' then fires=fires+1 end end
    spawn(run,run.affixes);local beam=objects[#objects]
    for _=1,200 do beam.class.frame(beam) end
    check(not beam.colli and fires==0 and near(beam._affix_clock,100),'半速预警长度')
    c.slow=level==37 and .01 or 0
    for _=1,20 do beam.class.frame(beam) end
    check(not beam.colli and fires==0 and near(beam._affix_clock,100),'实弹边界时停不能提前开火')
    c.slow=.5
    for _=1,20 do beam.class.frame(beam) end
    check(beam.colli and fires==1,'缓时有效段只播放一次发射音')
    for _=1,21 do beam.class.frame(beam) end
    check(beam.deleted and fires==1,'缓时收束与删除不泄漏光束')
end
A.effects.spawnLaser,PlaySound,boss_group,run.encounter=spawn,savedSound,nil,encounter
NativeTime={owner={},scale=.25};run.encounter={level=36}
check(A.effects.laserTimeRate(run)==1,'全局逻辑预算已经缩放，不能二次减速')
NativeTime.scale=.01
check(A.effects.laserTimeRate(run)==0,'全局时停期间保持激光状态')
NativeTime=nil;GetCurrentSuperPause=function()return 30 end
check(A.effects.laserTimeRate(run)==0,'引擎超级暂停期间不推进激光阵')
GetCurrentSuperPause=nil
NativeTime=nil;run.encounter=encounter
-- 用正式捕获边界执行图层序列，验证黑化只捕获弹体、不覆盖Boss/自机/UI。
GetResourceStatus=function()return 'global'end;SetResourceStatus=function()end
CreateRenderTarget=function()end;LoadFX=function()end;Color=function(...)return {...}end
SetViewMode=function(mode)lstg.viewmode=mode end;SetRenderRect=function()end
local stack,posts,used={}, {},{}
PushRenderTarget=function(name)check(not used[name],'同一帧不重复使用同一目标');used[name]=true;stack[#stack+1]=name end
PopRenderTarget=function(name)check(stack[#stack]==name,'画面目标栈顺序正确');stack[#stack]=nil end
RenderClear=function()end
PostEffect=function(name,target,sampler,blend,constants)posts[#posts+1]={mode=constants[2][1],constants=constants}end
RenderRect=function()end;SetImageState=function()end
phase({'black_bullets'})
local own={group=GROUP.PLAYER_BULLET,layer=-660}
local enemyLow={group=GROUP.ENEMY_BULLET,layer=-700}
local enemyLaser={group=GROUP.ENEMY_BULLET,layer=-690,IsLaser=true}
local bossBody={group=GROUP.ENEMY,layer=-600}
local body={group=4,layer=-400}
local enemyShot={group=GROUP.ENEMY_BULLET,layer=-200}
local otherEffect={group=0,layer=-200}
local fog={group=0,layer=-199,_affix_enemy_mist=true}
objects={own,enemyLow,enemyLaser,bossBody,body,enemyShot,otherEffect,fog}
A.beforeDraw();local order={};for _,o in ipairs(objects)do order[#order+1]=o end
table.sort(order,function(a,b)return a.layer<b.layer end)
for _,o in ipairs(order)do
    if o._affix_fence then o.class.render(o)
    else check((#stack>0)==not not (A.effects.isBullet(o) or o._affix_enemy_mist),'保持图层，弹体与敌弹出生雾进入黑化目标')end
end
A.afterDraw();check(#stack==0 and #posts==3,'弹体与出生雾分层合成且无栈残留')
check(enemyShot.layer==-200 and bossBody.layer==-600,'绘制后还原临时图层，逻辑层不变')
for _,p in ipairs(A.effects.fences)do check(p[1].hide and p[2].hide,'捕获边界仅在当前绘制中启用')end
phase({'black_bullets'})
objects={
    {group=GROUP.ENEMY_BULLET,layer=-100.00002},
    {group=0,layer=-100.00001},
    {group=GROUP.ENEMY_BULLET,layer=-100},
}
used={};posts={};A.beforeDraw();order={};for _,o in ipairs(objects)do order[#order+1]=o end
table.sort(order,function(a,b)return a.layer<b.layer end)
for _,o in ipairs(order)do
    if o._affix_fence then o.class.render(o)
    else check((#stack>0)==not not A.effects.isBullet(o),'弹雾微小图层间距不造成捕获区间交错')end
end
A.afterDraw();check(#stack==0 and #posts==2,'微小图层场景正确合成并出栈')
phase({'delay_barrier'});run.affixes.barrier={l=-20,r=40,b=-10,t=50};A.activate(run)
lstg.worldoffset={centerx=5,centery=-7,hscale=1.2,vscale=.8,dx=3,dy=4}
posts={};local region=A.beginWorld();A.endWorld(region)
check(#stack==0 and #posts==1 and posts[1].mode==1,'完整场景只合成一次，避免RT顶点复用导致移位')
local c=posts[1].constants[1]
check(near(c[1],(100+(10-30-(5-480/2+3/1.2))/480*400)/960),'反色横坐标与世界相机一致')
check(near(c[2],(50+(20-30-(-7-(448/1.2)/2+4/.8))/(448/1.2)*450)/540),'反色纵坐标与世界相机一致')
-- 黑化病不再捕获魔理沙的连续激光、本体或子机。
local mf=assert(io.open('THlib/player/marisa/marisa.lua','rb'));local ms=mf:read('*a');mf:close()
local mstart=assert(ms:find('function marisa_player:render()',1,true))
local mfinish=assert(ms:find('local bullets = {}',mstart,true))
local beams=0;marisa_player={CreateLaser=function()
    check(#stack==0,'魔理沙连续激光保留原色');beams=beams+1
end}
player_class={render=function()check(#stack==0,'魔理沙本体保持原色')end}
Render=function(name)
    if name=='marisa_support' then check(#stack==0,'魔理沙子机保持原色')
    else check(#stack==0,'激光光效保留原色')end
end
local drops=GameDrops;GameDrops={bulletScale=function()return 1 end}
assert(loadstring(ms:sub(mstart,mfinish-1)))()
used={};posts={};phase({'black_bullets'})
marisa_player.render{sp={{0,0},{0,0},{0,0},{0,0}},timer=1,fire=1,nextshoot=0,hitting={},offset={100,100,100,100},bright={}}
check(beams==4 and #stack==0 and #posts==0,'四束我方激光不进入黑化目标')
GameDrops=drops
A.clear(run);check(not A.bomb_seal and A.focus==nil and not A.barrier and not A.black_bullets and A.reverse==nil and A.gravityRate==0,'切卡恢复全部新增效果')
print('扩展词条检查通过：'..n..'项')
]=]
assert(loadstring(setup..checks))()
