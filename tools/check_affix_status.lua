-- 使用正式库存/竖屏/触控绘制路径，检查笼子覆盖、锁速红叉与状态/加载隔离。
local f=assert(io.open('tools/check_portrait_layout.lua','rb'));local setup=f:read('*a');f:close()
setup=setup:sub(1,assert(setup:find('open()\nlocal defaults={}',1,true))-1)
local checks=[=[
screen.scale,screen.dx,screen.dy=1,0,0
local S=AffixStatus
local resources,loads={},0
local pool='stage'
GetResourceStatus=function()return pool end;SetResourceStatus=function(v)pool=v end
CheckRes=function(kind,name)return resources[name]end
LoadTexture=function(name,path)
    check(pool=='global' and path=='Resources/UI/le04_effects/bom_seal.png','原版笼子放在全局资源池')
    resources[name]=true;loads=loads+1
end
local cages,red,texts,order={}, {},{},0
local state
SetImageState=function(_,_,c)state=c end
RenderTexture=function(name,blend,...)
    check(name=='rogue_le04_bomb_cage' and blend=='add+alpha','使用原图透明笼子和适配深色UI的加色混合')
    order=order+1;cages[#cages+1]={vertices={...},order=order}
end
Render4V=function(image,...)
    order=order+1
    if state and state[2]==255 and state[3]==55 and state[4]==65 then red[#red+1]={vertices={...},order=order}end
end
ui.RenderText=function(_,_,value)order=order+1;texts[#texts+1]={text=value,order=order}end
local function reset()cages,red,texts,order={}, {},{},0 end
RogueAffixes={bomb_seal=true,focus=true}
local s={active=true,combatAge=307,activeAge=0};lstg.var.rogue_run={mode='affixed',affixes=s}
check(not S.inventory(10,210,100,26,255) and #cages==0,'封印动画从未覆盖开始')
s.activeAge=15;S.inventory(10,210,100,26,255)
local edge=cages[1].vertices[2][1]
check(edge>10 and edge<210,'盖合中只画已滑入的部分')
S.inventory(10,210,100,26,255);check(cages[2].vertices[2][1]==edge and s.activeAge==15 and s.combatAge==307,'重复绘制不推进动画，预告时间不跳过滑入')
s.activeAge=30;reset();S.inventory(10,210,100,26,255)
check(cages[1].vertices[2][1]==210,'30逻辑帧完整盖合')
check(loads==1 and pool=='stage','素材只加载一次且还原资源池')
-- 正式横屏库存函数；残机不盖笼，雷库存整行和溢出显示都在笼子下方。
local f=assert(io.open('THlib/drops.lua','rb'));local source=f:read('*a');f:close()
local first=assert(source:find('function D.inventoryLayout',1,true))
local last=assert(source:find('function D.renderHUD',first,true))
local D={HUD_SLOTS=9,renderStar=function()end}
assert(loadstring('return function(D,Status) '..source:sub(first,last-1)..' end'))()(D,S)
reset();D.renderInventory('star_big2',9,10,210,100,26,255,{255,110,120})
check(#cages==0,'不覆盖残机')
D.renderInventory('star_big10',15,10,210,100,26,255,{110,235,145},.5)
check(#cages==1,'横屏雷库存实际绘制了笼子')
reset();P.drawInventory('life',24,200,9,255);P.drawInventory('bombs',24,170,15,255)
check(#cages==1 and cages[1].vertices[1][1]==10,'竖屏雷图标/数量实际绘制了笼子')
for _,focus in ipairs({false,true})do
    RogueAffixes.focus=focus;reset();I.render()
    check(#red==4 and #cages==0,'高速/低速两种限制都叉掉低速键，Bomb封印也画同款红叉')
    local slow
    for _,v in ipairs(texts)do if v.text:find('低速',1,true)then slow=v.order end end
    check(slow and red[1].order>slow,'红叉画在低速文字上方')
    local x,y=P.slowButton();local v=red[1].vertices
    check(math.abs((v[1]+v[4]+v[7]+v[10])/4-x)<1e-6 and math.abs((v[2]+v[5]+v[8]+v[11])/4-y)<1e-6,'红叉跟随按钮实际坐标')
    local bomb
    for _,v in ipairs(texts)do if v.text=='Bomb'then bomb=v.order end end
    check(bomb and red[3].order>bomb,'Bomb红叉位于按钮文字上方')
end
RogueAffixes.bomb_unseal=true;reset();I.render()
check(S.progress()==0 and #cages==0 and #red==2,'破封科技移除Bomb笼子/红叉，保留速度限制红叉')
RogueAffixes.bomb_seal,RogueAffixes.focus,RogueAffixes.bomb_unseal=false,nil,false;reset();I.render()
check(#red==0 and #cages==0,'效果结束立即恢复普通按钮')
RogueAffixes.bomb_seal,RogueAffixes.focus=true,false
ui.ResourceLoading.state={};reset();I.render();check(#red==0 and #cages==0,'加载界面不绘制封印/锁速控件');ui.ResourceLoading.state=nil
setting.androidPortrait=false;setting.resx,setting.resy=1920,1080
screen.width,screen.height=960,540;reset();I.render()
check(#cages==0 and #red==4,'横屏两侧Bomb键都有红叉，低速键不加竖屏专用红叉')
s.active=false;reset();I.render();check(#cages==0,'词条演出期间不提前封印')
s.active=true;lstg.var.rogue_run.finished=true;reset();I.render();check(#cages==0,'结算后无残留状态')
print('库存笼子、Bomb/锁速红叉与横竖屏加载隔离检查通过：'..n..'项')
]=]
assert(loadstring(setup..checks))()
