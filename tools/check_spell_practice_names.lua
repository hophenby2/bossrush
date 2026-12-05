-- 执行正式选关列表构建和两套绘制入口，不创建Boss、不读写玩家存档。
object={}
Class=function(base)return setmetatable({},{__index=base})end
local function noop()end
local placeholder=setmetatable({},{__index=function(_,key)error('不应读取亡灵等内部宿主字段：'..key)end})
local function unit(id,title,fallback)
    return {CardName=title,sc_group={{boss=placeholder,card={card_id=id,is_sc=true,boss_names=fallback}}}}
end
_sc_pr_table={
    [29]={unit(3409,'道中占位',{'不应显示的备用名'})},
    [32]={unit(4447,'三姐妹合奏')},
    [35]={unit(37013,'二面关底'),unit(37020,'三面关底'),unit(37033,'四面关底')},
    [39]={unit(70201,'祈华梦二面'),unit(70304,'双人符卡')},
}
_editor_class={TH34={th07_motion_source={}}}
local expected={
    [3409]='',
    [4447]='(3) 露娜萨·普莉兹姆利巴&梅露兰·普莉兹姆利巴&莉莉卡·普莉兹姆利巴',
    [37013]='(1) 橙',[37020]='(1) 爱丽丝·玛格特罗依德',[37033]='(1) 莉莉·怀特',
    [70201]='(1) 神光月绘光',[70304]='(2) 藤原妹红&上白泽慧音',
}
KeyCodeToName=function()return {[1]='测试键'}end
dofile('THlib/UI/menus/scpr_menu.lua')
local m={}
sc_pr_menu.TweakCard(m,false,false)
m._spell=m.spells[#m.spells]
assert(#m._spell==7,'练习列表丢失条目')
local ordinals={}
for _,row in ipairs(m._spell)do
    local card=_sc_pr_table[row[4]][row[1]].sc_group[1].card
    local text=row.boss_name_count>0 and '('..row.boss_name_count..') '..row.boss_name_text or ''
    assert(text==expected[card.card_id],'按卡号解析的选关姓名错误：'..card.card_id..' / '..text)
    ordinals[card.card_id]=row[2]
end
local captured
ui={menu={sc_pr_width=800,sc_pr_margin=8,sc_pr_line_height=24},DrawBack=noop,RenderText=noop,
    DrawMenuTTF=function(_,text,_,_,_,_,_,align)if align=='right'then captured=text end end}
-- 本专项只检查姓名来源，省略字体长度裁剪和GPU绘制。
sp={string=function(text)assert(type(text)=='string');return {GetLength=function()return 0 end}end}
screen={width=960,height=540}
lstg={var={player_name='reimu_player'}}
setting={keys={special=1}}
boss={card={GetCardNums=function()return 0 end}};_sc_table={}
menu={RenderExit=noop}
sin=function(x)return math.sin(math.rad(x))end
Color=function(...)return {...}end
SetViewMode,OriginalSetImageState,SetImageState,RenderRect,Render4V=noop,noop,noop,noop,noop
m.alpha,m.tri_alpha,m.tri_alpha2,m.tri=1,1,1,{1,1}
m.timer,m.ani,m.x,m.y,m._pos,m.diffpos,m.cur_nums=120,0,480,270,1,1,#m._spell
m.ox=0
m.cardinfo,m.set_index={}, {0,0}
m.difficulty=setmetatable({'测试作品'},{__index=function()return '测试作品'end})
sc_pr_menu.Scroll.draw=function(_,columns)captured=columns[2][1]end
for _,platform in ipairs({'Windows','Android横屏','Android竖屏'})do
    AndroidPlatform=platform~='Windows' and {} or nil
    AndroidPortrait=platform=='Android竖屏' and {enabled=function()return true end,rendering=true,place=noop} or nil
    captured=nil;sc_pr_menu.render(m)
    assert(captured,'未进入姓名列绘制')
    for i,row in ipairs(m._spell)do
        local card=_sc_pr_table[row[4]][row[1]].sc_group[1].card
        assert(captured[i]==expected[card.card_id],platform..'实际提交了错误姓名：'..card.card_id)
        assert(row[2]==ordinals[card.card_id],'姓名修正改变练习显示序号')
    end
end
sc_pr_menu.TweakCard(m,true,false)
assert(#m.spells[#m.spells]==7,'符卡筛选后丢失条目或姓名缓存')
print('PASS 符卡选关：统一卡号名单、空名、多Boss、春雪/祈华梦、横屏/竖屏及列表重建')
