-- 按原作演员索引检查姓名，尤其不能把同一面的中Boss和关底Boss合并。
local names={[2]='橙',[3]='伊吹萃香',[4]='爱丽丝·玛格特罗依德',[5]='莉莉·怀特',
    [6]='八云蓝',[7]='修普',[8]='西行寺幽幽子',[9]='八云紫'}
local spring=dofile('mod/GAME/th37/catalogue.lua');local count=0
for _,chapter in ipairs(spring.chapters)do for _,group in ipairs(chapter.bosses)do
    for _,card in ipairs(group.cards)do assert(card.actor==names[group.actor],card.id);count=count+1 end
end end
assert(spring.chapters[4].bosses[1].cards[1].actor=='修普')
assert(spring.chapters[4].bosses[2].cards[1].actor=='八云蓝')
assert(spring.chapters[4].bosses[3].cards[1].actor=='修普')
local night=dofile('mod/GAME/th39/catalogue.lua')
for i,name in ipairs({'莉格露·奈特巴格','廷达','？？？','因幡帝','上白泽慧音','铃仙·优昙华院·因幡',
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
local function names(b)return table.concat(N.actor(b),'|')end
assert(names({ui={name='Emitsu'},class={name='不能读取的类名'}})=='Emitsu','祈华梦ui.name遗漏')
assert(names({name='博丽灵梦',ui={name='旧称'}})=='博丽灵梦','运行中角色名被旧HUD名覆盖')
assert(names({name='  ',ui={name='Emitsu'}})=='Emitsu','空白实例名遮住有效HUD名')
assert(names({name='',ui={name=''}})=='','无名Boss被补成占位名字')
assert(names({hide=true,name='隐藏流程主控'})=='','隐藏主控的备用名进入显示名单')
local master={name='Mokou',ui_names={'Mokou','Keine'}}
master.slave_boss={{live=true,master_boss=master,ui={name='Mokou'}},{live=true,master_boss=master,ui={name='Keine'}}}
assert(names(master)=='Mokou|Keine','原作双人名单被主控别名替代或重复显示')
master.hide=true
assert(names(master)=='Mokou|Keine','隐藏主控丢失可见身体的HUD姓名')
master.slave_boss[2].hide=true
assert(names(master)=='Mokou','隐藏身体仍进入名单')
_sc_pr_table={[39]={{sc_group={{boss={name='未经确认的注册名'},card={}}}}}}
assert(#N.entry({level=39,index=1})==0,'预告使用了不等于左上角的注册类名')
_sc_pr_table[39][1].sc_group[1].card.boss_names={'甲 / 乙','甲'}
assert(table.concat(N.entry({level=39,index=1}),'|')=='甲|乙','明确登记的多人预告未分行去重')
print('PASS 共用Boss姓名：原作HUD/实例名、双人覆盖名单、隐藏主控/身体及空名')
