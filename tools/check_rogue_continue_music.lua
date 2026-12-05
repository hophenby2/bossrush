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
menu_music={_live=true,now='MENU_B',music_timer=456,locked=false}
stage.current_stage={is_menu=true}
ext.MusicChange:change(nil,'MENU_A',20)
task.Do(ext.MusicChange)
ext.MusicChange:change('MENU_A','MENU_B',20)
task.Do(ext.MusicChange)
ext.MusicChange:change('MENU_B','MENU_C',20) -- 尚未播放，进入战斗时也必须取消。
check(playing.MENU_A and playing.MENU_B and not playing.MENU_C,'构造菜单两曲交叉淡入及一首待播曲')
local entry=R.buildPool(R.defaultFilters('affixed'))[1].cards[1]
lstg.var.dead=0;lstg.var.upgrades={players={{bombs=3,bomb_fraction=0}}}
local run={mode='affixed',current=1,round_index=1,completed=0,affixes={rows={'hp_more'}}}
WarChronicleSave.enter(run,entry)
check(R.continueGame(),'首卡存档可以从真实继续入口进入')
check(not playing.MENU_A and not playing.MENU_B,'继续游戏停止当前曲及尚未淡出的上一曲')
check(menu_music.locked and scoredata.music_bar_time==456,'停止菜单操作并保留菜单歌曲进度')
task.Do(ext.MusicChange)
check(not playing.MENU_C and #started==2,'退出菜单后待执行切歌任务不能重启菜单BGM')
check(lstg.var.rogue_restore.card.key==entry.key and lstg.var.rogue_restore.position=='1:R:1',
    '继续首卡保留正确卡号及卡位')
scoredata[WarChronicleSave.KEY]=nil
ext.MusicChange:change(nil,'MENU_C',20);task.Do(ext.MusicChange)
check(not R.continueGame()and playing.MENU_C,'续玩失败时不停止标题音乐')
ext.MusicChange:stop();ext.MusicChange:stop()
check(not playing.MENU_C,'清理菜单播放可重复调用')
menu_music=nil
print('继续入口、交叉淡入、未执行切歌与首卡存档检查通过：'..total..'项')
]=]
assert(loadstring(setup..checks))()
