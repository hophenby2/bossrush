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
