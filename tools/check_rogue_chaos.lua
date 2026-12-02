-- 混沌：真实词条入口、每帧基准轨迹、双方弹体、源坐标、超级暂停与弹池复用。
local f=assert(io.open('tools/check_rogue_affixes.lua','rb'));local setup=f:read('*a');f:close()
setup=setup:sub(1,assert(setup:find('for _,test in ipairs',1,true))-1)
local checks=[=[
GROUP.PLAYER_BULLET,GROUP.GHOST=3,0
local function phase(rows)
    local draw=A.draw;A.draw=function()return rows end
    A.begin(run,6);A.draw=draw;A.activate(run)
end
check(A.terms.chaos.text=='混沌' and A.terms.chaos.kind=='calamity','注册灾厄词条')
local found=false
for seed=1,1000 do for _,id in ipairs(A.draw(seed,38,7)) do if id=='chaos' then found=true end end end
check(found,'混沌进入灾厄抽取池')
local function trajectory()
    phase({'chaos','bullet_fast'})
    check(run.affixes.calamity and A.lifeRewards(run)==1,'混沌按灾厄给予额外残机奖励')
    local moving={group=5,x=0,y=0,vx=2,vy=-3,ax=0,ay=0}
    local own={group=3,x=8,y=9,vx=0,vy=0,ax=0,ay=0}
    local laser={group=10,x=4,y=5,vx=0,vy=0,kind='laser'}
    local emitter={group=5,x=3,y=4,emitter=true,vx=0,vy=0,ax=0,ay=0}
    objects={moving,own,laser,emitter}
    local trace={}
    local r2sum=0
    for tick=1,1000 do
        A.beforeLogic();A.activate(run)
        check(near(moving.x,(tick-1)*2.4) and near(moving.y,(tick-1)*-3.6),'正常弹道不积累随机漂移')
        check(own.x==8 and own.y==9,'静止自机弹每帧仍以原位置为圆心')
        A.beforeObjects();moving.x,moving.y=moving.x+2,moving.y-3;A.afterObjects()
        local dx,dy=moving.x-tick*2.4,moving.y-tick*-3.6
        check(dx*dx+dy*dy<=1+1e-8,'移动弹始终在本帧预期位置的半径1圆内')
        dx,dy=own.x-8,own.y-9;local d2=dx*dx+dy*dy
        check(d2>0 and d2<=1+1e-8,'静止弹和自机弹也会产生有界扰动')
        check(laser.x==4 and laser.y==5 and emitter.x==3 and emitter.y==4,'不移动激光或发射器')
        check(moving.vx==2 and moving.vy==-3,'不修改源速度')
        trace[#trace+1]=string.format('%.9f,%.9f',moving.x,moving.y);r2sum=r2sum+d2
    end
    check(math.abs(r2sum/1000-.5)<.04,'采样按圆面积分布而非圆周或方形')
    A.clear(run);check(near(moving.x,2400) and own.x==8 and not moving._affix_chaos,'切卡还原位置并清理扰动记录')
    return table.concat(trace,';')
end
local savedRand=Rand;Rand=function()error('混沌不应消费发弹随机源')end
-- phase本身需要抽词条，已由固定draw替代；运动不能调用全局Rand。
local a,b=trajectory(),trajectory();Rand=savedRand
check(a==b,'同种子和同输入得到完全相同的抖动轨迹')
phase({'chaos'})
local source={fx=317,fy=200,is_projectile=true,type=1,controller={}}
local spring={group=5,x=0,y=27,mhj=source}
local night={group=5,x=0,y=0,mhj={fx=481,fy=360,is_projectile=true,type=1,controller={}},_affix_source_scale=2/3}
local snow={group=5,x=0,y=0,asl={x=4.5,y=-4.8,kind='bullet'}}
local summer={group=5,x=0,y=0,cx=320,cy=240,mode='bullet'}
objects={spring,night,snow,summer}
local swept=false
A.deferChaosSweep(night,function(o)
    check(near((o.mhj.fx-481)*2/3,o.x) and near((360-o.mhj.fy)*2/3,o.y),'永夜穿越判定读取扰动后的坐标')
    swept=true
end)
A.afterObjects()
check(swept,'执行延后的穿越判定')
check(near(source.fx-317,spring.x) and near(227-source.fy,spring.y),'春雪源坐标和显示/碰撞一致')
check(near((snow.asl.x-4.5)*48,snow.x) and near((snow.asl.y+4.8)*48,snow.y),'雪莲华48倍坐标换算')
check(near(summer.cx-320,summer.x) and near(240-summer.cy,summer.y),'夏夜祭坐标换算')
local paused=false;GetCurrentSuperPause=function()return paused and 20 or 0 end
local x,y=spring.x,spring.y;paused=true
A.beforeLogic();A.afterObjects()
check(spring.x==x and spring.y==y,'超级暂停保留冻结弹体原有扰动')
spring.nopause=true;A.beforeLogic();check(spring.x==0 and spring.y==27,'不停顿弹体继续从基准位置运动')
A.afterObjects();check(spring.x~=x or spring.y~=y,'不停顿弹体仍更新扰动')
paused=false;A.beforeLogic()
check(source.fx==317 and source.fy==200 and night.mhj.fx==481 and snow.asl.x==4.5 and summer.cx==320,'所有源坐标完整还原')
A.afterObjects()
spring._affix_chaos=nil;spring.x,spring.y=999,888 -- 模拟弹池清空并重新初始化同一张Lua实例表。
night.deleted=true;A.beforeLogic()
check(spring.x==999 and spring.y==888,'旧记录不能写回已被弹池复用的对象')
A.clear(run);phase({'chaos'})
local retired={group=5,x=0,y=0,_sourcePoolBody=true,mhj={is_projectile=true,type=1,fx=481,fy=360,controller={}}}
A.deferChaosSweep(retired,function()error('已退役弹体不能再做穿越判定')end)
retired.mhj=nil;objects={retired};A.afterObjects()
check(retired.x==0 and retired.y==0 and not retired._affix_chaos and not retired._affix_chaos_sweep,'同帧退役的弹池壳体不再参与扰动和延后回调')
A.deferChaosSweep(retired,function()error('复用后不能执行上一代弹体的回调')end)
retired.mhj={is_projectile=true,type=1,fx=481,fy=360,controller={}};A.afterObjects()
check(retired._affix_chaos and not retired._affix_chaos_sweep,'复用后的新弹体只接受本代扰动')
A.clear(run);check(not A.chaos,'退出阶段后关闭混沌')
print('混沌词条轨迹、坐标和生命周期检查通过：'..n..'项')
]=]
assert(loadstring(setup..checks))()
