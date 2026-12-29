-- 正式顺序入口验证原始连续关卡与自机状态，不通过改血量跳过攻击。
local T={}
function T.install()
 local f=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local q=DeSerialize(f:read('*a'));f:close()
 local r={run_id=q.run_id,source_fingerprint=q.source_fingerprint,key=q.key,machine=q.machine,chapters={},errors={}}
 local frames,started,done=0,false,false;local session,current,previous
 local function save()local o=assert(io.open('User/bsm-sequence.json','wb'));o:write(Serialize(r));o:close()end
 GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end;ext.Debugging=function()end;AndroidFocus=function()end
 SaveResume.INTERVAL=math.huge;cc.Director:getInstance():setAnimationInterval(1/1000)
 local input,frame,render=GetInput,FrameFunc,RenderFunc
 function GetInput()
  input();if not started then return end
  KeyState.shoot,KeyState.spell,KeyState.slow=true,false,true
  KeyState.left,KeyState.right,KeyState.up,KeyState.down=false,false,false,false
 end
 local function launch()
  local work=assert(q.key:match('^sp_')and TH53 or q.key:match('^hsob_')and TH52 or TH51)
  session=work.session
  local original=work.runChapter;local create=session.start
  session.start=function(...)
   local e=create(...);e.options.manual=true;return e
  end
  function work.runChapter(scene,chapter)
   assert(not current,'章节重复进入');current={name=chapter.name,difficulty=chapter.difficulty,started=frames}
   original(scene,chapter)
   local m=assert(session.active);local e=assert(m.root);local s=e.lib.BRBSM_Read()[0]
   assert(s.done~=0 and s.phases>0 and s.shots>0,'章节未按原脚本完成')
   assert((m.project==true)==(q.machine:match('^project:')~=nil),'顺序自机串用')
   assert(m.carrier==player,'顺序自机引用失效')
   assert(e.ticks>0 and e.renders>0,'章节没有实际推进与绘制')
   if previous then assert(not IsValid(previous.root),'上一章执行体未释放')end
   current.ticks=e.ticks;current.renders=e.renders;current.phases=s.phases;current.shots=s.shots
   r.chapters[#r.chapters+1]=current;previous={root=e,ticks=e.ticks,renders=e.renders};current=nil;save()
  end
  GameDebug.enabled=true;assert(OriginalSequence.start(q.key,q.machine,nil,q.chapter));started=true;save()
 end
 local function one()
  local ok,err=xpcall(function()
   if started then lstg.var.cheat=true end
   assert(not frame(),'完成之前客户端退出');frames=frames+1;assert(frames<600000,'顺序流程超时')
   local scene=stage.current_stage
   if not started then if scene and scene.stage_name=='menu'and scene.timer>=90 then launch()end;return end
   if frames%600==0 then r.current={frames=frames,chapter=current and current.name};save()end
   local run=lstg.var.sequence_run
   if run and run.finished and scene and scene.stage_name=='menu'and scene.timer>=90 then
    assert(run.won and run.completed==run.total and #r.chapters==run.total,'顺序路线未完整通关')
    if q.key=='sp_carrefour'then
     assert(#r.chapters==1 and r.chapters[1].name=='CF','Carrefour 章节错误')
    elseif q.key=='sp_extra' or q.key:match('^hsob_extra')then
     assert(#r.chapters==1 and r.chapters[1].name=='EX','Extra 章节错误')
    elseif not q.chapter then
     assert(#r.chapters==6,'正篇 应恰好通关六面')
     for index,chapter in ipairs(r.chapters)do assert(tonumber(chapter.name)==index,'正篇关卡次序错误')end
    end
    assert(previous and not IsValid(previous.root),'返回标题后遗留执行体')
    local remaining=0;for _,g in ipairs({GROUP.ENEMY,GROUP.ENEMY_BULLET,GROUP.ENEMY_BULLET2,GROUP.LASER})do for _ in ObjList(g)do remaining=remaining+1 end end
    assert(remaining==0,'返回标题后遗留敌机或弹幕')
    r.window=assert(lstg.MacWindowState)();assert(not r.window.visible and not r.window.focused and r.window.activation_policy==2,'并非真实无头模式')
    r.frames,r.remaining,r.passed,r.finished=frames,remaining,true,true;r.current=nil;done=true;save()
   end
  end,debug.traceback)
  if not ok then r.errors[#r.errors+1]=err;r.finished,r.passed,done=true,false,true;save()end
  return done
 end
 function FrameFunc()for _=1,q.steps_per_draw or 32 do if one()then return true end end;return false end
 function RenderFunc()
  if done then return end
  local ok,err=xpcall(function()
   render();local m=session and session.active;local e=m and m.root
   if e and IsValid(e)and not e.stopped and e.renders>0 then e.options.manual=false end
   if q.capture and current and e and not e.stopped and not current.captured
    and e.ticks>=600 and mask_fader.time<=0 then
    plus.CreateDirectory('snapshot');Snapshot('snapshot/bsm-sequence-'..current.name..'.png');current.captured=true
   end
  end,debug.traceback)
  if not ok then r.errors[#r.errors+1]=err;r.finished,r.passed,done=true,false,true;save()end
 end
end
return T
