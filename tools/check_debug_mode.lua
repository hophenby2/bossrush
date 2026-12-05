-- 标题口令必须是五次独立按下，且不能跨页面、其它输入或超时间隔累计。
KEY={['8']=56,NULL=0}
local down,last,unlocked=false,0,0
GetKeyState=function() return down end
GetLastKey=function() return last end
PlaySound=function() end
local title={alpha=1,locked=false,on_debug_unlocked=function() unlocked=unlocked+1 end}
for _,platform in ipairs({'Windows','Android','macOS'}) do
    AndroidPlatform=platform~='Windows' and {} or nil
    BossRushDesktop=platform=='macOS'
    assert(not dofile('THlib/UI/debug_mode.lua').enabled,platform..'默认调试开关必须关闭')
end
AndroidPlatform,BossRushDesktop=nil,nil
local function fresh()
    down,last=false,0
    local d=dofile('THlib/UI/debug_mode.lua');assert(not d.enabled,'调试模式应默认关闭')
    d.bind(title);return d
end
local function frame(d,key,held)
    last,down=key or 0,held or false;d.frame(title)
end
local function press(d) frame(d,56,true);frame(d) end
local d=fresh()
local hidden={alpha=0,locked=true}
for _=1,4 do press(d);d.frame(hidden) end
press(d);assert(d.enabled,'隐藏的子菜单不能清零主菜单口令')
d=fresh();unlocked=0
for _=1,20 do frame(d,56,true) end
assert(not d.enabled and d.count==1,'长按不能代替五次独立按下')
frame(d);for _=1,4 do press(d) end
assert(d.enabled and unlocked==1,'标题页五次独立按下解锁练习')
press(d);assert(unlocked==1,'已解锁时不重复触发')
d=fresh();for _=1,4 do press(d) end
frame(d,13);press(d);assert(not d.enabled and d.count==1,'其它按键打断口令')
d=fresh();for _=1,4 do press(d) end
for _=1,121 do frame(d) end
press(d);assert(not d.enabled and d.count==1,'超过输入间隔后重新计数')
d=fresh();for _=1,4 do press(d) end
title.locked=true;frame(d);title.locked=false;press(d)
assert(not d.enabled and d.count==1,'离开标题前台后重新计数')
assert(d.touchKey(940,10)==56 and not d.touchKey(500,10),'横屏版本号触区对应口令键')
title.alpha=0;frame(d);assert(not d.touchKey(940,10),'隐藏菜单不接收版本号触控')
print('标题调试口令、长按防重复、输入打断和触区检查通过')

-- 执行正式主菜单列表构建；未解锁不能出现顺序入口，继续游戏也不能带出它。
local file=assert(io.open('THlib/UI/title.lua','rb'));local source=file:read('*a');file:close()
local first=assert(source:find('local function titleContent()',1,true))
local last=assert(source:find('    menu_title = New',first,true))
openSequence,ExitGame=function()end,function()end
local content=assert(loadstring(source:sub(first,last-1)..'\nreturn titleContent'))()
GameDebug={enabled=false}
WarChronicleSave={available=function()return false end}
local function find(entries,name)for _,row in ipairs(entries)do if row[1]==name then return row end end end
for _,platform in ipairs({'Windows','Android','macOS'}) do
    AndroidPlatform=platform~='Windows' and {} or nil;BossRushDesktop=platform=='macOS'
    for _,debug in ipairs({false,true}) do
        GameDebug.enabled=debug
        local hasKeys=find(content(),'按键设置')~=nil
        assert(hasKeys==(platform~='Android'),platform..'按键设置入口与平台不符')
    end
end
AndroidPlatform,BossRushDesktop=nil,nil;GameDebug.enabled=false
assert(not find(content(),'顺序模式'),'非调试主菜单仍有顺序模式')
GameDebug.enabled=true
assert(type(assert(find(content(),'顺序模式'))[2])=='function','调试主菜单缺少有效顺序入口')
GameDebug.enabled=false;WarChronicleSave.available=function()return true end
local entries=content()
assert(entries[1][1]=='继续游戏' and not find(entries,'顺序模式'),'继续游戏把顺序入口带回普通菜单')
print('PASS 顺序模式仅在调试主菜单显示，继续游戏不绕过隐藏规则')
