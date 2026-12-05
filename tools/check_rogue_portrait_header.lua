-- 长卡名仍为单行；右侧保留倒计时，横屏布局不占用该空间。
setting={androidPortrait=true,resx=1080,resy=1920}
screen={width=540,height=960};lstg={world={scrl=0,scrr=540,scrb=165,scrt=795,b=-224,t=224}}
AndroidPlatform=true
local function measure(text)
    local width=0
    for c in text:gmatch('[%z\1-\127\194-\244][\128-\191]*')do width=width+(#c>1 and 32 or 16)end
    return {x=width,y=32}
end
FindResFont=function()return {calcSize=function(_,text)return measure(text)end}end
Color=function(...)return {...}end
AndroidPortrait=dofile('android/lua/portrait.lua')
local T=dofile('mod/rogue_titles.lua')
local run={};T.announce(run,{title=string.rep('重弹「狂铳追猎（月面狙击手）」',3)})
run.card_title.age=60
local row=T.nameLayout(run)[1];local header=AndroidPortrait.cardHeader()
-- 当前倒计时由原生timeCounter绘制，直接执行其正式方法，避免调用已移除的竖屏副本。
local file=assert(io.open('THlib/enemy/boss_ui.lua','rb'));local source=file:read('*a');file:close()
local first=assert(source:find('function timeCounter:render()',1,true))
local last=assert(source:find('boss.timeCounter = timeCounter',first,true))
local methods,drawn={},{}
local scope=setmetatable({timeCounter=methods,min=math.min,max=math.max,int=math.floor,
    IsValid=function()return true end,SetFontState=function()end,
    RenderText=function(font,text,x,y,size)drawn[#drawn+1]={text=text,x=x,y=y,size=size}end},{__index=_G})
local chunk=assert(loadstring(source:sub(first,last-1)));setfenv(chunk,scope);chunk()
methods.render({header_layout={right=header.right,y=header.y},system={boss={timer=30,ui_slot=1}},
    ui={drawtime=true},open=true,flag=0,cd1=4,cd2=99,t1=10,t2=5,x=0,y=0,yoffset=0,yoffset2=0,scale=1,scalewarning=1})
assert(row.y==drawn[1].y and row.x==header.nameRight,'倒计时和卡名未对齐')
assert(row.x-measure(row.text).x*.5*row.size>=12-1e-8,'长卡名超出左边界')
assert(#drawn==3 and drawn[1].x>row.x and drawn[3].x>row.x,'倒计时压住卡名')
assert(not row.text:find('\n',1,true),'卡名被换行')
setting.androidPortrait=false
assert(T.nameLayout(run)[1].x==T.headerLayout().nameRight,'横屏没有使用共用原生标题布局')
print('PASS 竖屏长卡名单行缩放、右侧倒计时与横屏布局保持')
