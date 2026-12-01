-- 桌面方向切换使用真实显示映射，覆盖鼠标触区与世界/镜头状态保留。
local function noop()end
local checks=0
local function check(value,message)assert(value,message);checks=checks+1 end
setting={mod='game',desktopPortrait=false,resx=1280,resy=720,windowed=false}
cur_setting={mod='game',desktopPortrait=false,resx=1280,resy=720,windowed=false}
default_setting={desktopPortrait=false,resx=1280,resy=720}
lstg={};PI_2=math.pi/2
local mx,my,held=0,0,false
GetLastKey=function()return 0 end;GetKeyState=function()return false end
GetMouseState=function(button)return button==0 and held end
GetMousePosition=function()return mx,my end
SetBound,SetViewport,SetOrtho,SetFog,SetImageScale=noop,noop,noop,noop,noop
Color=function(...)return{...}end
dofile('THlib/lib/Lscreen.lua')
AndroidPortrait=dofile('THlib/UI/portrait.lua')
DesktopPortrait=dofile('THlib/UI/desktop_portrait.lua')(AndroidPortrait)
stage={current_stage={is_menu=true}}
ext={StageIsMenu=function()return true end}
local world,offset=lstg.world,lstg.worldoffset
world.l,world.r,world.boundl,world.boundr=-140,140,-188,188
offset.dx,offset.hscale=17,1.25
local changed
ChangeVideoMode=function(w,h)changed={w,h};return true end
local f=assert(io.open('launcher.lua','rb'));local source=f:read('*a');f:close()
local a=assert(source:find('function ChangeVideoMode2(set)',1,true))
local b=assert(source:find('local function start_game()',a,true))
assert(loadstring(source:sub(a,b-1)))()
check(not AndroidPortrait.enabled(),'桌面默认横屏')
cur_setting.desktopPortrait=true;check(AndroidPortrait.configure(cur_setting),'Windows共用配置入口切竖屏成功')
check(changed[1]==720 and changed[2]==1280 and screen.width==540 and cur_setting.windowed,'从全屏进入竖屏窗口，逻辑画布同步')
check(AndroidPortrait.enabled() and not default_setting.desktopPortrait,'开启后不改默认关闭值')
check(lstg.world==world and world.l==-140 and world.boundl==-188 and offset.dx==17 and offset.hscale==1.25,'切换不重置世界、回收边界和镜头')
local action=0
AndroidPortrait.bind({timer=1},100,200,100,200,function()action=action+1;DesktopPortrait.pulse(13)end)
mx,my=150*screen.scale,150*screen.scale
held=true;DesktopPortrait.beginFrame()
check(action==0 and not GetMouseState(0),'竖屏鼠标由触区处理，不穿透到旧菜单')
held=false;DesktopPortrait.beginFrame()
check(action==1 and GetLastKey()==13 and GetKeyState(13),'抬手触发一次实际菜单动作与确认键')
DesktopPortrait.beginFrame();check(action==1 and GetLastKey()==0,'菜单动作与按键不重复')
cur_setting.desktopPortrait=false;ChangeVideoMode2(cur_setting)
check(changed[1]==1280 and changed[2]==720 and screen.width==960 and not AndroidPortrait.enabled() and not cur_setting.windowed,'关闭恢复原横屏尺寸与全屏选择')
check(world.scrl==288 and world.scrr==672,'关闭恢复战斗视口')
held=true;check(GetMouseState(0),'横屏恢复原鼠标处理')
DesktopPortrait.workArea=function()return 1920,1040 end
cur_setting.resx,cur_setting.resy,cur_setting.desktopPortrait=1920,1080,true
AndroidPortrait.configure(cur_setting)
check(cur_setting.resy<=1040*.9 and cur_setting.resx<cur_setting.resy,'高分辨率竖屏窗口不超出工作区')
cur_setting.desktopPortrait=false;AndroidPortrait.configure(cur_setting)
check(cur_setting.resx==1920 and cur_setting.resy==1080,'缩小竖屏窗口后仍恢复原横屏尺寸')
BossRushDesktop=true
AndroidPortrait=dofile('THlib/UI/portrait.lua')
DesktopPortrait=dofile('THlib/UI/desktop_portrait.lua')(AndroidPortrait)
lstg.MacSetPortrait=function(enabled)return enabled and 720 or 1280,enabled and 1280 or 720 end
cur_setting.desktopPortrait=true;AndroidPortrait.configure(cur_setting)
check(AndroidPortrait.enabled() and setting.resy==1280,'Mac方向回调使用同一竖屏排版')
cur_setting.desktopPortrait=false;AndroidPortrait.configure(cur_setting)
check(not AndroidPortrait.enabled() and setting.resx==1280,'Mac关闭恢复横屏')
print('桌面竖屏：'..checks..'项通过')
