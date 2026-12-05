-- 加载页编辑入口：底图、文案与样式分开维护。修改后重新启动游戏即可生效。
-- 坐标使用界面画布；横屏以960×540为基准，竖屏按文字实际行数居中排列。
return {
    background={file='THlib/UI/loading.png',landscapeScale=1,portraitScale=1},
    -- 缩放以等比铺满画布为1，大于1继续放大；不会把横屏底图拉伸成竖屏。
    title={text='东方Collection \n by Team Lunar Necro-Night',font='title',landscapeSize=3,portraitSize=2.2,lineHeight=20,
        color={255,255,255,255},shadow={color={220,200,55,55},x=1,y=-1}},
    description={text='本游戏纯属虚构，登场的人物，团体均已进入幻想；该游戏所用到的素材（音乐）的版权皆为该有的人（组织）所有。',
        font='title',landscapeSize=.75,portraitSize=.95,lineHeight=20,color={255,255,255,255}},
    credits={text='原作：上海爱丽丝幻乐团 吃药图书 雨夜枫雪制作组 \n 东方幕华祭制作组 东方祈华梦制作组 JynX 外之人',font='title',landscapeSize=1.5,portraitSize=1.2,
        lineHeight=20,color={255,180,255,255}},
    tips={'本游戏免费公开，素材来源于网络'},
    battleTip='正在准备战斗，请稍候。',
    tip={prefix='Tips : ',font='sc_menu',landscapeSize=1,portraitSize=.9,lineHeight=30,
        color={255,250,128,114},blinkBlue=50},
    status={text='少女折寿中',font='title',landscapeSize=1,portraitSize=1,lineHeight=20,
        color={255,255,227,132},dotFrames=20,maxDots=6},
    progress={format='%0.2f%% ( %d / %d )',font='title',landscapeSize=.8,portraitSize=.8,lineHeight=20,
        height=25,border=2,borderColor={255,255,255,255},backgroundColor={255,0,0,0},
        fillStart={180,255,0,0},fillEnd={180,100,255,100},
        textStart={255,0,255,100},textEnd={255,255,227,132}},
    panel={color={165,0,0,0}},
    landscape={titleY=350,descriptionY=285,creditsY=230,tipY=170,barY=62.5,statusY=25,
        panelTop=403,panelBottom=148,descriptionWidth=864,tipWidth=660,barWidth=660,margin=24},
    portrait={margin=24,centerY=.5,padding=24,titleGap=24,descriptionGap=24,
        creditsGap=42,tipGap=40,barGap=22},
}
