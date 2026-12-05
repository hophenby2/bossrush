-- 原作Familiar.cs/StageManager.cs：半伤转给主人、独立标记和LikeEnemy字符串。
-- 执行正式Damage/碰撞/HP换算及原作机体桥接，不读写玩家存档。
local function read(path)local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
local source=read('tools/check_stage.lua')
arg={'th39-familiar-damage'}
assert(loadstring(source:sub(1,assert(source:find('if path == "--all" then',1,true))-1)))()
local checks=0
local function check(v,label)assert(v,label);checks=checks+1 end
local function near(a,b,label)check(math.abs(a-b)<1e-7*math.max(1,math.abs(b)),label..': '..a..' / '..b)end
local function method(path,name)
    local text=read(path)
    return assert(text:match('('..name..'%b()%s*.-)\r?\nend'))..'\nend'
end
local function init(o,hp)
    o.hp,o.maxhp,o.spell_damage=hp,hp,0
    o.dmg_factor,o.DMG_factor,o.astral_dmg_factor=1,1,1
    o.group,o.colli,o.x,o.y=GROUP.ENEMY,true,0,100
    o.a,o.b=20,30
end
enemybase={init=init,take_damage=function()end}
enemy=Class(enemybase)
assert(loadstring(method('THlib/enemy/enemy.lua','function enemy:take_damage')))()
assert(loadstring(method('THlib/enemy/enemy.lua','function enemybase:colli')))()
boss=Class(enemybase)
assert(loadstring(method('THlib/enemy/boss.lua','function boss:take_damage')))()
local text=read('THlib/enemy/enemy.lua')
assert(loadstring(text:sub(assert(text:find('function GetDamageHandler',1,true)),assert(text:find('\nenemy = Class',1,true))-1)))()
local Boss=Class(boss,{init=function(o,hp)init(o,hp);o.IsBoss,o.is_combat=true,true end})
local Enemy=Class(enemy,{init=init})
SequenceResources=nil;NativePlayers=nil;GameDrops=nil
RogueAffixes={hpRate=1,damageRate=function(o)
    if o._affix_damage_scaled then return 1 end
    return o.IsBoss and RogueAffixes.bossRate or 1
end,bossRate=1}
function RogueAffixes.invulnerable(o)return RogueAffixes.damageRate(o)==0 end
lstg.var={score=0};lstg.tmpvar={}
local R=dofile('mod/GAME/th39/runtime.lua')
R.sound=function()end
local H=dofile('THlib/rogue_hp.lua')
local calibration=dofile('mod/rogue_ttk_hp.lua')
local function familiar(host,config)
    local c=R.controller(host,'243',false,{[1]=config})
    local s={controller=c,pattern=c.pattern,fx=481,fy=400,type=148}
    local o=New(R.classes.familiar,s,1,config);o.colli=true
    o.native_actor_collision.noDamage=false
    return o
end
local function mode(kind)
    lstg.var.__hp_scale_version=kind~='practice'and H.VERSION or nil
    local run={source_hp=true,source_damage=calibration.damageUnits[37],source_boss_damage=calibration.bossDamageUnits[37],enhanced=kind=='enhanced'}
    lstg.var.rogue_run=run;H.init(run);RogueAffixes.hpRate=1;RogueAffixes.bossRate=1
    if kind=='enhanced'then for i=1,8 do H.enter(i)end;RogueAffixes.hpRate=1.2 end
end
for _,kind in ipairs({'practice','disabled','enhanced'})do
    mode(kind)
    local host=New(Boss,1000000);local f=familiar(host,{15,99900,55,'false','true'})
    local rate=kind=='practice'and 1 or calibration.damageUnits[37]/H.targetFactor(f)
    local before=f.hp;Damage(f,40)
    near(before-f.hp,40*rate,kind..'使魔自身承伤')
    near(1000000-host.hp,20*rate,kind..'半伤转伤且伤害单位/阶段倍率只计算一次')
    -- 宿主普通弹从正式碰撞入口携带火力强化，不能再追加一次转伤。
    GameDrops={damage=function(amount)return amount*3 end}
    local shot={dmg=8,killflag=true,mute=true}
    before=host.hp;f.class.colli(f,shot)
    near(before-host.hp,12*rate,kind..'碰撞火力只计一次')
    check(shot.dmg==8 and shot.killerenemy==f,'转伤不改原始弹伤与命中归属')
    shot._drop_bomb=true;before=host.hp;f.class.colli(f,shot)
    near(host.hp,before,'宿主Bomb碰撞不叠加使魔转伤');GameDrops=nil
    before=host.hp;f.hp=1;Damage(f,40)
    near(before-host.hp,20*rate,'击破使魔的溢出伤害仍按完整输入的一半转交')
    local independent=familiar(host,{15,1000,0,' true ','true'})
    before=host.hp;Damage(independent,40);near(host.hp,before,'独立使魔不能转伤')
    local protected=familiar(host,{15,1000});protected.protect=true
    before=host.hp;Damage(protected,40);near(host.hp,before,'使魔受保护时不转伤')
    local masked=familiar(host,{15,1000});masked.native_actor_collision.noDamage=true
    before=host.hp;Damage(masked,40)
    near(masked.hp,1000,'出生保护或中心被遮罩时不受直接伤害')
    near(host.hp,before,'不可受弹时也不能转伤')
    host.dmg_factor=0;before=host.hp;Damage(f,40);near(host.hp,before,'本体无敌时仍不可受伤')
    host.dmg_factor=1;RogueAffixes.bossRate=0
    Damage(f,40);near(host.hp,before,'不死Boss仍不受转伤')
    RogueAffixes.bossRate=.5;Damage(f,40)
    near(before-host.hp,10*rate,'不死半伤科技只应用一次')
    RogueAffixes.bossRate=1
    local road=New(Enemy,10000);local minion=familiar(road,{15,10000})
    local hp=road.hp;Damage(minion,40);near(hp-road.hp,20*rate,'道中使魔也向原主人转伤')
    road._live=false;hp=minion.hp;Damage(minion,40)
    near(hp-minion.hp,40*rate,'原主人退役后使魔仍正常承伤')
