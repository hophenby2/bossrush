-- 按原作演员索引检查姓名，尤其不能把同一面的中Boss和关底Boss合并。
-- 原作Data/1.xna的演员图块：4=(0,400)橙，5=(400,400)爱丽丝，7=(400,700)莉莉。
local names={[2]='修普',[3]='伊吹萃香',[4]='橙',[5]='爱丽丝·玛格特罗依德',
    [6]='八云蓝',[7]='莉莉·怀特',[8]='西行寺幽幽子',[9]='八云紫'}
local spring=dofile('mod/GAME/th37/catalogue.lua');local count=0
for _,chapter in ipairs(spring.chapters)do for _,group in ipairs(chapter.bosses)do
    for _,card in ipairs(group.cards)do assert(card.actor==names[group.actor],card.id);count=count+1 end
end end
assert(spring.chapters[1].bosses[2].cards[1].actor=='修普')
assert(spring.chapters[2].bosses[1].cards[1].actor=='橙')
assert(spring.chapters[2].bosses[2].cards[1].actor=='橙')
assert(spring.chapters[3].bosses[1].cards[1].actor=='爱丽丝·玛格特罗依德')
assert(spring.chapters[4].bosses[1].cards[1].actor=='莉莉·怀特')
assert(spring.chapters[4].bosses[2].cards[1].actor=='八云蓝')
assert(spring.chapters[4].bosses[3].cards[1].actor=='莉莉·怀特')
assert(spring.chapters[7].bosses[1].cards[1].actor=='橙')
local night=dofile('mod/GAME/th39/catalogue.lua')
for i,name in ipairs({'莉格露·奈特巴格',"God's Toy",'因幡帝','因幡帝','上白泽慧音','铃仙·U·因幡',
    '蓬莱山辉夜','八意永琳','「修普诺斯」','「塔纳托斯」'})do assert(night.actors[i][1]==name)end
local snow=dofile('mod/GAME/th38/actors.lua')
assert(snow.profiles[snow.phases['L/stage4/bossA/4'][1]].name=='荼靡 结音 / 墨樱 初月')
assert(snow.profiles[snow.phases['L/stage4/bossA/4'][2]].name=='荼靡 结音 / 墨樱 初月')
local summer=dofile('mod/GAME/th40/phases.lua')
local found=0
for _,card in ipairs(summer.phases)do if card.boss=='Rakukun' then assert(card.boss_name=='桃雨洛薰');found=found+1 end end
assert(found>0)
print('PASS 春雪 '..count..' 张卡按演员署名，四面角色切换、永夜角色索引、雪莲华双Boss与夏夜祭姓名')

