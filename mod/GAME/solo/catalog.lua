-- 单 Boss 战的顺序同时决定符卡练习索引，既有条目只在末尾追加。
local C={level=101,title='原创单 Boss 战',stageName='solo@SoloBoss',version=2}
C.fights={
    {key='tide',name='澜灯',title='深海 · 澜灯',music='TH08_NEW_1',phases={
        {id=920101,attack='swell',name='澜灯一非 · 层浪',normal=true,hp=420,seconds=27},
        {id=920102,attack='medusa',name='灯海「溯流的水母」',hp=800,seconds=40},
        {id=920103,attack='undertow',name='澜灯二非 · 离岸流',normal=true,hp=500,seconds=30},
        {id=920104,attack='whirlpool',name='暗潮「海眼双生」',hp=980,seconds=44},
        {id=920105,attack='moonsea',name='终潮「满月沉入鲸歌」',hp=1520,seconds=62},
    }},
    {key='orbit',name='星衡',title='星轨 · 星衡',music='TH08_NEW_2',phases={
        {id=920201,attack='pinwheel',name='星衡一非 · 旋臂',normal=true,hp=420,seconds=27},
        {id=920202,attack='binary',name='星轨「双星掩食」',hp=800,seconds=40},
        {id=920203,attack='comet',name='星衡二非 · 彗尾',normal=true,hp=500,seconds=30},
        {id=920204,attack='chart',name='星图「七曜连珠」',hp=980,seconds=44},
        {id=920205,attack='nova',name='星葬「超新星遗迹」',hp=1520,seconds=62},
    }},
    {key='ink',name='玄羽',title='黑白 · 玄羽',music='TH10_2',phases={
        {id=920301,attack='brush',name='玄羽一非 · 分墨',normal=true,hp=385,seconds=27},
        {id=920302,attack='crane',name='折纸「白鹤过隙」',hp=655,seconds=40},
        {id=920303,attack='stones',name='玄羽二非 · 落子',normal=true,hp=460,seconds=30},
        {id=920304,attack='reflection',name='镜界「倒影先行」',hp=795,seconds=44},
        {id=920305,attack='equinox',name='两仪「长夜与昼同飞」',hp=1200,seconds=62},
    }},
}
-- 取春雪篇六面主战 37056–37065 的顺序和时限。血量按项目机体设定。
local seconds={50,60,50,60,50,60,50,40,62,38}
-- 近中线的停留时间影响主炮命中率。按基础火力校准，耐久只看时钟。
local standard={420,760,475,865,530,960,580,1060,1370,1000000}
local life={
    autumn={530,910,610,1030,690,1170,750,1300,1650,1000000},
    winter={490,870,545,970,620,1100,665,1230,1550,1000000},
}
local nonspell={'一非','二非','三非','四非'}
local function longFight(key,base,name,title,music,list)
    local hp=life[key] or standard
    local fight={key=key,name=name,title=title..' · '..name,music=music,phases={}}
    for i,pair in ipairs(list) do
        local normal=i<=7 and i%2==1
        local label=normal and name..nonspell[(i+1)/2]..' · '..pair[2] or pair[2]
        fight.phases[i]={id=base+i,attack=pair[1],name=label,normal=normal,
            hp=hp[i],seconds=seconds[i],survival=i==10}
    end
    C.fights[#C.fights+1]=fight
end
longFight('spring',920400,'花织','春','TH07_1',{
    {'sprout','初绽'}, {'rosette','花信「五瓣寄春书」'},
    {'willow','垂柳'}, {'swallow','燕返「衔雨穿帘」'},
    {'pollen','授粉'}, {'vine','藤萝「双枝结绶」'},
    {'shower','细雨'}, {'silk','蝶梦「解茧之舞」'},
    {'bouquet','千枝「风中花束」'}, {'vernal','「春归万木，百花齐放」'},
})
longFight('summer',920500,'流萤','夏','TH09_5_1',{
    {'heat','热浪'}, {'firefly','萤火「星渡芦汀」'},
    {'drums','阵鼓'}, {'salute','花火「金冠垂柳」'},
    {'squall','骤雨'}, {'thunder','雷鸣「云隙折光」'},
    {'paperfan','团扇'}, {'procession','灯市「百盏游河」'},
    {'sunwheel','日轮「正午十二刻」'}, {'festival','「长夏夜空的万色焰火」'},
})
longFight('autumn',920600,'枫弦','秋','TH10_4',{
    {'breeze','金风'}, {'maple','枫狩「七叶回旋」'},
    {'harvest','稻穗'}, {'geese','雁字「一行写尽长空」'},
    {'strings','拨弦'}, {'moonbow','月弓「盈亏之间」'},
    {'whorl','旋风'}, {'fox','狐火「九尾引路」'},
    {'mill','丰穰「风车与麦田」'}, {'equinoxFall','「万山红遍，长空雁归」'},
})
longFight('winter',920700,'凌霜','冬','TH08_NEW_0',{
    {'sleet','霰粒'}, {'crystal','雪华「六出冰晶」'},
    {'northwind','朔风'}, {'icicle','冰柱「悬崖倒挂」'},
    {'whiteout','吹雪'}, {'prism','棱镜「极光分色」'},
    {'floe','浮冰'}, {'mirrorIce','冻湖「冰面反射」'},
    {'clock','寒钟「静止的十二刻」'}, {'solstice','「极夜尽头的第一缕光」'},
})
longFight('cloud',920800,'霁岚','云','TH08_NEW_3',{
    {'cirrus','卷云'}, {'whale','天鲸「浮游的群岛」'},
    {'isobar','等压线'}, {'rainshaft','雨脚「云隙垂帘」'},
    {'updraft','上升气流'}, {'halo','日晕「虹彩冰轮」'},
    {'crosswind','切变风'}, {'cumulus','积云「层峰迭起」'},
    {'cyclone','风眼「逆旋云墙」'}, {'skylight','「云开处，长鲸入海」'},
})
longFight('fantasy',920900,'迷迭','幻想','TH06_1',{
    {'parallax','视差'}, {'kaleidoscope','万华「碎镜生花」'},
    {'afterimage','残像'}, {'ribbon','梦结「无尽双环」'},
    {'displace','错位'}, {'gate','幻门「彼岸同归」'},
    {'iris','虹膜'}, {'rewind','回溯「梦中倒流的砂」'},
    {'facets','折光「十二面幻境」'}, {'awakening','「醒来之前的第七重梦」'},
})
longFight('fable',921000,'书铃','童话','TH06_0',{
    {'pages','翻页'}, {'carriage','巡游「南瓜马车」'},
    {'feather','羽毛笔'}, {'castle','城堡「阶梯通往月亮」'},
    {'chimes','钟摆'}, {'rose','蔷薇「沉睡的花园」'},
    {'rhyme','童谣'}, {'toys','发条「玩具兵行进曲」'},
    {'midnight','午夜「星星落在书页上」'}, {'epilogue','「故事从最后一页开始」'},
})
longFight('neon',921100,'弧光','霓虹','TH09_5_1',{
    {'soundcheck','试音'}, {'spectrum','声光「不眠城的十六拍」'},
    {'junction','交叉口'}, {'voxel','回路「悬空的立方城」'},
    {'glitch','失真'}, {'metro','电轨「环城末班车」'},
    {'spotlight','追光'}, {'arcade','街机「再投一枚硬币」'},
    {'pulse','超频「零点的心电图」'}, {'blackout','「直到最后一盏灯熄灭」'},
})
longFight('egypt',921200,'塞芮','埃及','TH10_2',{
    {'dunes','沙丘'}, {'scarab','日轮「推行太阳的圣甲虫」'},
    {'oars','双桨'}, {'scales','冥秤「羽毛与心的重量」'},
    {'ankh','生命之钥'}, {'pyramid','陵墓「九层黄金塔」'},
    {'cobra','眼镜蛇'}, {'belt','星图「猎户腰间的三颗星」'},
    {'crowns','王权「双冠与守门之蛇」'}, {'barque','「太阳船穿过冥河之夜」'},
})
longFight('candy',921300,'蜜露','糖果','TH06_0',{
    {'sprinkles','糖针'}, {'lollipop','彩糖「草莓旋风棒棒糖」'},
    {'soda','苏打汽水'}, {'jelly','软糖「蹦跳的果冻」'},
    {'wafer','夹心薄饼'}, {'taffy','拉糖「千丝万缕」'},
    {'wrapper','蝴蝶糖纸'}, {'icing','奶油「裱花师的齿轮」'},
    {'match','拼盘「七色糖果消消乐」'}, {'jar','「装不下的糖果罐」'},
})
longFight('aerie',921400,'云铎','天空之城','TH08_NEW_2',{
    {'belfry','迎风廊'}, {'skybridge','悬桥「往返云端的信使」'},
    {'shutters','百叶窗'}, {'roseglass','天钟「十二瓣琉璃彩窗」'},
    {'beacon','引航灯'}, {'flotilla','空港「乘风起航的白帆」'},
    {'waterfall','倒流瀑布'}, {'transit','天轨「三线交会站」'},
    {'inverted','倒悬「穹顶下的整座城」'}, {'daybreak','「钟声飞向黎明」'},
})
longFight('volcano',921500,'烬牙','火山','TH10_2',{
    {'cinders','余烬'}, {'vents','地火「三座呼吸的火山口」'},
    {'fault','地裂'}, {'obsidian','火山弹「黑曜石的雨季」'},
    {'thermal','热浪折射'}, {'magma','岩浆房「沸腾的熔岩湖」'},
    {'shockwave','冲击波'}, {'ashfall','灰降「白昼化为黑夜」'},
    {'caldera','破火山口「山巅崩落」'}, {'mantle','「地心仍在燃烧」'},
})
longFight('retro',921600,'比特','经典电子游戏','TH09_5_1',{
    {'dpad','方向键'}, {'paddles','弹珠「永不停歇的接球手」'},
    {'tailbyte','像素长蛇'}, {'lineclear','消行「最后一块拼图」'},
    {'raceway','弯道竞速'}, {'squadron','编队「八位机飞行中队」'},
    {'platforms','跳台'}, {'warp','迷宫「另一端的传送门」'},
    {'breakwall','连击「打碎彩色砖墙」'}, {'continueGame','「再来一局」'},
})
longFight('steam',921700,'铜鸣','蒸汽时代','TH09_5_1',{
    {'stoke','添煤'}, {'gears','传动「咬合的双生齿轮」'},
    {'pistons','往复活塞'}, {'pressure','锅炉「红线上的压力计」'},
    {'whistle','汽笛'}, {'governor','调速「离心飞锤」'},
    {'valves','阀门阵'}, {'loom','织机「经纬交错的工厂」'},
    {'express','铁道「穿过晚霞的蒸汽专列」'}, {'industry','「大机器时代的第一声长鸣」'},
})
longFight('voyage',921800,'星舵','航海','TH08_NEW_1',{
    {'wake','分浪'}, {'compass','测向「风玫瑰罗盘」'},
    {'broadside','舷炮'}, {'anchors','锚泊「沉入海底的双锚」'},
    {'pennants','信号旗'}, {'lighthouse','航标「灯塔划过浓雾」'},
    {'reefs','穿礁'}, {'sextant','逐星「六分仪与南天十字」'},
    {'monsoon','远洋「追赶地平线的季风」'}, {'homeport','「循着北极星回港」'},
})
longFight('park',921900,'绮游','游乐园','TH06_0',{
    {'tickets','彩券'}, {'ferris','观览「云端摩天轮」'},
    {'trampoline','弹簧床'}, {'carousel','巡游「旋转木马圆舞曲」'},
    {'hoops','套圈'}, {'coaster','飞车「垂直回环过山车」'},
    {'bumper','碰碰车'}, {'dropTower','失重「跳楼机倒数三秒」'},
    {'juggle','压轴「小丑的七球杂耍」'}, {'closing','「闭园前的最后一圈」'},
})
-- 单张长耐久，仍使用统一的计时、消弹和练习结算。
local river=dofile('mod/GAME/solo/river/score.lua')
C.fights[#C.fights+1]={
    key='river',name='江月',title='长符 · 春江花月夜',music='TH10_4',bodiless=true,
    phases={{id=922001,attack='river',name='「春江花月夜」',survival=true,
        seconds=1+river.duration/60,hp=1000000}},
}
C.byKey={}
for _,fight in ipairs(C.fights) do
    C.byKey[fight.key]=fight
    for _,phase in ipairs(fight.phases) do phase.key=fight.key end
end

return C
