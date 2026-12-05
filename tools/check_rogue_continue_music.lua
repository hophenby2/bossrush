-- 真正的继续入口和菜单切歌协程；内存存档，不访问User或replay。
local f=assert(io.open('tools/check_roguelike.lua','rb'));local setup=f:read('*a');f:close()
setup=setup:sub(1,assert(setup:find('local bossFilters=R.defaultFilters',1,true))-1)
local checks=[=[
local f=assert(io.open('THlib/ext/ext.lua','rb'));local code=f:read('*a');f:close()
local first=assert(code:find('ext.MusicChange = {',1,true))
local last=assert(code:find('ext.Aya_texture',first,true))
assert(loadstring(code:sub(first,last-1)))()
local playing,started={},{}
ext.PlayMusic=function(id)playing[id]=true;started[#started+1]=id end
StopMusic=function(id)playing[id]=nil end
SetBGMVolume=function()end
-- 标题中的menu_music是init局部变量；不得用同名全局变量替代真实调用链。
local musicBar={_live=true,now='DIRECT',music_timer=456,locked=false}
_G.menu_music=nil
local f=assert(io.open('THlib/UI/title.lua','rb'));local title=f:read('*a');f:close()
local first=assert(title:find("table.insert(content,1,{'继续游戏',function()",1,true))
local last=assert(title:find("end,'Continue'})",first,true))
local body=title:sub(first,last+2)
local functionStart=assert(body:find('function()',1,true))
body=body:sub(functionStart)
local click=assert(loadstring('return function(menu_music,menu_title) return '..body..' end'))()(musicBar,{})
stage.current_stage={is_menu=true}
ext.MusicChange:change(nil,'MENU_A',20)
task.Do(ext.MusicChange)
ext.MusicChange:change('MENU_A','MENU_B',20)
task.Do(ext.MusicChange)
ext.MusicChange:change('MENU_B','MENU_C',20) -- 尚未播放，进入战斗时也必须取消。
ext.PlayMusic('DIRECT') -- 音乐条可能直接定位播放当前曲，不能只清理切歌器登记的歌曲。
check(playing.MENU_A and playing.MENU_B and not playing.MENU_C,'构造菜单两曲交叉淡入及一首待播曲')
local entry=R.buildPool(R.defaultFilters('affixed'))[1].cards[1]
lstg.var.dead=0;lstg.var.upgrades={players={{bombs=3,bomb_fraction=0}}}
local run={mode='affixed',current=1,round_index=1,completed=0,affixes={rows={'hp_more'}}}
WarChronicleSave.enter(run,entry)
click()
check(not playing.MENU_A and not playing.MENU_B and not playing.DIRECT,
    '实际标题回调在没有全局menu_music时，也停止当前曲及尚未淡出的上一曲')
check(musicBar.locked and scoredata.music_bar_time==456,'停止实际局部音乐条并保留歌曲进度')
task.Do(ext.MusicChange)
check(not playing.MENU_C and #started==3,'退出菜单后待执行切歌任务不能重启菜单BGM')
check(lstg.var.rogue_restore.card.key==entry.key and lstg.var.rogue_restore.position=='1:R:1',
    '继续首卡保留正确卡号及卡位')
scoredata[WarChronicleSave.KEY]=nil
ext.MusicChange:change(nil,'MENU_C',20);task.Do(ext.MusicChange)
musicBar.locked=false;musicBar.music_timer=789
local create,notices=New,0
New=function(_,_,label,message)check(label=='继续游戏'and type(message)=='string','显示实际续玩失败提示');notices=notices+1 end
click();New=create
check(notices==1 and playing.MENU_C and not musicBar.locked and scoredata.music_bar_time==456,
    '实际菜单续玩失败时不停止音乐、不锁住音乐条、不覆盖歌曲进度')
ext.MusicChange:stop();ext.MusicChange:stop()
check(not playing.MENU_C,'清理菜单播放可重复调用')
print('继续入口、交叉淡入、未执行切歌与首卡存档检查通过：'..total..'项')
]=]
assert(loadstring(setup..checks))()
