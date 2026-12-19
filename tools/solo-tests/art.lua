-- 仅核查绘制指令的参数和共享图片状态，不建窗口、加载纹理或读写用户数据。
local C=dofile('mod/GAME/solo/catalog.lua')
function sin(a) return math.sin(math.rad(a)) end
function cos(a) return math.cos(math.rad(a)) end
local state,count={},0
function SetImageState(image,blend,a,r,g,b)
    for _,v in ipairs({a,r,g,b}) do assert(v>=0 and v<=255,image..' 颜色越界') end
    state[image]=blend=='' and a==255 and r==255 and g==255 and b==255
end
local function draw(image,...)
    assert(state[image]~=nil,image)
    for i=1,select('#',...) do assert(math.abs(select(i,...))<math.huge,image..' 坐标错误') end
    count=count+1
end
Render4V,RenderRect,Render=draw,draw,draw
local A=dofile('mod/GAME/solo/art.lua')
local function check(fn,...)
    state,count={},0
    fn(...)
    assert(count>0)
    for _,image in ipairs({'white','parimg1','parimg6'}) do assert(state[image],image..' 状态未重置') end
end
for _,t in ipairs({0,17,93,178,239,240,310,479,480,537,719,720,785,959,960,1729}) do
    check(A.preview,0,0,t,.6,105,146)
    for _,fight in ipairs(C.fights) do
        check(A.background,fight.key,t,t>=480)
        check(A.boss,fight.key,0,116,t,t%2==1)
    end
end
local M=dofile('mod/GAME/solo/patterns.lua')
local s=M.new(C.byKey.egypt.phases[4])
for i=0,45 do M.step(s,0,-176) end
check(A.background,'egypt',105,false,s)
local both=count
s.pans[1].dead=true
check(A.background,'egypt',105,false,s)
local single=count
s.pans[-1].dead=true
check(A.background,'egypt',105,false,s)
assert(both>single and single>count,'秤盘消除后悬链未消失')
print('十三战的背景、主体和选关预览绘制参数及状态恢复检查通过')
