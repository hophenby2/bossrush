-- 首卡在首次HUD逻辑帧前已进入可绘制状态，必须先补建血条和指示器。
local b={live=true,hp=14500,maxhp=14500,x=10,name='永夜篇Boss',current_card={phase_kind='boss'}}
lstg={world={l=-192,r=192,b=-224},var={rogue_run={encounter={level=37,kind='boss',cardId=39003}}}}
stage={current_stage={stage_name='RogueTwo@RogueTwo'}};boss_group={b};GameContent={ports={}}
IsValid=function(o)return o and o.live end;SetViewMode=function()end
local advances,renders=0,0
boss={pointer=function(ui,system)return {ui=ui,system=system,frame=function()advances=advances+1 end,render=function()renders=renders+1 end}end}
local H=dofile('mod/rogue_boss_hud.lua')
assert(#H.current==0)
H.prepareRender();assert(#H.current==1 and H.current[1].hp==14500 and next(H.pointers),'首卡缺少底部HUD')
assert(advances==0,'补建HUD不能额外推进动画')
H.renderPointers();assert(renders==1,'首卡没有绘制指示器')
H.frame();assert(advances==1,'正常逻辑帧没有推进指示器动画')
H.reset();H.prepareRender();assert(#H.current==1 and next(H.pointers),'重进时首卡未重建')
lstg.var.rogue_run.encounter={level=37,kind='boss',cardId=39005}
b.current_card={phase_kind='boss'};H.prepareRender()
assert(H.entry==lstg.var.rogue_run.encounter,'换卡后仍用上一张的HUD数据')
print('随机模式首卡绘制前血条/指示器补建、动画单次推进与重进/换卡更新通过')
local countdown
GROUP={GHOST=0};object={RawDel=function(o)o.live=false end}
New=function(cls,...)local o={live=true};if cls.init then cls.init(o,...)end;return o end
boss.sc_name={init=function(o,carrier,name)o.name=name end,render=function()end}
boss.timeCounter=function(display)return {frame=function()end,render=function()countdown=display.countdown end}end
local run=lstg.var.rogue_run;run.card_title={names={'阶段卡'}}
local function header()return {right=400,y=600}end
local function renderCountdown()H.updateHeaders(run,true);H.renderHeaders(run,{},false,header)end
b.is_combat=true;b.ui={countdown=53};H.frame();renderCountdown()
assert(countdown==53,'宿主Boss倒计时没有进入竖屏HUD')
lstg.var.rogue_run.encounter={level=39,kind='boss'}
b.is_combat=nil;b._bosssys={GetCurrentCard=function()return {is_combat=true}end}
GameContent.ports[39]={source={boss={GetBossTable=function()return {b}end}}}
b.ui.countdown=26.49;H.prepareRender();renderCountdown()
assert(countdown==26.49,'祈华梦没有使用原卡倒计时')
lstg.var.rogue_run.encounter={level=40,kind='boss'}
GameContent.ports[40]={source={runtime={},BossHud={snapshots=function()return {{boss=b,hp=100,maxHp=200,phaseMode=5,countdown=3180}}end}}}
H.prepareRender();renderCountdown();assert(countdown==53,'Like Dreamer帧数未换算为秒或耐久符无倒计时')
print('宿主、祈华梦和Like Dreamer耐久符倒计时进入原生组件，来源换算通过')
-- 退场必须经过真实组件的del/frame；切卡不能直接删除已落位的名称。
local f=assert(io.open('THlib/enemy/boss_ui.lua','rb'));local source=f:read('*a');f:close()
local first=assert(source:find('function sc_name:frame()',1,true))
local last=assert(source:find('function sc_name.renderLabel',first,true))
abs,min,max=math.abs,math.min,math.max
assert(loadstring('local sc_name=...\n'..source:sub(first,last-1)))(boss.sc_name)
first=assert(source:find('function sc_name:del()',1,true))
last=assert(source:find('sc_name.kill =',first,true))
assert(loadstring('local sc_name=...\n'..source:sub(first,last-1)))(boss.sc_name)
object.Preserve=function()end
object.Del=function(o)boss.sc_name.del(o)end
local h=H.headers[1];h.name.boss=h.carrier
h.name.header_layout={x=340,y=600,size=.5,alpha=255}
run.card_title={names={'下一张卡'}}
H.updateHeaders(run,false)
assert(h.retired and h.name.live and h.name.death and h.name.timer==-1,'切卡未进入原生退场')
h.name.timer=1;boss.sc_name.frame(h.name)
assert(h.name.xoffset2==6 and h.name.live,'原生退场没有继续向右移出')
h.name.timer=61;boss.sc_name.frame(h.name);H.updateHeaders(run,false)
assert(not h.name.live and not h.carrier.live and #H.retired==0,'退场结束后载体没有回收')
print('卡名沿用原生退场时序与右移逻辑，结束后回收载体通过')
-- 预告早于下一位Boss创建；上一卡仍存活/退场不能使新标题提前进入战斗再退场。
run.card_title={names={'词条期间的预告'},preview=true}
H.updateHeaders(run,true)
local preview=H.headers[1]
assert(not preview.engaged and not preview.carrier.is_combat and preview.display.countdown==0,'预告误接上一卡的战斗状态或倒计时')
run.card_title.preview=false
H.updateHeaders(run,true)
assert(H.headers[1]==preview and preview.engaged and preview.display.countdown==53,'Boss入场未复用预告标题或没有恢复实际倒计时')
print('词条预告不接上一卡Boss，正式入场复用标题并接回倒计时通过')

-- 调用正式报幕/左上角render，记录实际文字提交；血圈绘图不在姓名专项范围内。
RogueBossHUD=H
H.renderRings=function()end
screen={width=960,height=540}
lstg.world.scrl,lstg.world.scrr,lstg.world.scrb,lstg.world.scrt=288,672,18,522
sin=function(x)return math.sin(math.rad(x))end
Color=function(...)return {...}end
SetImageState,RenderRect,SetRenderRect=function()end,function()end,function()end
sp={HSVtoRGB=function()return 255,255,255 end}
CalcTextSize=function(_,text)return #text*7 end
local submitted,which={},'intro'
ui={RenderText=function(_,font,text,_,_,_,_,horizontal,vertical)
    if font=='boss_name' and (which=='intro' or horizontal=='left' and vertical=='top')then
        submitted[#submitted+1]=text
    end
end}
boss.sc_name.renderLabel=function()end
local f=assert(io.open('THlib/ext/ext_boss.lua','rb'));local code=f:read('*a');f:close()
local stop=assert(code:find('---@param index string',1,true))
local extboss=assert(loadstring(code:sub(1,stop-1)..'\nreturn extboss'))()
local T=dofile('mod/rogue_titles.lua')
lstg.var.rogue_run.encounter={level=39,kind='boss',title='不应显示的卡片标题'}
GameContent.ports[39]={source={boss={GetBossTable=function()return {b}end}}}
b.name,b.ui.name,b.ui_names=nil,'Emitsu',nil
H.reset();H.prepareRender()
T.announce(run,lstg.var.rogue_run.encounter)
local function renderedNames()
    submitted={};which='intro';run.card_title.age=6
    T.render(run);local intro=table.concat(submitted,'|')
    submitted={};which='header';run.card_title.age=T.NAME_DURATION
    extboss.render({timer=0,alpha=1,maxlen=0,curlen=0})
    local header=table.concat(submitted,'|')
    assert(intro==header,'实际报幕与左上角提交了不同的Boss名：'..intro..' / '..header)
    return header
end
assert(renderedNames()=='神光月绘光','祈华梦姓名贴图对应的文字未绘制')
b.ui_names={'Mokou','Keine'}
assert(renderedNames()=='藤原妹红|上白泽慧音','双人原作名单没有同时进入两条绘制路径')
b.ui_names,b.ui.name=nil,''
assert(renderedNames()=='','无名Boss仍绘制了注册名、卡片名或上一场姓名')
print('PASS 正式报幕/左上角绘制提交一致：祈华梦HUD名、双人组与空名字')

-- 模拟原生对象：回收后任意字段访问都会抛错，只有 IsValid 可以安全查询。
local alive=true
local state={hp=100,maxhp=100,x=0,y=60,name='退出测试Boss',timer=60,
    current_card={phase_kind='boss'},is_combat=true,ui={countdown=30}}
local released=setmetatable({},{__index=function(_,key)
    assert(alive,'访问已销毁Boss：'..key);return state[key]
end})
local valid=IsValid
IsValid=function(o)if o==released then return alive end;return valid(o)end
run.encounter={level=37,kind='boss',title='退出测试'};boss_group={released}
H.reset();H.prepareRender();T.announce(run,run.encounter);run.card_title.age=6
assert(H.names()[1]=='退出测试Boss' and #H.current==1,'回收测试未建立真实HUD引用')
alive=false
assert(#H.names()==0,'姓名接口没有排除本帧被删除的Boss')
T.render(run)
assert(#H.current==0 and not next(H.rings) and not next(H.pointers),'绘制前没有剔除已回收Boss的HUD快照')
assert(#run.card_title.boss_names==0,'报幕仍保存已回收Boss的名字')

-- 返回标题前仍处于战斗场景，清理也必须立即生效；整场退出不留退场组件。
local active=assert(H.headers[1])
local retiring={name={live=true},carrier={live=true},retired=true}
H.retired[#H.retired+1]=retiring
run.suspended=true
H.prepareRender()
assert(not H.enabled() and #H.current==0 and H.entry==nil,'挂起期间HUD仍视为战斗中')
assert(#H.headers==0 and #H.retired==0 and H.headerTitle==nil,'返回标题残留报幕组件')
assert(not IsValid(active.name) and not IsValid(active.carrier)
    and not IsValid(retiring.name) and not IsValid(retiring.carrier),'返回标题未回收当前和退场中的卡名载体')
local beforeAge=run.card_title.age
T.frame(run);T.render(run);H.clear()
assert(not T.nameLayout(run) and not T.bossLayout(run) and run.card_title.age==beforeAge
    and #H.headers==0,'返回标题的最后一帧又创建或推进报幕')
run.suspended=nil;alive=true
H.prepareRender();assert(#H.current==1 and H.names()[1]=='退出测试Boss','重新入场未重建HUD')
print('PASS 返回标题：回收后姓名/报幕绘制安全，当前及退场组件清理、最后一帧抑制和重新入场')
