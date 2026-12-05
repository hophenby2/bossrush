-- 名称单行自适应、原生组件交接、持续倒计时与共享字号/完整画布。
screen={width=960,height=540};lstg={world={scrl=288,scrr=672,scrb=18,scrt=522},viewmode='world'}
local portrait,scale=false,.48
local glyphs,headers=0,0
SetViewMode=function(mode)lstg.viewmode=mode end
SetRenderRect=function()end
GetImageScale=function()return scale end;SetImageScale=function(value)scale=value end
CalcTextSize=function(font,text)return #text*7 end
Color=function(...)return {...}end
boss={sc_name={renderLabel=function(name,p)assert(scale==1,'标题继承了弹幕绘制倍率');glyphs=glyphs+1 end}}
AndroidPortrait={enabled=function()return portrait end,cardHeader=function(slot)
 local w=lstg.world
 return {right=w.scrr-12,nameRight=w.scrr-96,nameWidth=w.scrr-w.scrl-108,y=w.scrt-68-((slot or 1)-1)*26}
end}
RogueBossHUD={updateHeaders=function()end,renderHeaders=function(run,rows,settled)
 headers=headers+1
 if settled then assert(#rows==#run.card_title.names,'落位名称丢失')end
end}
local T=dofile('mod/rogue_titles.lua')
local Tags=dofile('mod/rogue_tag_le04.lua')
local function near(a,b)assert(math.abs(a-b)<1e-8)end
for _,p in ipairs({false,true})do
 portrait=p
 screen.width,screen.height=p and 540 or 960,p and 960 or 540
 lstg.world.scrl,lstg.world.scrr=p and 45 or 288,p and 495 or 672
 lstg.world.scrt=p and 820 or 522
 for _,dual in ipairs({false,true})do
  local run={}
  T.announce(run,{title=string.rep('长符卡名',12)},dual and {title='第二张非符'} or nil)
  run.card_title.age=6
  local rows=T.nameLayout(run)
  assert(#rows==(dual and 2 or 1) and not rows[1].text:find('\n'),'名称被换行')
  local width=T.textWidth(rows[1].text,'sc_menu')
  near(rows[1].x-width*rows[1].size/2,screen.width/2)
  assert(width*rows[1].size<=screen.width-48+1e-8,'中央名称超出画布')
  glyphs=0;T.render(run);assert(glyphs==#rows and scale==.48 and lstg.viewmode=='world')
  run.card_title.age=T.NAME_DURATION
  rows=T.nameLayout(run)
  near(rows[1].x,T.headerLayout(1).nameRight);near(rows[1].y,T.headerLayout(1).y)
  glyphs=0;T.render(run);assert(glyphs==0,'落位后仍由覆盖层画卡名')
  run.stage_banner={};local before=headers
  T.render(run);assert(headers==before+1,'中央阶段提示遮住了原生倒计时')
 end
 local p=T.flightLayout('×1.20',6,130,160,1,nil,.85)
 near(p.size,.85);near(p.x-T.textWidth(p.text,'sc_menu')*p.size/2,screen.width/2);near(p.y,screen.height/2)
end
-- 阶段提示与词条同时开始，卡名预告同时渐显；移动与倍率等待Boss入场。
local announcements=0
GameHPScale={announceTitle=function()announcements=announcements+1 end}
for _,p in ipairs({false,true})do
 portrait=p;screen.width,screen.height=p and 540 or 960,p and 960 or 540
 lstg.world.scrl,lstg.world.scrr=p and 45 or 288,p and 495 or 672
 lstg.world.scrt=p and 820 or 522
 for count=1,4 do
  local run={affixes={rows={}}}
  for i=1,count do run.affixes.rows[i]='tag'end
  T.preview(run,{title='精神之海'})
  local a=run.card_title;local previous=announcements
  run.stage_banner={text='Stage 1',stage=1,age=0}
  for frame=1,T.NAME_IN do T.frame(run) end
  local preview=T.nameLayout(run)
  assert(preview and preview[1].alpha==255 and a.age==0,'阶段报幕遮住卡名预告或推进了飞行')
  run.stage_banner=nil
  for frame=1,307-(4-count)*40 do T.frame(run)end
  assert(a.age==0 and a.reveal_age>6 and announcements==previous,'词条期间提前推进了移动或倍率')
  local rows=T.nameLayout(run);local y=rows[1].y
  assert(rows[1].alpha==255 and y>screen.height/2,'卡名没有在词条上方预告')
  local placement=T.presentationLayout(count)
  assert(y-11*rows[1].size>placement.tagTop,'预告卡名遮住了词条')
  local stage=T.stageLayout{text='Final Spell !',stage=6,age=18,preview_rows=count}
  assert(stage.y-11*stage.size>y+11*rows[1].size,'阶段报幕遮住卡名')
  assert(placement.tagY<screen.height/2 and placement.tagBottom>=placement.bottom-1e-8,'词条没有下移或越过下沿')
  assert(stage.y+11*stage.size<=placement.top+1e-8,'阶段报幕越过上沿')
  local tagRows=Tags.layout({age=162,rows=run.affixes.rows},{tag={text='精神萎靡',kind='negative'}},{negative={255,225,90}})
  near(tagRows[1].y+25*tagRows[1].scale,placement.tagTop)
  for i=2,#tagRows do assert(tagRows[i].y+25*tagRows[i].scale<=tagRows[i-1].y-25*tagRows[i-1].scale+1e-8,'词条行互相重叠')end
  T.announce(run,{title='精神之海'})
  assert(run.card_title==a and not a.preview and a.age==0 and announcements==previous+1,'入场重新创建卡名或漏掉倍率报幕')
  rows=T.nameLayout(run);near(rows[1].y,y)
  run.stage_banner={};T.frame(run);assert(a.age==0,'阶段提示期间提前飞走')
  run.stage_banner=nil
  for i=1,T.NAME_IN+T.NAME_HOLD do T.frame(run)end
  rows=T.nameLayout(run);near(rows[1].y,y)
  T.frame(run);rows=T.nameLayout(run);assert(rows[1].y~=y,'原定时点未开始飞行')
  for i=a.age+1,T.NAME_DURATION do T.frame(run)end
  rows=T.nameLayout(run);near(rows[1].x,T.headerLayout(1).nameRight);near(rows[1].y,T.headerLayout(1).y)
 end
end
-- 矮横屏与短竖屏也要容纳四行词条和两层报幕，不靠重叠来挤空间。
for _,size in ipairs({{960,432},{540,720}})do
 screen.width,screen.height=size[1],size[2]
 lstg.world.scrb,lstg.world.scrt=24,size[2]-36
 for count=1,4 do
  local p=T.presentationLayout(count)
  assert(p.tagBottom>=p.bottom-1e-8 and p.stageY+11*p.stageSize<=p.top+1e-8,'短画布没有自适应缩放')
  assert(p.nameY-11*p.nameSize>p.tagTop and p.stageY-11*p.stageSize>p.nameY+11*p.nameSize,'短画布叠字')
 end
end
print('PASS：横竖屏/长名单行适配、阶段/卡名/词条无重叠、预告与飞行时点、原生交接及倍率画布。')

-- 多Boss预告在创建身体之前已有完整名单，同一横排一起飞向左上角的逐行名单。
_sc_pr_table={[36]={{sc_group={{card={boss_names={'甲Boss','乙Boss'}},boss={name='隐藏主控'}}}}}}
for _,p in ipairs({false,true}) do
 portrait=p;screen.width,screen.height=p and 540 or 960,p and 960 or 540
 lstg.world.scrl,lstg.world.scrr=p and 45 or 288,p and 495 or 672
 lstg.world.scrt=p and 820 or 522
 local run={affixes={rows={'a','b','c','d'}}}
 T.preview(run,{level=36,index=1,title='双子符卡'})
 local a=run.card_title;a.reveal_age=6
 local names=T.bossLayout(run);local card=T.nameLayout(run)[1];local layout=T.presentationLayout(4)
 assert(#names==2 and names[1].y==names[2].y and names[1].x<names[2].x,'Boss预告没有横向排列')
 assert(names[1].y-11*names[1].size>card.y+11*card.size,'Boss名压住卡名')
 assert(layout.stageY-11*layout.stageSize>names[1].y+11*names[1].size,'Stage报幕压住Boss名')
 T.announce(run,{level=36,index=1,title='双子符卡'})
 a.age=T.NAME_DURATION;names=T.bossLayout(run)
 local naming=dofile('THlib/enemy/boss_names.lua')
 for i,row in ipairs(names) do
  local target=naming.header(i)
  near(row.x-T.textWidth(row.text,'boss_name')*row.size,target.x)
  near(row.y,target.y-10*target.size)
 end
 assert(names[1].y>names[2].y,'落位后多Boss名单没有竖排')
end
print('PASS 多Boss横排提前报幕、互不遮挡、同步飞行和左上竖排名单交接')

-- 报幕与左上角必须同步同一名单；同人数改名、人数减少、清空和异步入场均需覆盖。
local entry={level=36,index=1,title='双子符卡'}
local run={encounter=entry,affixes={rows={}}}
local liveNames={'博丽灵梦'}
RogueBossHUD.entry=entry
RogueBossHUD.names=function()return liveNames end
local prepared=0
RogueBossHUD.prepareRender=function()prepared=prepared+1 end
T.announce(run,entry);T.frame(run)
assert(T.bossLayout(run)[1].text=='博丽灵梦','相同人数的真实姓名没有替换注册名单')
liveNames={'甲','乙'};T.frame(run)
assert(#T.bossLayout(run)==2,'新增Boss名没有同步')
liveNames={'丙'};T.frame(run)
assert(#T.bossLayout(run)==1 and T.bossLayout(run)[1].text=='丙','人数减少或同人数换名保留了旧名')
liveNames={};T.frame(run)
assert(not T.bossLayout(run) and #run.card_title.boss_names==0,'左上角无名时仍显示报幕姓名')
liveNames={'新入场的Boss'}
assert(T.bossLayout(run)[1].text=='新入场的Boss' and prepared>0,'首个绘制帧仍使用旧缓存名单')
RogueBossHUD.entry={}
assert(not T.bossLayout(run),'把上一场Boss接到了本场报幕')
T.preview(run,entry)
assert(#T.bossLayout(run)==2,'预告错误接入上一卡的实时名单')
print('PASS Boss报幕与左上角实时名单一致：同数换名、减少、清空、首帧和跨卡隔离')

-- 普通原作卡也必须与符卡预告同时显现，而不是等对象出生后补名字。
_sc_pr_table[29]={{sc_group={{card={card_id=470}}}}}
local early={affixes={rows={'tag'}}}
T.preview(early,{level=29,index=1,title='永夜抄1道中Boss1非'})
for i=1,T.NAME_IN do T.frame(early) end
local bossName,cardName=T.bossLayout(early)[1],T.nameLayout(early)[1]
assert(bossName.text=='莉格露·奈特巴格' and bossName.alpha==cardName.alpha and bossName.alpha==255,
    'Boss名与符卡名没有在预告期间同步渐显')
assert(early.card_title.age==0,'提前姓名显示推进了正式飞行时钟')
print('PASS 普通原作Boss姓名与符卡名在词条预告期间同时显示')

-- 横屏不借用侧栏宽度；多Boss名单、卡名和放大的倒计时各自有完整一行。
portrait=false;screen.width,screen.height=960,540
lstg.world={scrl=210,scrr=594,scrb=18,scrt=522}
lstg.var={rogue_run={card_title={boss_names={'甲','乙','丙'}}}}
for slot=1,2 do
 local p=T.headerLayout(slot)
 assert(p.nameRight==p.right and p.nameWidth<=360,'横屏卡名仍给同一行倒计时预留空间')
 assert(p.y+13<=lstg.world.scrt-3*22 and p.y-p.timerY>=26,'Boss名单、卡名、倒计时互相重叠')
 if slot==2 then assert(p.y+13<T.headerLayout(1).timerY-12,'第二张卡压住上一张倒计时')end
end
local longRun={card_title={names={string.rep('很长的符卡名',20)},boss_names={},age=6}}
local row=T.nameLayout(longRun)[1]
near(row.x-T.textWidth(row.text,'sc_menu')*row.size/2,402)
assert(row.x<=lstg.world.scrr-12+1e-8 and row.x-T.textWidth(row.text,'sc_menu')*row.size>=lstg.world.scrl+12-1e-8,
 '横屏报幕超过战斗区或仍按全屏居中')
local rect
SetRenderRect=function(...)rect={...}end
T.battleCanvas(function()
 assert(table.concat(rect,',')=='210,594,18,522,210,594,18,522','横屏标题未裁到实际战斗区')
end)
assert(lstg.viewmode=='world' and scale==.48,'标题裁剪未还原绘制模式或倍率')
print('PASS 横屏多Boss留白、卡名/倒计时分行、偏移场地报幕与裁剪状态恢复')
