-- 正式RogueTen入口跨六作，使用真实项目射击结束；不改Boss HP或原作时限。
local T={}
function T.install()
 local file=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local q=DeSerialize(file:read('*a'));file:close()
 local report={run_id=q.run_id,source_fingerprint=q.source_fingerprint,records={},inventory={},passed=false,finished=false};local begun,complete,frames,current=false,false,0,nil;local plan,roots={},{};local works
 local function save()local f=assert(io.open('User/official-six-rogue.json','wb'));f:write(Serialize(report));f:close()end
 ext.Debugging=function()end;AndroidFocus=function()end;GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end;SaveResume.INTERVAL=math.huge
 cc.Director:getInstance():setAnimationInterval(1/1000)
 local input,frame,render=GetInput,FrameFunc,RenderFunc
 local function active()if not current then return end;local work=works[current.entry.level];local m=work.session.active;return m,m and m.root end
 GetInput=function()
  input();if not begun then return end
  KeyState.shoot,KeyState.spell,KeyState.slow=true,false,true;KeyState.left,KeyState.right,KeyState.up,KeyState.down=false,false,false,false
  local m,r=active();if not r or not IsValid(r)or r.stopped then return end
  local level=current.entry.level;local x,y,px,py,dx,dy
  if level<=43 then
   local s=r.scene;local a=s.boss_slots[0];if a and not a.done then x=a.world.position[1];px=player.x;py=224-player.y;dy=400-py end
  elseif level==44 then
   local a=r.runtime.manager.head;while a and a.next do a=a.next end
   if a then x=a.final_pos.pos.x;px=player.x;py=224-player.y;dy=400-py end
  else
   local s,w=r.session,r.session.world
   if level==45 then
    KeyState.shoot=frames%16>=8;if s.in_dialog or s.in_bonus or s.in_key_delay then return end
    x=w.common.shot_target_left;px=player.x+224
   elseif level==46 then
    if s.dialog then KeyState.shoot=s.script.status~='release';return end
    local b=w.midboss.actor.active and w.midboss.actor or(w.boss_name=='orange'and w.actor or w.actor.boss);x,px=b.x,w.movement.x;dy=math.min(5632,b.y+1536)-w.movement.y
   else
    if w.pending then KeyState.shoot=s.dialog.wait and s.dialog.wait.kind=='press';return end
    local b=w.c.midboss_active~=0 and w.midboss or w.boss;x,px=b.x,w.player.x;dy=math.min(5632,b.y+1536)-w.player.y
   end
  end
  if x and px then dx=x-px;local eps=level>=46 and 16 or 2;KeyState.left,KeyState.right=dx< -eps,dx>eps end
  if dy then local eps=level>=46 and 32 or 2;KeyState.up,KeyState.down=dy< -eps,dy>eps end
 end
 local function launch()
  works={[42]=TH44,[43]=TH45,[44]=TH46,[45]=TH47,[46]=TH48,[47]=TH49};local filters=RogueTen.defaultFilters();for code in pairs(filters.stages)do filters.stages[code]=false end
  for level=42,47 do filters.stages['TH'..(level+2)]=true end
  filters.difficulties.extra=true;filters.encounters.road=true;filters.cards.survival=true
  local pool,total=RogueTen.buildPool(filters);local expected=0
  for _,bucket in ipairs(pool)do
   local work=assert(works[bucket.level]);assert(#bucket.cards==#work.validation_manifest.cases,'随机卡池漏项：'..bucket.code);expected=expected+#bucket.cards;report.inventory[bucket.code]=#bucket.cards
   local function choose(pred)for _,e in ipairs(bucket.cards)do if pred(e)then plan[#plan+1]=e;return end end end
   choose(function(e)return e.kind=='road'and e.difficulty=='lunatic'end)
   choose(function(e)return e.kind=='boss'and not e.spell and not e.survival and e.difficulty=='lunatic'end)
   choose(function(e)return e.spell and not e.survival and e.difficulty=='lunatic'end)
   choose(function(e)return e.kind=='boss'and not e.survival and e.difficulty=='extra'end)
  end
  assert(total==expected and #plan==21,'六作随机分类/计划不完整');report.total=total
  for _,work in pairs(works)do for _,card in pairs(work.cards)do local previous=card.del
   card.del=function(o)
    if current then local m,r=active();if r and IsValid(r)and not r.stopped then local ended,reason=work.session.finished(r);assert(ended,'随机宿主早于原攻击结束');current.source_reason=reason;current.ticks=r.ticks;current.draws=r.draws or r.renders end end
    if previous then return previous(o)end
   end
  end end
  RogueTen.draw=function()local out={};for i,e in ipairs(plan)do out[i]=e end;return out end
  lstg.var.player_name,lstg.var.rep_player='reimu_player','Reimu';GameDebug.enabled=true;assert(RogueTen.start('single',filters));begun=true
  report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2);save()
 end
 local function finish_entry()
  if not current then return end
  assert(current.root_seen and current.source_reason and current.ticks>0 and current.draws>0,'随机条目没有完成原执行体')
  current.entry=nil;current.frames=frames-current.begin_frame;current.begin_frame=nil;current.passed=true;report.records[#report.records+1]=current;current=nil;save()
 end
 local function one()
  if complete then return true end
  local ok,err=xpcall(function()
   if begun then lstg.var.cheat=true;if player and IsValid(player)then player.protect=600 end end
   assert(not frame(),'随机检查提前退出');frames=frames+1;assert(frames<1500000,'六作随机检查超限');local scene=stage.current_stage
   if not begun then if scene and scene.stage_name=='menu'and scene.timer>=90 then launch()end;return end
   local run=lstg.var.rogue_run
   if scene and scene.stage_name==RogueTen.BATTLE then
    if run.completed>=#plan then finish_entry();stage.group.ReturnToTitle(false,0);return end
    local entry=run.encounter
    if entry and(not current or current.entry~=entry)then finish_entry();current={key=entry.key,level=entry.level,entry=entry,begin_frame=frames}end
    if current then
     local m,r=active()
     if r and IsValid(r)and not r.stopped then
      assert(run.source_hp and run.source_damage>0,'随机未接入原HP域');roots[r]=true;current.root_seen=true;current.ticks=r.ticks;current.draws=r.draws or r.renders
     end
     if frames%120==0 then report.current={key=current.key,frames=frames-current.begin_frame};save()end
    end
   elseif scene and scene.stage_name=='menu'and scene.timer>=90 and #report.records==#plan then
    for root in pairs(roots)do assert(not IsValid(root),'随机返回标题后原执行体残留')end
    assert(not PC98NativeAudio or not next(PC98NativeAudio.owners),'随机退出遗留原声音会话')
    report.current=nil;report.frames=frames;report.passed,report.finished,complete=true,true,true;save()
   end
  end,debug.traceback)
  if not ok then report.error=err;report.finished,complete=true,true;save()end;return complete
 end
 FrameFunc=function()for _=1,8 do if one()then return true end end;return false end
 RenderFunc=function()if complete then return end;local ok,err=xpcall(function()render();local m,r=active();if r and IsValid(r)and not r.stopped and r.ticks>=180 and not current.captured then plus.CreateDirectory('snapshot');Snapshot('snapshot/rogue-six-'..(#report.records+1)..'.png');current.captured=true end end,debug.traceback);if not ok then report.error=err;report.finished,complete=true,true;save()end end
end
return T