-- 共用左上角取实例或原作HUD的显示名，不依赖引擎实例继承自定义类字段。
local N=dofile('THlib/enemy/boss_names.lua')
IsValid=function(o)return o and o.live end
local function names(b)b.live=true;return table.concat(N.actor(b),'|')end
assert(names({theis_port_object=true,ui={name='Emitsu'},class={name='不能读取的类名'}})=='神光月绘光','祈华梦姓名图对应文字遗漏')
assert(names({name='博丽灵梦',ui={name='旧称'}})=='博丽灵梦','运行中角色名被旧HUD名覆盖')
assert(names({theis_port_object=true,name='  ',ui={name='Emitsu'}})=='神光月绘光','空白实例名遮住有效HUD名')
assert(names({name='',ui={name=''}})=='','无名Boss被补成占位名字')
assert(names({theis_port_object=true,ui={name='Emitsu'}})=='神光月绘光','内部角色键没有对应到姓名贴图')
assert(names({theis_port_object=true,ui={name='Egg'}})=='大型妖精','大型妖精错误显示内部键')
assert(names({theis_port_object=true,name='不能回退的注册名',ui={name=''}})=='','空姓名图被注册名覆盖')
assert(names({theis_port_object=true,ui_names={'Mokou','Keine'}})=='藤原妹红|上白泽慧音','多人姓名图的文字不正确')
assert(names({hide=true,name='隐藏流程主控'})=='','隐藏主控的备用名进入显示名单')
local master={theis_port_object=true,name='Mokou',ui_names={'Mokou','Keine'}}
master.slave_boss={{theis_port_object=true,live=true,master_boss=master,ui={name='Mokou'}},{theis_port_object=true,live=true,master_boss=master,ui={name='Keine'}}}
assert(names(master)=='藤原妹红|上白泽慧音','原作双人姓名图的文字被主控别名替代或重复显示')
master.hide=true
assert(names(master)=='藤原妹红|上白泽慧音','隐藏主控丢失可见身体的HUD姓名')
master.slave_boss[2].hide=true
assert(names(master)=='藤原妹红','隐藏身体仍进入名单')
_sc_pr_table={[39]={{sc_group={{boss={name='未经确认的注册名'},card={}}}}}}
assert(#N.entry({level=39,index=1})==0,'预告使用了不等于左上角的注册类名')
_sc_pr_table[39][1].sc_group[1].card.boss_names={'甲 / 乙','甲'}
assert(table.concat(N.entry({level=39,index=1}),'|')=='甲|乙','明确登记的多人预告未分行去重')
print('PASS 共用Boss姓名：原作HUD/实例名、双人覆盖名单、隐藏主控/身体及空名')
local invalid=setmetatable({},{__index=function(_,key)error('访问了已回收Boss的字段：'..key)end})
local valid=IsValid
IsValid=function(o)if o==invalid then return false end;return valid(o)end
assert(#N.actor(invalid)==0 and #N.actor(nil)==0,'已回收Boss仍进入姓名读取')
print('PASS 返回标题后失效Boss不再读取任何引擎字段')

-- 正式卡片从集中名单表预告；不需要创建Boss，空道中名单也不能被备用类名填上。
_sc_pr_table[29]={{sc_group={{boss={name='占位主控'},card={card_id=470}}}},
    {sc_group={{boss={name='道中占位'},card={card_id=3409}}}}}
assert(table.concat(N.entry({level=29,index=1}),'|')=='莉格露·奈特巴格','卡片预告没有提前读取集中名单')
assert(#N.entry({level=29,index=2})==0,'空名单被注册占位名字覆盖')
_sc_pr_table[32]={{sc_group={{card={card_id=4447}}}}}
assert(#N.entry({level=32,index=1})==3,'骚灵三姐妹预告名单不完整')
print('PASS 每卡名单表：预告早于对象创建，多Boss完整、空名单不补名')
local catalog=dofile('mod/boss_name_catalog.lua')
assert(catalog[35][37003][1]=='修普' and catalog[35][37013][1]=='橙'
    and catalog[35][37020][1]=='爱丽丝·玛格特罗依德' and catalog[35][37033][1]=='莉莉·怀特',
    '春雪修普/橙/爱丽丝/莉莉仍然错配')
for _,card in ipairs(spring.cards)do
    assert(catalog[35][card.id][1]==card.actor,'春雪实际Boss名与预告名单不一致：'..card.id)
end
assert(catalog[37][39010][1]=="God's Toy",'永夜二面姓名未使用原图文字')
assert(catalog[39][70201][1]=='神光月绘光' and catalog[39][70106][1]=='大型妖精','祈华梦预告名单仍使用内部键')
local file=assert(io.open('mod/GAME/ports/theis/EISlib/boss/boss_index.lua','rb'))
local source=file:read('*a');file:close()
local keys=assert(loadstring('return '..assert(source:match('local boss_name_index%s*=%s*(%b{})'))))()
local display=dofile('mod/GAME/ports/theis/boss_display_names.lua')
for _,key in ipairs(keys) do if key then assert(display.names[key],'原作姓名图遗漏：'..key) end end
print('PASS 姓名图索引完整，祈华梦真实显示名及春雪/永夜修订不会被重新导出覆盖')
