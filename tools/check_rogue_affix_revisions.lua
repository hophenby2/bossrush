-- 黑化范围、大玉纯绘制、实际Miss扣残和持续扣雷条；不访问玩家数据。
local f=assert(io.open('tools/check_rogue_affixes.lua','rb'));local setup=f:read('*a');f:close()
setup=setup:sub(1,assert(setup:find('for _,test in ipairs',1,true))-1)
local checks=[=[
GROUP.GHOST,GROUP.PLAYER_BULLET=0,3
LAYER={ENEMY_BULLET=-200}
object={RawDel=function(o)o.deleted=true end}
local function phase(rows)
    A.begin(run,6);run.affixes.rows=rows;A.activate(run)
end
check(A.terms.extend.kind=='positive','extend为正面词条')
local foundExtend,seen=false,{}
for seed=1,2000 do
    for _,id in ipairs(A.draw(seed,1,1))do
        if id=='extend' then foundExtend=true end
    end
    local levels=0
    for _,id in ipairs(A.draw(seed*104729,40,7))do
        seen[id]=true
        if id:match('^high_fire_')then levels=levels+1 end
    end
    check(levels<=1,'一石二鸟不重复抽取')
end
check(foundExtend,'extend可以在一面抽出')
for _,id in ipairs({'high_fire_1','oil_leak','giant_bullets'})do
    check(seen[id],'新增词条可抽取：'..id)
end
-- 调用实际item.PlayerMiss，附加扣残不篡改Miss统计。
int,max=math.floor,math.max
dofile('THlib/item/item_func.lua')
local p={name='Reimu',x=0,y=0,death=0};player=p
local rf=assert(io.open('mod/roguelike.lua','rb'));local rs=rf:read('*a');rf:close()
local R={MISS_LIMIT=3}
assert(loadstring('return function(R) '..assert(rs:match('function R.missLimit%(run%).-\nend'))..' end'))()(R)
for _,effects in ipairs({{}, {miss_relief=1}})do
    run.tech={id=1,effects=effects}
    local cost=effects.miss_relief and 1 or 2
    run.extra_lives,run.affix_life_penalty=0,0;lstg.var.dead,lstg.var.man=0,0
    stage.current_stage.AllowMissCount=2;phase({'high_fire_1'})
    item.PlayerMiss(p)
    check(lstg.var.dead==1,'一石二鸟不伪造多次Miss')
    check(stage.current_stage.AllowMissCount-lstg.var.dead==2-cost,'一石二鸟基础扣2残，科技减为1残')
    check(R.missLimit(run)==stage.current_stage.AllowMissCount+1,'结算阈值与HUD扣残一致')
    local remaining=stage.current_stage.AllowMissCount-lstg.var.dead
    A.clear(run);check(stage.current_stage.AllowMissCount-lstg.var.dead==remaining,'切卡不会退还已扣残机')
    A.addLife(run);check(stage.current_stage.AllowMissCount-lstg.var.dead==remaining+1,'奖励残机可以抵补额外消耗')
end
run.tech=nil
run.extra_lives,run.affix_life_penalty=0,0;lstg.var.dead=0;phase({'high_fire_1'})
item.PlayerMiss(p)
check(lstg.var.dead<R.missLimit(run) and stage.current_stage.AllowMissCount-lstg.var.dead==0,'扣到0残仍可继续')
item.PlayerMiss(p);check(lstg.var.dead>=R.missLimit(run),'0残再Miss才结算')
phase({'extend'});check(A.lifeRewards(run)==1,'正面extend保留NMNB奖励')
item.PlayerMiss(p);check(A.lifeRewards(run)==0,'实际Miss使extend失败')
-- 漏油先恢复后扣条，0雷0条不出现负数，也不计为使用Bomb。
run.affix_life_penalty,run.extra_lives=0,0;D.reset();phase({'oil_leak','extend'})
local unit=D.BOMB_FRAMES*10000;local stock=lstg.var.upgrades.players[1]
stock.bombs,stock.bomb_fraction=3,unit/2
for _=1,300 do D.playerStep(p)end
check(near(stock.bomb_fraction,unit/2+300*10000-300*unit/1000),'漏油持续缓慢净扣雷条')
check(stock.bombs==3 and A.lifeRewards(run)==1,'漏油不误算为主动用雷')
stock.bomb_fraction=0;D.playerStep(p)
check(stock.bombs==2 and stock.bomb_fraction==unit*.99,'条空拆一雷并填至99%')
stock.bombs,stock.bomb_fraction=0,0
for _=1,4000 do D.playerStep(p)end
check(stock.bombs==0 and stock.bomb_fraction==0,'漏油至0雷0条为止')
A.clear(run);D.playerStep(p);check(stock.bomb_fraction==10000,'切卡后恢复正常填充')
-- 大玉替身只在渲染期间隐藏原弹，不改图片绑定或任意判定字段。
GetResourceStatus=function()return 'global'end;SetResourceStatus=function()end
CreateRenderTarget=function()end;LoadFX=function()end;Color=function(...)return {...}end
SetViewMode=function(mode)lstg.viewmode=mode end;SetRenderRect=function()end
local stack,posts,tints={},0,{}
PushRenderTarget=function(name)stack[#stack+1]=name end
PopRenderTarget=function(name)check(stack[#stack]==name,'黑化合成栈配对');stack[#stack]=nil end
RenderClear=function()end
PostEffect=function(_,_,_,_,data)posts=posts+1;tints[#tints+1]=data[2][2] end
COLOR={BLUE=6}
SetImageState=function(image,_,alpha,r,g,b)
    if image:match('^ball_huge')then
        check(image=='ball_huge6' and r==255 and g==255 and b==255,'固定COLOR_BLUE且不叠乘原弹染色')
    end
end
local rendered={}
Render=function(image,x,y,rot,h,v)
    check(image=='ball_huge6' and rot==0 and h==1 and v==1,'统一原生64像素蓝色大玉')
    rendered[#rendered+1]={image,x,y,black=#stack>0}
end
for _,tint in ipairs({false,'black_bullets','white_bullets'})do
    local black=tint~=false
    phase(black and {'giant_bullets',tint} or {'giant_bullets'})
    local a={group=GROUP.ENEMY_BULLET,layer=-200,x=5,y=6,a=1,b=2,rect=true,rot=35,img='needle',hscale=.2,vscale=.3,hide=false,_index=4}
    local own={group=GROUP.PLAYER_BULLET,layer=-660,x=0,y=0,hide=false}
    local beam={group=GROUP.LASER,layer=-200,x=0,y=0,hide=false}
    local curve={group=GROUP.ENEMY_BULLET,layer=-200,asl={kind='curve'},hide=false}
    local friendly={group=GROUP.ENEMY_BULLET,layer=-200,mhj={is_projectile=true,controller={friendly=true}},hide=false}
    local b={group=GROUP.INDES,layer=-200,x=8,y=9,a=3,b=4,hide=false,asl={kind='bullet',alpha=100,red=100,green=100,blue=100}}
    local c={group=GROUP.ENEMY_BULLET,layer=-200,x=10,y=11,a=5,b=6,hide=false,mhj={is_projectile=true,controller={}}}
    local e={group=GROUP.ENEMY_BULLET,layer=-200,x=12,y=13,a=7,b=8,hide=false,mode='bullet'}
    local emitter={group=GROUP.ENEMY_BULLET,layer=-200,mode='bullet',emitter=true,hide=false}
    local invisible={group=GROUP.ENEMY_BULLET,layer=-200,mhj={is_projectile=true,type=0,controller={}},hide=false}
    local blank={group=GROUP.ENEMY_BULLET,layer=-200,img='img_void',hide=false}
    local decor={group=GROUP.ENEMY_BULLET,layer=-200,mhj={is_projectile=true,controller={effectLayer=true}},hide=false}
    local cancelled={group=GROUP.GHOST,layer=-201,mhj={kind='projectile',is_projectile=true,type=8,dis=true,controller={}},hide=false}
    local nativeCancel={group=GROUP.GHOST,layer=-202,_original_despawning=true,imgclass={native_game=7},hide=false}
    local sourceBeam={group=GROUP.ENEMY_BULLET,layer=-203,asl={kind='bullet',affixLaser=true},hide=false}
    local nightBeam={group=GROUP.ENEMY_BULLET,layer=-203,mhj={kind='batch',is_projectile=true,affixLaser=true},hide=false}
    objects={a,own,beam,curve,friendly,b,c,e,emitter,invisible,blank,decor,cancelled,nativeCancel,sourceBeam,nightBeam};rendered={};posts=0;tints={}
    A.beforeDraw()
    check(a.hide and b.hide and c.hide and e.hide,'各作品普通弹交给同层大玉绘制对象')
    check(not own.hide and not beam.hide and not curve.hide and not friendly.hide and not emitter.hide,'双方激光、自机弹和发射器不替换')
    check(not invisible.hide and not blank.hide and not decor.hide,'透明逻辑弹和纯背景装饰不会变成可见大玉')
    check(not cancelled.hide and not nativeCancel.hide and not sourceBeam.hide,'大玉不能覆盖原生/春雪消弹或拉伸光束')
    check(A.effects.isBullet(cancelled,false,true)and A.effects.isBullet(nativeCancel,false,true)
        and not A.effects.isBullet(sourceBeam,false,true) and not A.effects.isBullet(nightBeam,false,true),
        '黑白化保留子弹自己的消弹，春雪及永夜拉伸光束排除')
    local order={};for _,o in ipairs(objects)do if not o.hide then order[#order+1]=o end end
    table.sort(order,function(x,y)return x.layer<y.layer end)
    for _,o in ipairs(order)do
        if o._affix_fence or o._affix_giant then o.class.render(o)
        elseif o==cancelled or o==nativeCancel then check((#stack>0)==black,'已退场子弹的消弹继续黑化')
        else check(#stack==0,'自机弹及激光不进入黑化目标')end
    end
    check(#rendered==4 and rendered[1].black==black,'大玉之灾与黑化可独立或同时生效')
    A.afterDraw()
    check(not a.hide and not b.hide and not c.hide and not e.hide,'绘制结束立即还原hide')
    check(a.img=='needle' and a.a==1 and a.b==2 and a.rect and a.rot==35 and a.hscale==.2 and a.vscale==.3,'图片绑定、判定形状与缩放完全不动')
    check(b.a==3 and b.b==4 and c.a==5 and c.b==6 and e.a==7 and e.b==8,'各移植后端判定不变')
    check(#stack==0 and posts==(black and 1 or 0),'同层替身与相邻消弹只合成一次')
    if black then check(tints[1]==(tint=='white_bullets' and 1 or 0),'黑白化使用对应颜色，轮廓与透明度共用')end
    for _,proxy in pairs(A.effects.giants)do check(proxy.hide and #proxy.bullets==0,'绘制后替身不残留引用')end
end
-- 通用消弹容器可同时包含普通弹和激光碎片，不能把整个容器一起染黑。
local f=assert(io.open('THlib/bullet/bullet.lua','rb'));local code=f:read('*a');f:close()
local first=assert(code:find('BulletBreak_Table = Class',1,true))
local last=assert(code:find('\nInclude(',first,true))
assert(loadstring(code:sub(first,last-1)))()
for _,tint in ipairs({'black_bullets','white_bullets'})do
for _,o in ipairs(objects)do o.deleted=true end
phase({tint});objects={};used={};posts=0;BulletBreak_Table.bulletbreak={}
local blackDraws,normalDraws=0,0
Render=function()
    if #stack>0 then blackDraws=blackDraws+1 else normalDraws=normalDraws+1 end
end
BulletBreak_Table:New(0,0,2,{group=GROUP.ENEMY_BULLET})
BulletBreak_Table:New(0,0,2,{group=GROUP.LASER,IsLaser=true})
local container={group=GROUP.GHOST,layer=LAYER.ENEMY_BULLET-50,class=BulletBreak_Table}
objects[#objects+1]=container
A.beforeDraw();local ordered={};for _,o in ipairs(objects)do ordered[#ordered+1]=o end
table.sort(ordered,function(a,b)return a.layer<b.layer end)
for _,o in ipairs(ordered)do o.class.render(o)end
A.afterDraw()
check(blackDraws==1 and normalDraws==1,'通用消弹批次只染色普通弹，激光消散保留原色：'..tint)
end
-- 雪莲华独立消弹队列也沿用黑白化分层，不能遗漏白化标记或染到光束消散。
local f=assert(io.open('mod/GAME/th38/bullet_effects.lua','rb'));local text=f:read('*a');f:close()
local code=assert(text:match('function M.endBullet%b().-\nend'))
local env=setmetatable({M={},D={endLimit=100},count=0,free={},scales={},ensure=function()end},{__index=_G})
local chunk=assert(loadstring(code));setfenv(chunk,env);chunk()
for _,tint in ipairs({'black_bullets','white_bullets'})do
    phase({tint})
    for _,laser in ipairs({false,true})do
        local s={kind='bullet',dispel=1,c={time=10},x=0,y=0,color=2,dispelSize=1,scaleX=1,affixLaser=laser}
        env.M.endBullet(s)
        check(s.c.end_effects[1].black==not laser,'雪莲华普通弹消散随黑白化染色，光束保留原色')
    end
end
A.clear(run);check(not A.giant_bullets and not A.oil_leak and not A.white_bullets and not A.black_bullets and A.missCost==1,'切卡清理全部新增状态')
print('词条修订检查通过：'..n..'项')
]=]
assert(loadstring(setup..checks))()
