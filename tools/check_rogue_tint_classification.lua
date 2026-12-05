-- 模拟引擎的实例表/内建属性分离，检查黑白化筛选、动态变形及弹池复用。
local f=assert(io.open('tools/check_rogue_affixes.lua','rb'));local setup=f:read('*a');f:close()
setup=setup:sub(1,assert(setup:find('for _,test in ipairs',1,true))-1)
local checks=[=[
GROUP.GHOST,GROUP.PLAYER_BULLET=0,3
local classify=A.effects.isBullet
local function body(markers,group,image)
    local engine={group=group or GROUP.ENEMY_BULLET,img=image or '正常弹图',status='normal'}
    local reads={}
    local o=setmetatable({}, {__index=function(_,key)
        reads[key]=(reads[key]or 0)+1;return engine[key]
    end})
    for key,value in pairs(markers or {})do rawset(o,key,value)end
    return o,engine,reads
end
local cases={
    {{},GROUP.ENEMY_BULLET,true},{{},GROUP.INDES,true},{{},GROUP.GHOST,false},
    {{},GROUP.PLAYER_BULLET,false},{{},GROUP.PLAYER_BULLET,true,true},
    {{IsLaser=true},nil,false},{{IsBoss=true},nil,false},{{_bosssys={}},nil,false},
    {{asl={kind='bullet'}},nil,true},{{asl={kind='boss'}},nil,false},
    {{asl={kind='beam'}},nil,false},{{asl={kind='curve'}},nil,false},{{asl={kind='bullet',affixLaser=true}},nil,false},
    {{mhj={is_projectile=true,type=8,controller={}}},nil,true},
    {{mhj={is_projectile=true,type=0,controller={}}},nil,false},
    {{mhj={is_projectile=true,type=8,dis=0,controller={}}},GROUP.GHOST,true},
    {{mhj={is_projectile=true,type=8,kind='enemy',controller={}}},nil,false},
    {{mhj={is_projectile=true,type=8,kind='decoration',controller={}}},nil,false},
    {{mhj={is_projectile=true,type=8,kind='laser',controller={}}},nil,false},
    {{mhj={is_projectile=true,type=8,affixLaser=true,controller={}}},nil,false},
    {{controller={friendly=true}},nil,false},{{controller={friendly=true}},GROUP.PLAYER_BULLET,true,true},
    {{controller={visual=true}},nil,false},{{controller={effectLayer=true}},nil,false},
    {{mode='bullet'},GROUP.GHOST,true},{{mode='bullet',emitter=true},nil,false},
    {{mode='enemy'},nil,false},{{mode='effect'},nil,false},
    {{_sourcePoolBody=true},nil,false},{{_sourcePoolBody=true,mhj={is_projectile=true,type=8}},nil,true},
    {{_original_despawning=true,imgclass={native_game=10}},GROUP.GHOST,true},
    {{_original_despawning=true,imgclass={}},GROUP.GHOST,false},
    {{_affix_giant=true},GROUP.GHOST,true},{{_affix_giant=true},GROUP.GHOST,false,true},
}
for _,kind in ipairs({'laser','beam','curve'})do cases[#cases+1]={{kind=kind},nil,false}end
for _,mode in ipairs({'laser','ray','bend'})do cases[#cases+1]={{mode=mode},nil,false}end
for _,case in ipairs(cases)do
    local o,engine,reads=body(case[1],case[2])
    local value=classify(o,case[4],true,engine.group)
    check(not not value==case[3],'筛选结果改变：'..tostring(case[1].kind or case[1].mode or #cases))
    check(not reads.group,'ObjList已经提供组号，不应再次查询引擎')
    for key in pairs(reads)do check(key=='img','缺省自定义字段进入了引擎GetAttr：'..key)end
    check(not not classify(o,case[4],true)==case[3],'独立调用仍从引擎读取实际组号')
end
local o,engine=body()
check(classify(o,false,true),'初始普通弹')
o.IsLaser=true;check(not classify(o,false,true),'同对象变激光后立即排除')
o.IsLaser=nil;o.imgclass={native_game=10};o._original_despawning=true;engine.group=GROUP.GHOST
check(classify(o,false,true)and not classify(o,false,false),'退场保留原消弹，禁止大玉替换')
o._original_despawning=nil;o._sourcePoolBody=true
check(not classify(o,false,true),'退役弹池壳体立即排除')
o.mhj={is_projectile=true,type=8,controller={}};engine.group=GROUP.ENEMY_BULLET
check(classify(o,false,true),'弹池同一壳体复用为新弹后重新分类')
engine.img='img_void';check(not classify(o,false,true),'动态切换空图后立即排除')
engine.img='正常弹图';check(classify(o,false,true),'空图恢复后重新纳入')
print('PASS 黑白化实例筛选、引擎属性查询、动态变形/退场/弹池复用：'..n..'项')
]=]
assert(loadstring(setup..checks))()
