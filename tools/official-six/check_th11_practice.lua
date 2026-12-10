-- 从原始Boss入口逐项到达全部练习条目；不能用直接改函数名代替原始初始化。
io.stdout:setvbuf('line')
dofile('THlib/anm/original.lua')
local C=dofile('mod/GAME/original/11/controller.lua')
local S=dofile('mod/GAME/original/11/scene.lua')
local R=dofile('mod/GAME/original/11/random.lua')
local F=dofile('mod/GAME/original/11/practice.lua')
local count=0
for _,case in ipairs(F.catalog.cases)do
 local scene;local selection=case.character or 1
 local data=dofile('mod/GAME/original/11/players.lua').tables[string.format('pl%02d%s',math.floor(selection/3),string.char(97+selection%3))]
 local text,graphics=R.new(20261),R.new(0)
 local c=C.new(selection,{random=R.adapter(text),animation_random=R.adapter(graphics),scene=function()return scene end,blocked=function()return false end,event=function()return true end},
  {power=data.power_levels*data.power_unit,lives=8})
 local host={player=function()return{c.player.x,c.player.y}end,collision=function()return 0 end,laser_collision=function()return 0 end,laser_probe=function()return 0 end,
  gauge=function()return c.gauge end,character=function()return selection end,damage=function(_,_,n)return n end,
  dialogue_active=function()return case.kind=='road'and scene.transition==0 end,
  move_player=function(_,x,y)C.move_to(c,x,y)end,event=function()return true end}
 scene=S.new(string.format('stage%02d',case.chapter),host,{difficulty=case.difficulty,text_state=text,scene_state=graphics})
 local root={scene=scene,root=S.spawn(scene,case.entry,{x=0,y=128,life=1000})}
 F.prepare(root,case,function()
  C.update(c,{shoot=false,spell=false,slow=false},scene,scene.scale);S.update(scene)
 end)
 if case.kind~='road'and not case.script_phase then
  assert(root.selected_phase and root.selected_phase.program==case.program and not root.selected_phase.finished,'没有实际进入原始阶段')
 end
 count=count+1;print(case.id,case.program,root.practice_preroll or 0)
end
assert(count==94,'TH11阶段清单发生变化，需核对全部原始分支')
print('TH11原始入口准备通过：'..count..'个道中/非符/符卡；此项不是原生游戏整体验收')
