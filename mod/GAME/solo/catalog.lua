-- 单 Boss 战的顺序同时决定符卡练习索引，既有条目只在末尾追加。
local C={level=101,title='原创单 Boss 战',stageName='solo@SoloBoss',version=1}
C.fights={
    {key='tide',name='澜灯',title='深海 · 澜灯',music='TH08_NEW_1',phases={
        {id=920101,attack='swell',name='澜灯一非 · 层浪',normal=true,hp=420,seconds=27},
        {id=920102,attack='medusa',name='灯海「溯流的水母」',hp=1020,seconds=40},
        {id=920103,attack='undertow',name='澜灯二非 · 离岸流',normal=true,hp=560,seconds=30},
        {id=920104,attack='whirlpool',name='暗潮「海眼双生」',hp=1260,seconds=44},
        {id=920105,attack='moonsea',name='终潮「满月沉入鲸歌」',hp=2320,seconds=62},
    }},
    {key='orbit',name='星衡',title='星轨 · 星衡',music='TH08_NEW_2',phases={
        {id=920201,attack='pinwheel',name='星衡一非 · 旋臂',normal=true,hp=420,seconds=27},
        {id=920202,attack='binary',name='星轨「双星掩食」',hp=1020,seconds=40},
        {id=920203,attack='comet',name='星衡二非 · 彗尾',normal=true,hp=560,seconds=30},
        {id=920204,attack='chart',name='星图「七曜连珠」',hp=1260,seconds=44},
        {id=920205,attack='nova',name='星葬「超新星遗迹」',hp=2320,seconds=62},
    }},
    {key='ink',name='玄羽',title='黑白 · 玄羽',music='TH10_2',phases={
        {id=920301,attack='brush',name='玄羽一非 · 分墨',normal=true,hp=420,seconds=27},
        {id=920302,attack='crane',name='折纸「白鹤过隙」',hp=1020,seconds=40},
        {id=920303,attack='stones',name='玄羽二非 · 落子',normal=true,hp=560,seconds=30},
        {id=920304,attack='reflection',name='镜界「倒影先行」',hp=1260,seconds=44},
        {id=920305,attack='equinox',name='两仪「长夜与昼同飞」',hp=2320,seconds=62},
    }},
}
-- 取春雪篇六面主战 37056–37065 的顺序和时限。血量按项目机体设定。
local seconds={50,60,50,60,50,60,50,40,62,38}
local hp={420,950,540,1260,710,1600,910,1950,2780,1000000}
local nonspell={'一非','二非','三非','四非'}
local function season(key,base,name,title,music,list)
    local fight={key=key,name=name,title=title..' · '..name,music=music,phases={}}
    for i,pair in ipairs(list) do
        local normal=i<=7 and i%2==1
        local label=normal and name..nonspell[(i+1)/2]..' · '..pair[2] or pair[2]
        fight.phases[i]={id=base+i,attack=pair[1],name=label,normal=normal,
            hp=hp[i],seconds=seconds[i],survival=i==10}
    end
    C.fights[#C.fights+1]=fight
end
season('spring',920400,'花织','春','TH07_1',{
    {'sprout','初绽'}, {'rosette','花信「五瓣寄春书」'},
    {'willow','垂柳'}, {'swallow','燕返「衔雨穿帘」'},
    {'pollen','授粉'}, {'vine','藤萝「双枝结绶」'},
    {'shower','细雨'}, {'silk','蝶梦「解茧之舞」'},
    {'bouquet','千枝「风中花束」'}, {'vernal','「春归万木，百花齐放」'},
})
season('summer',920500,'流萤','夏','TH09_5_1',{
    {'heat','热浪'}, {'firefly','萤火「星渡芦汀」'},
    {'drums','阵鼓'}, {'salute','花火「金冠垂柳」'},
    {'squall','骤雨'}, {'thunder','雷鸣「云隙折光」'},
    {'paperfan','团扇'}, {'procession','灯市「百盏游河」'},
    {'sunwheel','日轮「正午十二刻」'}, {'festival','「长夏夜空的万色焰火」'},
})
season('autumn',920600,'枫弦','秋','TH10_4',{
    {'breeze','金风'}, {'maple','枫狩「七叶回旋」'},
    {'harvest','稻穗'}, {'geese','雁字「一行写尽长空」'},
    {'strings','拨弦'}, {'moonbow','月弓「盈亏之间」'},
    {'whorl','旋风'}, {'fox','狐火「九尾引路」'},
    {'mill','丰穰「风车与麦田」'}, {'equinoxFall','「万山红遍，长空雁归」'},
})
season('winter',920700,'凌霜','冬','TH08_NEW_0',{
    {'sleet','霰粒'}, {'crystal','雪华「六出冰晶」'},
    {'northwind','朔风'}, {'icicle','冰柱「悬崖倒挂」'},
    {'whiteout','吹雪'}, {'prism','棱镜「极光分色」'},
    {'floe','浮冰'}, {'mirrorIce','冻湖「冰面反射」'},
    {'clock','寒钟「静止的十二刻」'}, {'solstice','「极夜尽头的第一缕光」'},
})
C.byKey={}
for _,fight in ipairs(C.fights) do
    C.byKey[fight.key]=fight
    for _,phase in ipairs(fight.phases) do phase.key=fight.key end
end
return C
