-- 实际Android触点队列驱动科技树；不启动客户端、不读写玩家数据。
local function noop()end
package.preload.keycode=function()return setmetatable({},{__index=function(_,k)return #k+100 end})end
lstg={var={},GetKeyState=function()return false end,GetLastKey=function()return 0 end}
setting={androidPortrait=false,resx=1920,resy=1080,keys={}}
screen={width=960,height=540};scoredata={};stage={current_stage={stage_name='menu'}}
ext={StageIsMenu=function()return true end,pause_menu={IsKilled=function()return true end},
    mouse={x=0,y=0,isDown=function()return false end,isPress=function()return false end,
        isUp=function()return false end,getWheel=function()return 0 end}}
object={};GROUP={GHOST=1};LAYER={TOP=100};KEY={HOME=36}
Class=function(_,body)return body end
New=function(class,...)local o={class=class,timer=0};class.init(o,...);return o end
IsValid=function(o)return o and not o.deleted end
Color=function(...)return {...}end
sin=function(value)return math.sin(math.rad(value))end
GetResourceStatus=function()return 'global'end
CheckRes=function()return false end
SetResourceStatus,LoadImageFromFile,LoadTexture,LoadImage=noop,noop,noop,noop
SetImageState,OriginalSetImageState,Render,Render4V,RenderRect,SetRenderRect=noop,noop,noop,noop,noop,noop
misc={RenderOutLine=noop,SectorRender=noop};ui={RenderText=noop,ResourceLoading={}}
ui.RunHUD=dofile('THlib/UI/run_hud.lua')
local sounds=0;PlaySound=function()sounds=sounds+1 end
AndroidPortrait=dofile('THlib/UI/portrait.lua')
AndroidInput=dofile('android/lua/input.lua')
local I,P=AndroidInput,AndroidPortrait
local U=dofile('THlib/UI/tech_tree.lua')
local checks=0
local function check(value,why)assert(value,why);checks=checks+1 end
local function near(a,b,why)check(math.abs(a-b)<1e-7,why)end
for _,portrait in ipairs({false,true})do
    I.reset();setting.androidPortrait=portrait
    setting.resx,setting.resy=portrait and 1080 or 1920,portrait and 1920 or 1080
    screen.width,screen.height=portrait and 540 or 960,portrait and 960 or 540
    local o=U.new(noop);o.alpha,o.locked=1,false
    P.beginRender();U.render(o);I.beginFrame()
    check(U.touchOwner==o,'实际绘制注册触点画布')
    o.zoom,o.panx,o.pany=.5,1120,650;o.selected='n44'
    local v=U.layout(o);local cx,cy=(v.l+v.r)/2,(v.b+v.t)/2
    local function touch(id,x,y,phase)I.touch(id,x,y,phase)end
    local function flush()I.beginFrame()end
    local ax,ay,bx,by=cx-20,cy+20,cx+80,cy+20
    touch(1,ax,ay,'began');touch(2,bx,by,'began')
    check(not o.pinch,'原生触摸回调只排队')
    flush();check(o.pinch and not o.drag,'第二指开始双指手势并停止单指拖动')
    local worldx,worldy=o.panx+30/o.zoom,o.pany-20/o.zoom
    touch(1,cx-45,cy+25,'moved');touch(2,cx+115,cy+25,'moved');flush()
    near(o.zoom,.8,'两指距离决定缩放倍率')
    near(o.panx+35/o.zoom,worldx,'横向缩放锚点跟随两指中点')
    near(o.pany-25/o.zoom,worldy,'纵向缩放锚点跟随两指中点')
    check(next(I.touches)==nil and not I.mouse.down and I.mouseTap==0,'双指不穿透为鼠标或确认键')
    touch(3,cx,cy,'began');touch(3,cx+90,cy,'moved');touch(3,cx+90,cy,'ended');flush()
    near(o.zoom,.8,'第三指不改变正在进行的手势')
    local before=sounds
    touch(1,cx-45,cy+25,'ended');flush()
    check(not o.pinch and o.drag and o.drag.moved,'抬一指后无缝继续单指拖动')
    local px,py=o.panx,o.pany
    touch(2,cx+125,cy+19,'moved');flush()
    near(o.panx,px-10/.8,'缩放后的单指拖动不跳位')
    near(o.pany,py-6/.8,'缩放后的单指拖动方向不变')
    touch(2,cx+125,cy+19,'ended');flush()
    check(o.selected=='n44' and sounds==before and not o.drag,'双指结束不误选节点')
    U.home(o);o.selected='n44'
    local x,y=U.point(o,{id='n01'})
    touch(4,x,y,'began');touch(4,x,y,'ended');flush()
    check(o.selected=='n01','单指点选节点保持可用')
    touch(5,cx-40,cy,'began');touch(6,cx+40,cy,'began');flush()
    touch(5,v.l-10000,cy,'moved');touch(6,v.r+10000,cy,'moved');flush()
    near(o.zoom,1.6,'放大不超过现有上限')
    touch(5,cx-1,cy,'moved');touch(6,cx+1,cy,'moved');flush()
    near(o.zoom,.12,'缩小不低于现有下限')
    I.reset();check(not o.pinch and not o.drag and not o.touchPoints,'失焦重置清除手势')
    check(next(U.touchCaptures)==nil and #U.touchEvents==0,'重置清除所有待派发触点')
    touch(7,cx,cy,'began');touch(8,cx,cy,'began');flush()
    touch(7,cx+20,cy,'moved');flush()
    check(o.zoom==o.zoom and o.zoom>=.12 and o.zoom<=1.6,'重合触点不会除零或产生非法缩放')
    touch(7,cx+20,cy,'cancelled');touch(8,cx,cy,'cancelled');flush()
    check(not o.pinch and not o.drag,'取消触点后可开始下一次手势')
    touch(9,cx,cy,'began');stage.current_stage={stage_name='other'};flush()
    check(not o.drag and not o.touchPoints,'切场景丢弃旧触点队列')
    I.reset();stage.current_stage={stage_name='menu'};P.beginRender();U.render(o)
    P.modal={};touch(10,cx,cy,'began');flush()
    check(not U.touchCaptures[10],'其他模态界面阻止科技树手势穿透')
    I.reset()
end
print('科技树横竖屏双指、锚点、单指续拖、点选与触点生命周期检查通过：'..checks..'项')
