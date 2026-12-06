-- 执行真实光背与二非协程：模拟Sub瞬移不更新dx/dy，核对炮台、受弹框和回收。
local function read(path)local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local fixture=read('tools/check_theis_entry.lua')
fixture=fixture:sub(1,assert(fixture:find("assert(E._editor_class['stage3Cmid_boss2:Lunatic']",1,true))-1)
local W,E=assert(loadstring(fixture..'\nreturn W,E'))()
W.prepareRogue()
local spawned={}
New=function(class,...)
    local o={class=class,_live=true,timer=0,ani=0,x=0,y=0,rot=0,vx=0,vy=0,ax=0,ay=0,omiga=0,hscale=1,vscale=1}
    local init=class.init or class[1];if init then init(o,...)end
    spawned[#spawned+1]=o
    return o
end
local function near(a,b,label)assert(math.abs(a-b)<1e-7,label..': '..a..' / '..b)end
local checks=0
local function check(ok,label)assert(ok,label);checks=checks+1 end
local function step(light)
    light.class[3](light);light.timer=light.timer+1
    for _,flower in ipairs(light.flowers)do flower.class.frame(flower);flower.timer=flower.timer+1 end
    for _,part in ipairs(light.parts)do part.class.frame(part);part.timer=part.timer+1 end
end
local owner={_live=true,x=0,y=384,dx=0,dy=0,colli=true}
local light=E.New(E.s6_boss.back_light,owner)
owner.y=100 -- 原作show_eff的瞬移；引擎位移属性仍为0。
step(light)
near(light.x,owner.x,'光背横坐标没有跟随入场')
near(light.y,owner.y,'光背受弹框留在出生点')
for i,flower in ipairs(light.flowers)do
    near(flower.x,owner.x+light.flowers_pos[i][1],'炮台横坐标错误')
    near(flower.y,owner.y+light.flowers_pos[i][2],'炮台纵坐标仍在屏幕外')
end
-- 引擎已报告移动时，也只能同步一次，不能把实际位置差与dx/dy叠加。
owner.x,owner.y,owner.dx,owner.dy=24,126,24,26
step(light)
near(light.x,24,'水平位移重复积分');near(light.y,126,'垂直位移重复积分')
owner.x,owner.y,owner.dx,owner.dy=0,100,0,0;step(light)
E.s6_boss.back_light.appear(light)
for _=1,151 do step(light)end
check(light.colli and not owner.colli,'光背展开后仍使用原作受弹目标切换')
near(light.y,owner.y,'受弹框与Boss位置分离')
-- 真实Scpr二非攻击从修正后的五朵花坐标发弹，不更改数量或攻击参数。
local shots={}
local newBullet=E.stg.newBulletStraight
E.stg.newBulletStraight=function(style,color,blend,x,y,...)
    shots[#shots+1]={x=x,y=y}
    return newBullet(style,color,blend,x,y,...)
end
owner.back_light=light;owner.task=nil
local card=E._editor_class['stage6bossScpr:Lunatic'].cards[6]
check(card.name=='常规攻击2','定位的是六面关底二非')
card.init(owner)
for _=1,180 do E.task.Do(owner)end
check(#shots>0,'二非未产生实际弹体')
for _,shot in ipairs(shots)do
    check(shot.y>=-224 and shot.y<=224,'二非仍从屏幕外发弹')
end
E.stg.newBulletStraight=newBullet
-- 主人退场仍使用原光背淡出回收任务，且后续帧不反复追加删除协程。
local delAll=E.s6_boss.back_light.delAll
local deletes=0
E.s6_boss.back_light.delAll=function(o)deletes=deletes+1;return delAll(o)end
owner._live=false
step(light);check(light.delflag,'主人删除后未启动原作淡出')
step(light);step(light);check(deletes==1,'主人删除后重复启动淡出任务')
print('祈华梦光背位置检查通过：入场瞬移、正常移动、受弹目标、二非实际发弹及退场，共'..checks..'项')
