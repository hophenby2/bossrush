-- 由tools/official-six/export_android_diagnostics.py生成，来源macos/lua/bsm_test.lua；实际安卓运行，不伪造Mac窗口状态。
-- 正式符卡练习入口、真实自机和碰撞；每批独立数据目录，不修改玩家存档。
local T={}
function T.install()
 local f=assert(io.open('User/official-six-request.json','rb'));local request=DeSerialize(f:read('*a'));f:close()
 local level=request.game==103 and 51 or request.game==102 and 50 or 49
 local function work()return assert(GameContent.ports[level],'ph3 作品没有载入')end
 local report={run_id=request.run_id,source_fingerprint=request.source_fingerprint,records={},expected={},errors={}}
 local done=false;local queue,current;local cursor=0;local menuClass
 local function save()local out=assert(io.open('User/bsm-result.json','wb'));out:write(Serialize(report));out:close()end
 local function fail(err)report.errors[#report.errors+1]=tostring(err);report.passed=false;report.finished=true;done=true;save()end
 GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end;ext.Debugging=function()end;AndroidFocus=function()end
 if request.fast then cc.Director:getInstance():setAnimationInterval(1/1000)end
 local input=GetInput
 function GetInput()
  input()
  if not current or request.probe_touch then return end
  KeyState.shoot=request.fire==true;KeyState.spell=false;KeyState.slow=true
  KeyState.left,KeyState.right,KeyState.up,KeyState.down=false,false,false,false
 end
 local function collect()
  report.window=AndroidSixValidation.state()
  menuClass=assert(WarChronicleTree.class)
  queue={};local selected={};for _,id in ipairs(request.cases or{})do selected[id]=true end
  for _,row in ipairs(OriginalStageFlow.units(level))do
   local card=row.unit.sc_group[1].card;local case=assert(card.bsm_case)
   if not request.cases or selected[case.id]then for _,machine in ipairs(request.machines or{'original:reimu_a'})do
    local key=case.id..'/'..machine
    queue[#queue+1]={id=case.id,index=row.index,unit=row.unit,case=case,machine=machine,key=key,frames=0,renders=0}
    report.expected[#report.expected+1]=key
   end end
  end
  assert(#queue>0,'没有匹配的ph3入口');save()
 end
 local wrapped={}
 local function install(card)
  if wrapped[card]then return end;wrapped[card]=true
  local init,del=card.init,card.del
  card.init=function(o)
   init(o);assert(current and not current.root,'练习执行体重复初始化')
   local root=assert(o.bsm_root);current.root=root;root.options.manual=true;current.initialized=1
   local project=current.machine:match('^project:')~=nil
   assert((work().session.active.project==true)==project,'原作/项目自机会话串用')
   assert(work().session.active.carrier==player,'自机会话不属于当前实际玩家')
   current.project=project
   current.initial_hp=tonumber(root.lib.BRBSM_Read()[0].hp)
  end
  card.del=function(o)
   assert(current and current.root and not current.ended,'练习结束回调重复')
   local root=current.root;local ended,reason=work().session.finished(root);assert(ended,'宿主早于原作结束')
   assert(root.renders>0,'原执行体没有经过原生GPU绘制')
   current.ended=1;current.reason=reason;current.ticks=root.ticks;current.source_renders=root.renders
   current.shots=tonumber(root.lib.BRBSM_Read()[0].shots);assert(current.shots>0,'入口未发弹')
   return del(o)
  end
 end
 local function next_case()
  cursor=cursor+1;current=queue[cursor]
  if not current then report.passed=true;report.finished=true;done=true;report.window=AndroidSixValidation.state();save();return end
  install(current.unit.sc_group[1].card)
  ran:Seed(request.seed or 1);math.randomseed(request.seed or 1)
  lstg.var.sc_index,lstg.var.sc_group=current.index,{level,current.index}
  report.current={key=current.key,frames=0};save()
  stage.group.PracticeStart('Spell Practice@Spell Practice',true,current.machine)
 end
 local frame,render=FrameFunc,RenderFunc
 local function one()
  local ok,err=xpcall(function()
   assert(not frame(),'客户端提前退出')
   local scene=stage.current_stage
   if not queue then if scene and scene.stage_name=='menu'and scene.timer>=90 then collect();next_case()end;return end
   if not current then return end
   current.frames=current.frames+1;assert(current.frames<120000,'练习未能结束：'..current.key)
   lstg.var.cheat=true
   if scene and scene.stage_name=='Spell Practice@Spell Practice'then current.entered=true end
   if current.ended and not current.returning and not ext.pause_menu:IsKilled()then current.returning=true;ext.PushPauseMenuOrder('返回标题菜单');ext.pause_menu:FlyOut()end
   if current.entered and scene and scene.stage_name=='menu'and scene.timer>=90 then
    assert(WarChronicleTree.class==menuClass,'返回标题重复创建了原生界面类')
    assert(current.ended==1 and current.renders>0 and current.ticks>0,'未完成真实练习流程')
    assert(not IsValid(current.root),'返回标题后仍有ph3执行体')
    local remaining=0;for _,g in ipairs({GROUP.ENEMY,GROUP.ENEMY_BULLET,GROUP.ENEMY_BULLET2,GROUP.LASER})do for _ in ObjList(g)do remaining=remaining+1 end end
    assert(remaining==0,'返回标题后仍有敌机或弹幕：'..remaining)
    report.records[#report.records+1]={key=current.key,id=current.id,machine=current.machine,project=current.project,frames=current.frames,renders=current.renders,ticks=current.ticks,source_renders=current.source_renders,reason=current.reason,shots=current.shots,remaining=remaining,initialized=1,ended=1,passed=true}
    report.current=nil;save();next_case()
   elseif current.frames%600==0 then report.current.frames=current.frames;save()end
  end,debug.traceback)
  if not ok then fail(err)end;return done
 end
 function FrameFunc()for _=1,request.steps_per_draw or 16 do if one()then return true end end;return false end
 function RenderFunc()
  if done then return end
  local ok,err=xpcall(function()
   render()
   if current and current.root and IsValid(current.root)and not current.root.stopped then
    current.renders=current.renders+1
    if current.root.renders>0 then current.root.options.manual=false end
    if request.capture and not current.captured and current.root.ticks>=120 then
     plus.CreateDirectory('snapshot');Snapshot('snapshot/bsm-'..current.id..'-'..current.machine:gsub(':','-')..'.png');current.captured=true
    end
   end
  end,debug.traceback)
  if not ok then fail(err)end
 end
end
return T
