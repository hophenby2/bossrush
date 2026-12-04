-- 原作BaseStage先SpellList、后Boss、最后碰撞；校验FSC覆盖与实际伤害倍率。
arg={'th40-armor'}
local f=assert(io.open('tools/check_stage.lua','rb'));local source=f:read('*a');f:close()
assert(loadstring(source:sub(1,assert(source:find('if path == "--all" then',1,true))-1)))()
local N=dofile('mod/GAME/th40/native.lua')
local phases=dofile('mod/GAME/th40/phases.lua').phases
local fixed=0
for _,m in ipairs(phases) do
 if m.boss_armor~=nil then
  assert(N.damageFactor(m)==1-m.boss_armor,'未使用Boss后执行的减伤覆盖')
  assert(N.damageFactor(m)>=0 and N.damageFactor(m)<=1,'Armon setter没有钳位')
  fixed=fixed+1
 end
 if m.id==68032 then
  assert(m.armor==.95 and m.boss_armor==.4 and N.damageFactor(m)==.6,'三原色有效减伤错误')
  local input=100
  assert(input*N.damageFactor(m)==60,'实际伤害倍率仍然太低')
  print('三原色：原HP10000保留，旧有效伤害5% → 原作60%，修复12倍额外耐久')
 end
end
assert(fixed==8)
print('PASS 夏夜祭8张FSC的控制器覆盖，包含Armon边界钳位')