end
mode('practice')
for _,value in ipairs({true,'true',' true '})do check(R.familiarFlag({value},1),'布尔/字符串真值解析')end
for _,value in ipairs({false,'false',' false ','TRUE',1})do check(not R.familiarFlag({value},1),'不能将字符串false或数字当作真值')end
check(not R.familiarFlag({},1),'缺省配置为false')
-- 使用真实C#桥接，核对原机体调用的transfer参数、Master和同一帧共用伤害上限。
local B=assert(loadfile('mod/GAME/ports/mhj/native_players/bridge.lua'))(37,R)
local function upvalue(fn,key)
    for i=1,100 do local name,value=debug.getupvalue(fn,i);if not name then break end;if name==key then return value end end
end
local update=assert(upvalue(B.frame,'updateTargets'))
local actors={}
object.EnemyNontjtDo=function(fn)for _,o in ipairs(actors)do if IsValid(o)then fn(o)end end end
Dist=function(a,b)return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)end
player={_live=true,x=0,y=-176,timer=1};B.player=player;B.lantern={BossDamageLimit=22}
local host=New(Boss,10000);local f=familiar(host,{15,1000,0,'false','true'})
local second=familiar(host,{15,1000})
actors={host,f,second};update(player)
local list=B.CS.env.FamiliarManager.Instance.Familiars
local first,other=list[0],list[1]
check(first.object==f and first.LikeEnemy and not first.Independent,'LikeEnemy与Independent按导出字符串解析')
check(first.Master.object==host,'原机体使魔Master指向真实原主人')
f.native_actor_collision.noDamage=true
check(first:IsInWudi() and not first:IsTarget(),'原机体追踪与受弹过滤都遵守使魔独立无敌状态')
f.native_actor_collision.noDamage=false
check(not first:IsInWudi() and first:IsTarget(),'无敌解除后恢复原机体追踪目标')
first:DecreasingHp(20,true,true);near(host.hp,9990,'原机体普通弹半伤转交')
other:DecreasingHp(40,true,true);near(host.hp,9978,'多个使魔共享同一帧22点上限')
first.Master:DecreasingHp(40,true,false);near(host.hp,9978,'直击本体也共享同一上限')
player.timer=2;local before=host.hp
first:DecreasingHp(20,true,false);near(host.hp,before,'尊重原作激光显式禁止自动转伤')
first.Master:DecreasingHp(10,true,true);near(before-host.hp,10,'激光显式转给主人只计算一次')
-- 副身体的使魔与本体同样使用同一张卡的22点受伤额度。
local proxyBase=Class(enemy,{take_damage=function(o,amount)boss.take_damage(o.owner,amount)end})
local Proxy=Class(proxyBase,{init=function(o,owner)init(o,1000000);o.IsBoss,o.is_combat,o.owner=true,true,owner end})
host.mhj3_card={};local proxy=New(Proxy,host);local proxyFamiliar=familiar(proxy,{15,1000})
actors={host,f,proxy,proxyFamiliar};player.timer=3;update(player);before=host.hp
first:DecreasingHp(20,true,true)
list[1]:DecreasingHp(40,true,true)
near(before-host.hp,22,'副身体使魔与本体使魔共享受伤上限')
player.timer=4;f.mhj.familiarConfig[4]='true';update(player);before=host.hp
check(first.Independent,'配置更新后Independent也更新')
first:DecreasingHp(20,true,true);near(host.hp,before,'原作机体也不能通过独立使魔转伤')
-- 道中主人为Enemy时，原作激光会禁止自动转伤，再独立向Master传递半伤。
local road=New(Enemy,10000);local child=familiar(road,{15,1000})
actors={road,child};update(player);local w=list[0]
check(B.CS.is(w.Master,'Enemy'),'暴露Master原始类型供原作激光分支判断')
before=road.hp;w:DecreasingHp(20,true,false);w.Master:DecreasingHp(10,true,true)
near(before-road.hp,10,'道中激光手动转伤没有重复自动转伤')
-- CrazyStorm自机效果也进入同一受伤链，不漏掉绕过DecreasingHp的弹幕武器。
actors={host,second};player.timer=5;update(player);before=host.hp
local hp=second.hp;local shot=New(object)
local fx={shoot=B.CS.List({[0]=0,[1]=0,[2]=20})}
R.playerWeaponHit(shot,{controller={friendly=fx},pattern={},type=52,fx=481,fy=400,
    layerid=0,parentid=0,alpha=100,wscale=1000,hscale=1000,head=90})
near(hp-second.hp,20,'原作CrazyStorm武器对使魔承伤')
near(before-host.hp,10,'原作CrazyStorm武器也向本体传半伤')
-- 旧原作机体对象仍被桥接引用时，宿主新自机不能继承旧灯笼的每帧上限。
mode('disabled');player={_live=true,x=0,y=-176,timer=4}
local nextHost=New(Boss,1000000);local nextFamiliar=familiar(nextHost,{15,99900})
Damage(nextFamiliar,40)
near(1000000-nextHost.hp,20*calibration.damageUnits[37],'练习切随机模式不会残留灯笼上限或重复换算')
print('PASS 永夜使魔转伤、字符串配置、原作激光与共用上限、宿主强化/不死/跨模式：'..checks..'项')
