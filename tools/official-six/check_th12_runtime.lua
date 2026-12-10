-- 完整会话逻辑诊断：同一 runtime.lua，真实ECL/ANM/STD/SHT/道具/UFO。
-- 声音、动态文字与显示回调为记录边界；没有引擎/Metal，不能作为游戏内验收。
dofile('THlib/anm/original.lua')
local M=dofile('mod/GAME/original/12/runtime.lua')
local F=dofile('mod/GAME/original/12/practice.lua')
local Text=dofile('mod/GAME/original/12/ui_text.lua')
local passed,failed=0,0
for _,case in ipairs(F.catalog.cases)do
 if not arg[1]or tonumber(arg[1])==case.id then
  io.write(case.id..' '..case.program..' ');io.flush()
  local ok,result=xpcall(function()
   local events={};local text
   local host={audio={play=function()end,stop=function()end,is_playing=function()return false end,pan=function()end},
    format_name=function(vm,name)vm.source_text=name end,
    event=function(name,m,...)
     events[name]=(events[name]or 0)+1
     if name=='popup'then local value,position,color=...;Text.popup(text,value,position,color)
     elseif name=='popup_update'then Text.update(text,...)
     end
     return true
    end}
   local m=M.new(case.chapter,0,{difficulty=case.difficulty,power=400,lives=8,bombs=8,seed=12345},host)
   text=Text.new(m.scene.primary_random);m.controller.cheat=true
   M.start(m,case.entry,{x=0,y=128,z=0,life=1000})
   F.prepare(m,case,function(o)M.update(o,{})end)
   local frames,maximum,items=0,0,0
   repeat
    M.update(m,{});frames=frames+1;maximum=math.max(maximum,m.scene.bullets.count);items=math.max(items,m.items.active_count)
    assert(frames<=30000,'完整会话阶段未结束')
   until F.finished(m)
   M.stop(m)
   return string.format('PASS preroll=%d frames=%d bullets=%d items=%d',m.practice_preroll or 0,frames,maximum,items)
  end,debug.traceback)
  if ok then passed=passed+1;print(result)else failed=failed+1;print('FAIL '..result)end
  collectgarbage('collect')
 end
end
print(string.format('TH12 full-session Lua diagnostic: %d passed, %d failed; NOT native game acceptance',passed,failed))
if failed>0 then os.exit(1)end
