-- 执行祈华梦权杖X的真实构造器，覆盖可见GHOST火弹、隐藏判定及激光预警分类。
local function read(path)
    local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s
end
local setup=read('tools/check_theis_entry.lua')
setup=setup:sub(1,assert(setup:find("assert(E._editor_class['stage3Cmid_boss2:Lunatic']",1,true))-1)
local checks=[=[
local A={le04=dofile('mod/rogue_le04_effects.lua')}
local V=dofile('mod/rogue_affix_effects.lua')(A)
W.prepareRogue()
local objects={}
New=function(class,...)
    local o={class=class,_live=true,timer=0,ani=0,x=0,y=0,rot=0,vx=0,vy=0,omiga=0,
        hscale=1,vscale=1,a=0,b=0,hide=false}
    objects[#objects+1]=o
    local init=class.init or class[1];init(o,...)
    return o
end
local fire=E.New(E._editor_class['s2_二符发射火弹:Lunatic'],0,0,2,90,1)
local proxy=objects[#objects]
assert(fire.group==GROUP.GHOST and fire.img:match('ani:s2_fire_drop$') and not fire.hide,
    '未覆盖权杖X可见火弹：'..tostring(fire.group)..','..tostring(fire.img)..','..tostring(fire.hide))
assert(proxy~=fire and proxy.hide and proxy.mst==fire,'原作隐藏判定代理被改变')
assert(V.isBullet(fire,false,true),'GHOST火弹未进入黑白化范围')
local originalGroup,originalImage=fire.group,fire.img
fire.timer=11;fire.class.frame(fire)
assert(fire.class==fire.logclass and V.isBullet(fire,false,true),'出生雾切回逻辑类后丢失弹体身份')
assert(fire.group==originalGroup and fire.img==originalImage,'显示标记改变了原作分组或动画')
for _,name in ipairs({'s2_二符权杖激光:Lunatic','s2_二符使魔预警:Lunatic','s2_二符扫地激光','s2_二符扫地激光虚影'})do
    local context,beam={}
    E.task.New(context,function()beam=E.New(E._editor_class[name],0,0,1,E.COLOR_RED)end)
    E.task.Do(context)
    assert(beam.group==GROUP.INDES and not V.isBullet(beam,false,true),'激光或预警被黑白化：'..name)
end
fire.status='del'
assert(not V.isBullet(fire,false,false) and V.isBullet(fire,false,true),'大玉与黑白化的退场筛选被混用')
fire.status,fire.group='normal',GROUP.ENEMY
assert(not V.isBullet(fire,false,true),'弹体转成敌机后仍沿用旧显示身份')
print('权杖X实际火弹、出生切类、隐藏判定、四类激光预警及退场分类通过')
]=]
assert(loadstring(setup..checks))()
