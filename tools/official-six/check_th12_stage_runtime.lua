-- 七面完整STD与实际ANM一起推进；不创建引擎窗口，不代替Metal/自机/游戏内验收。
dofile('THlib/anm/original.lua')
local B=dofile('mod/GAME/original/12/stage.lua')
local R=dofile('mod/GAME/original/12/random.lua')
for chapter=1,7 do
 local text,primary=R.adapter(R.new(12345)),R.adapter(R.new(0));local current
 local globals={0,0,1000,0,0,0}
 local embedded={dynamic=false,primary_random=primary,text_random=text,global_read=function(id)return assert(globals[id-10015],'TH12舞台ANM场景引用越界')end}
 local dynamic={dynamic=true,primary_random=primary,text_random=text,global_read=embedded.global_read}
 local host={random=text,animation_context=embedded,random32=function()return text:U32()end,
  mesh_host={random=primary,animation_context=dynamic,release_animation=function(vm)vm.native_deleted,vm.visible=true,false end}}
 current=B.new(string.format('stage%02d',chapter),host)
 for frame=1,12000 do
  B.update(current)
  for i=1,3 do globals[i],globals[i+3]=current.position[i],current.direction[i]end
 end
 print(string.format('TH12 stage%02d STD+ANM: 12000 frames; %d models; %d instances',chapter,#current.models,#current.instances))
 collectgarbage('collect')
end
print('TH12 STD+ANM diagnostic passed; NOT native game acceptance')
