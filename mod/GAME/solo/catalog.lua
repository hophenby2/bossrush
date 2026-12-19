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
C.byKey={}
for _,fight in ipairs(C.fights) do
    C.byKey[fight.key]=fight
    for _,phase in ipairs(fight.phases) do phase.key=fight.key end
end
return C
