-- 同真实TH10满火力子机桥逐帧对照；渲染使用真实ANM与图片尺寸，不访问玩家数据。
local f=assert(io.open('tools/check_original_bullet_phase.lua','rb'));local setup=f:read('*a');f:close()
setup=setup:sub(1,assert(setup:find('local checks=0',1,true))-1)
local tests=[=[
local M=dofile('THlib/player/reimu/th10_style.lua')
local A=OriginalANM
local data=dofile('mod/GAME/original/players/10.lua').pl00a
local profile={};local probe={x=17,y=-200}
M.mainEmission(probe,function(x,y,speed,angle,damage,hx,hy,interval,slot)
    profile[#profile+1]={x,y,speed,angle,damage,hx,hy,interval,slot}
end)
assert(#profile==2 and profile[1][1]==27 and profile[2][1]==7)
for _,r in ipairs(profile)do
    local source=data.levels[5].shots[1]
    assert(r[2]==-200 and r[3]==source.speed and r[4]==90 and r[5]==2*source.interval/4*1.2
        and r[6]==source.hx/2 and r[7]==source.hy/2 and r[8]==source.interval)
end
local fields=0;for _ in pairs(probe)do fields=fields+1 end
assert(probe.x==17 and probe.y==-200 and fields==2,'只读主炮定义修改了机体')
local host={x=0,y=-176,sp={{},{},{},{}},__slow_flag=false}
local source={x=host.x,y=host.y,original_game=10,original_archive='pl00',original_data=data,
    original_machine={character=0,shot=0},__slow_flag=false}
SequenceResources={state=function()return {game=10,power=80}end,
    animation=function(game,archive,id)
        return A.new(game,archive,assert(A.load(game,archive).ids[id]))
    end}
dofile('THlib/sequence_options.lua')
M.init(host)
SequenceResources.updateOptions(source)
local checks=0
for frame=1,480 do
    host.x=math.sin(frame/31)*120;host.y=-176+frame%80
    host.__slow_flag=math.floor(frame/60)%2==1
    source.x,source.y,source.__slow_flag=host.x,host.y,host.__slow_flag
    M.updateSupport(host);SequenceResources.updateOptions(source)
    for i=1,4 do
        assert(math.abs(host.sp[i][1]-source.original_options[i][1])<1e-8
            and math.abs(host.sp[i][2]-source.original_options[i][2])<1e-8,
            '高速展开/低速收拢或0.3跟随与TH10A不符：'..frame..':'..i)
        checks=checks+1
    end
end
local pool='stage';GetResourceStatus=function()return pool end;SetResourceStatus=function(v)pool=v end
M.prepare();assert(pool=='stage','预载后没有还原资源池')
GameDrops={bulletScale=function()return 1 end}
local sprite=A.load(10,'pl00').sprites[29].img
for _,angle in ipairs({0,37,90,147,270})do
    local o={x=7,y=9,rot=angle,hscale=1,vscale=1}
    M.newShot(o,false);M.render(o)
    assert(o.reimu_vm.sprite==29 and o.reimu_vm.follow,'诱导札没有使用TH10A原始主体动画')
    assert(calls[#calls].name==sprite,'诱导札仍绘制原长针或替代贴图')
    M.release(o);AfterFrame();assert(o.reimu_vm==nil,'弹体退役没有解绑动画')
end
local effect={x=7,y=9,rot=90,hscale=1,vscale=1}
M.newShot(effect,true)
for age=0,29 do
    assert(not effect.reimu_vm.finished,'原作命中特效提前消失')
    assert(effect.reimu_vm.sprite==30+math.floor(age/10),'命中特效未沿原作三帧序列播放')
    M.step(effect)
end
assert(effect.reimu_vm.finished,'原作30帧命中特效没有结束')
M.release(effect);AfterFrame()
-- 实际框架优先分派类表回调，不能从引擎实例查找自定义方法。
local f=assert(io.open('THlib/player/player_system.lua','rb'));local code=f:read('*a');f:close()
local update=assert(code:match('%["frame.updateSupport"%] = { 93%.5, (function%b().-\n    end) }'))
local callback=assert(loadstring('return '..update))()
local invoked=false
callback({class={updateSupport=function(p)invoked=true end}})
assert(invoked,'项目灵梦没有接入默认子机更新事件')
local ordinary={class={},timer=0,splock=false,max_support_radius=45,min_support_radius=20,lh=0,
    supportx=1,supporty=2,support_sign=1,sp={{},{},{},{}}}
callback(ordinary)
assert(math.abs(ordinary.sp[1][1]-1)<1e-8 and ordinary.sp[1][2]==47,'其他自机的默认环绕子机被改动')
print('灵梦A子机480帧逐点对照通过：'..checks..'点；诱导札、30帧命中特效及动画回收通过')
]=]
assert(loadstring(setup..tests))()
