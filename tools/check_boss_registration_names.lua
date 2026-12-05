-- 正式Define/DefineGroup和Card.add：姓名绑定不能改变共用类、卡号及连续攻击关系。
local function read(path)local f=assert(io.open(path,'rb'));local text=f:read('*a');f:close();return text end
local N=dofile('THlib/enemy/boss_names.lua')
object={};boss={}
Class=function(base,fields)
    local result={};for k,v in pairs(base or {})do result[k]=v end
    for k,v in pairs(fields or {})do result[k]=v end
    return result
end
_editor_boss,_sc_table,_sc_pr_table={},{},{}
scoredata={UnlockSC={}};spell_card_data={};player_list={{'灵梦','reimu_player','Reimu'}}
task={};int=math.floor
boss.init=function(o,_,_,cards,_,_,name) o.name,o.received_cards=name,cards end
local source=read('THlib/enemy/boss.lua')
local first=assert(source:find('function boss.Define(',1,true))
local last=assert(source:find('---@param name string',first,true))
assert(loadstring('local boss_names=...\n'..source:sub(first,last-1)))(N)
dofile('THlib/enemy/boss_card.lua')
local function card(level,id,band)
    local c=boss.card.New('',1,1,10,100)
    c.phase_name='测试阶段';c.phase_source={chapter='2',kind='boss'}
    boss.card.add({{c,band}},level,'测试阶段',id)
    assert(c.card_id==id and c.source_card_id==id and c.hp==100,'姓名绑定修改了卡号或血量')
    return c
end
local function instance(class,cards)
    local o={class=class};class.init(o,cards);return o
end
boss.Define('springa','错误的注册名','bgm',nil,{0,70},nil,'img_void',35)
local spring=_editor_boss.springa35
local chen=card(35,37013,'springa')
assert(spring.name=='橙' and instance(spring,{chen}).name=='橙','单一角色注册/初始化仍保留错误名称')

boss.Define('shareda','亡灵','bgm',nil,{0,70},nil,'img_void',32)
local shared=_editor_boss.shareda32
local road=card(32,3405,'shareda')
assert(shared.name=='' and instance(shared,{road}).name=='','空名单宿主仍显示亡灵')
local alice=card(32,4430,'shareda')
assert(shared.name=='爱丽丝·玛格特洛依德','单角色类没有按登记表命名')
local other=card(32,4465,'shareda')
local prism=card(32,4447,'shareda')
assert(shared.name=='' and _editor_boss.shareda32==shared,'多角色共用类被改成某一位Boss或被替换')
assert(instance(shared,{alice}).name=='爱丽丝·玛格特洛依德','共用类的爱丽丝串名')
assert(instance(shared,{other}).name=='橙','共用类的橙串名')
assert(instance(shared,{road,alice}).name=='','道中开场错误读取后面的Boss名')
assert(instance(shared,{{},alice}).name=='爱丽丝·玛格特洛依德','入场卡覆盖了第一张实际攻击的姓名')
assert(instance(shared,{prism}).name=='露娜萨·普莉兹姆利巴&梅露兰·普莉兹姆利巴&莉莉卡·普莉兹姆利巴','合奏卡注册名单不完整')
for _,unit in ipairs(_sc_pr_table[32])do assert(unit.sc_group[1].boss==shared,'拆分类改变了连续攻击宿主')end
for _,unit in ipairs(_sc_table)do
    if unit.card.card_id~=37013 then assert(unit.boss==shared,'全局注册索引改变了宿主')end
end

boss.DefineGroup({{id='a',name='错误组名',x=0,y=70,img='img_void'}},'g','bgm',nil,nil,35)
local grouped=_editor_boss.ga35;local nextCard=card(35,37020,'ga')
assert(grouped.name=='爱丽丝·玛格特罗依德' and instance(grouped,{nextCard}).name==grouped.name,'分组注册初始化没有使用卡号名单')
boss.Define('legacya','历史角色','bgm',nil,{0,70},nil,'img_void',10)
assert(instance(_editor_boss.legacya10,{}).name=='历史角色','未纳入当前名单的历史类受影响')
print('PASS Boss注册与初始化按卡号取名：单角色、共用类、空名、三姐妹、入场卡及类/卡号稳定')
