-- 只运行Lua ECL/ANM/弹幕的诊断探针；固定无伤害自机，无绘制，绝不作为游戏内验收。
dofile('THlib/anm/original.lua')
local S=dofile('mod/GAME/original/12/scene.lua')
local F=dofile('mod/GAME/original/12/practice.lua')
local passed,failed=0,0
for _,case in ipairs(F.catalog.cases)do
 if not arg[1]or tonumber(arg[1])==case.id then
  io.write(case.id..' '..case.program..' ');io.flush()
  local ok,result=xpcall(function()
   local host={player=function()return{0,400,0}end,rank=function()return 0 end,power=function()return 400 end,character=function()return 0 end,retention_value=function()return 0 end,dialogue_active=function()return false end,
    bullet_collision=function()return 0 end,laser_collision=function()return 0 end,actor_contact=function()return 0 end,sample_damage=function()return 0 end,
    animation_global=function(id)local camera={0,0,-600,0,300,600};return assert(camera[id-10015],id)end,
    read_global=function(_,_,id)error('global '..id)end,command=function(_,_,_,row)error('command '..row.op)end,actor_callback=function(_,_,id)error('callback '..id)end,
    event=function()return true end}
   local s=S.new(string.format('stage%02d',case.chapter),host,{difficulty=case.difficulty,seed=12345})
   local root={scene=s};root.root=S.spawn(s,case.entry,{x=0,y=128,life=1000})
   local function step()S.update_animations(s);S.update(s);S.update_bullets(s);S.update_lasers(s)end
   F.prepare(root,case,step)
   local frames,maximum,lasers=0,0,0
   repeat
    step();frames=frames+1;maximum=math.max(maximum,s.bullets.count);lasers=math.max(lasers,s.lasers.count)
    assert(frames<=30000,'阶段未结束')
   until F.finished(root)
   return string.format('PASS preroll=%d frames=%d bullets=%d lasers=%d',root.practice_preroll or 0,frames,maximum,lasers)
  end,debug.traceback)
  if ok then passed=passed+1;print(result)else failed=failed+1;print('FAIL '..result)end
  collectgarbage('collect')
 end
end
print(string.format('TH12 Lua diagnostic: %d passed, %d failed; NOT native game acceptance',passed,failed))
if failed>0 then os.exit(1)end
