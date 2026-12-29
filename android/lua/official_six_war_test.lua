-- 由tools/official-six/export_android_diagnostics.py生成，来源macos/lua/official_six_war_test.lua；实际安卓运行，不伪造Mac窗口状态。
-- 正式战记首轮38战；不删除Boss、不改HP或原攻击时限。
local T={}
function T.install()
 local f=assert(io.open('User/official-six-request.json','rb'));local q=DeSerialize(f:read('*a'));f:close()
 local levels={[11]=42,[12]=43,[16]=44,[2]=45,[4]=46,[5]=47};if q.game==100 then levels[100]=48 elseif q.game==101 then levels[101]=49 elseif q.game==102 then levels[102]=50 elseif q.game==103 then levels[103]=51 end;local level=q.game==0 and 0 or assert(levels[q.game]);local games={};for game,index in pairs(levels)do games[index]=game end;local cases={}
 local report={run_id=q.run_id,source_fingerprint=q.source_fingerprint,game=q.game,records={},passed=false,finished=false}
 -- 有效对象由引擎对象表强引用；这里只追踪身份，不为已回收的世界延长Lua生命周期。
 local begun,complete,frames,current,returning=false,false,0,nil,false;local roots=setmetatable({},{__mode='k'});local work
 local enemy16=dofile('mod/GAME/original/16/enemy_manager.lua')
 local function save()local out=assert(io.open('User/official-six-war.json','wb'));out:write(Serialize(report));out:close()end
 local function active()
  if q.game==0 then local run=lstg.var.rogue_run;local entry=run and run.encounter;level=entry and entry.level or 0;work=GameContent.ports[level]end
  local m=work and work.session.active;return m,m and m.root
 end
 local function fail(err)report.error=tostring(err);report.failed_entry=current;report.finished,complete=true,true;save()end
 ext.Debugging=function()end;AndroidFocus=function()end;GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end;SaveResume.INTERVAL=math.huge
 cc.Director:getInstance():setAnimationInterval(1/1000)
 local input,frame,render=GetInput,FrameFunc,RenderFunc
 GetInput=function()
  input();if not begun then return end
  KeyState.shoot,KeyState.spell,KeyState.slow=true,false,true;KeyState.left,KeyState.right,KeyState.up,KeyState.down=false,false,false,false
  local m,r=active();if not current or not r or not IsValid(r)or r.stopped then return end
  local x,px,dy
  if level<=43 then local a=r.scene.boss_slots[0];if a and not a.done then x,px=a.world.position[1],player.x;dy=400-(224-player.y)end
  elseif level==44 then
   local runtime=r.runtime;local target
   for _,phase in ipairs(runtime.phase_history)do if not phase.finished then local a=enemy16.find(runtime.manager,phase.enemy)
    if a and a.id==phase.enemy and(not target or a.own_boss_id==0)then target=a end
   end end
   if target then x,px=target.final_pos.pos.x,runtime.player.pos.x;dy=400-runtime.player.pos.y end
  elseif level==49 or level==50 or level==51 then
   local n=require('ffi').new('int[1]');local rows=r.lib.BRBSM_Targets(n)
   for i=0,n[0]-1 do if rows[i].boss~=0 and rows[i].r>0 then x,px=rows[i].x-192,player.x;dy=400-(224-player.y);break end end
  elseif level==48 then
   local a=work.session.practice.target(r.lib,0,current.ssg_slot)or work.session.practice.target(r.lib)
   if a then x,px=a.x/64-320,player.x;dy=430-(240-player.y)end
  else
   local s,w=r.session,r.session.world
   if level==45 then KeyState.shoot=frames%16>=8;if s.in_dialog or s.in_bonus or s.in_key_delay then return end;x,px=w.common.shot_target_left,player.x+224;dy=352-w.player.y
   elseif level==46 then
    if s.dialog then KeyState.shoot=s.script.status~='release';return end
    local a=w.midboss.actor.active and w.midboss.actor or(w.boss_name=='orange'and w.actor or w.actor.boss)
    x,px,dy=a.x,w.movement.x,math.min(5632,a.y+1536)-w.movement.y
   else
    if w.pending then KeyState.shoot=s.dialog.wait and s.dialog.wait.kind=='press';return end
    local a=w.c.midboss_active~=0 and w.midboss or w.boss;x,px,dy=a.x,w.player.x,math.min(5632,a.y+1536)-w.player.y
   end
  end
  local ax,ay=RogueAffixes.touchDelta(1,1,player)
  if x and px then local d=(x-px)*(ax<0 and -1 or 1);local eps=level>=46 and level<48 and 16 or 2;KeyState.left,KeyState.right=d< -eps,d>eps end
  if dy then local d=dy*(ay<0 and -1 or 1);local eps=level>=46 and level<48 and 32 or 2;KeyState.up,KeyState.down=d< -eps,d>eps end
 end
 local function launch()
  work=GameContent.ports[level];local selected={}
  for game,index in pairs(levels)do if q.game==0 or game==q.game then selected[#selected+1]=assert(GameContent.ports[index]);cases[index]=(game==101 or game==102 or game==103) and GameContent.ports[index].session.practice.by_id or dofile('mod/GAME/original/'..(game==100 and'ssg'or game)..'/practice.lua').by_id end end
  local filters=RogueTen.defaultFilters('affixed')
  for code in pairs(filters.stages)do filters.stages[code]=false end;for game,index in pairs(levels)do if q.game==0 or game==q.game then filters.stages['TH'..(index+2)]=true end end
  filters.cards.survival=true;filters.rules.disable_tech=true
  if q.suite then
   local ids={};for id in pairs(RogueAffixes.terms)do ids[#ids+1]=id end;table.sort(ids);assert(#ids==33)
   local sets={};for i,id in ipairs(ids)do sets[i]={id}end
   sets[34]={'bullet_fast','giant_bullets','black_bullets','chaos'}
   sets[35]={'bullet_slow','giant_bullets','white_bullets','delay_barrier'}
   sets[36]={'hp_more','power_less','immortal','bomb_seal'}
   sets[37]={'hp_less','power_more','reverse_xy','slippery'}
   sets[38]={'delay_barrier','chaos','laser_array_4','poor_visibility_3'}
   RogueAffixes.draw=function(_,index)local out={};for i,id in ipairs(assert(sets[index]))do out[i]=id end;return out end
  end
  if q.tags then RogueAffixes.draw=function()local out={};for i,id in ipairs(q.tags)do assert(RogueAffixes.terms[id]);out[i]=id end;return out end end
  for _,selectedWork in ipairs(selected)do for _,card in pairs(selectedWork.cards)do local previous=card.del
   if q.game==100 or q.game==101 or q.game==102 or q.game==103 then local init=card.init;card.init=function(o)init(o);assert(work.session.active.project,'战记没有使用项目自机');local root=o.ssg_root or o.bsm_root;root.options.manual=true end end
   card.del=function(o)
    local _,r=active()
    if current and r and IsValid(r)and not r.stopped then
     local ended,reason=work.session.finished(r);assert(ended,'战记宿主早于原攻击结束')
     current.source_reason,current.ticks,current.draws=reason,r.ticks,r.draws or r.renders
    end
    if previous then return previous(o)end
   end
  end
  end
  math.randomseed(q.seed);ran:Seed(q.seed);assert(RogueTen.start('affixed',filters));begun=true
  report.window=AndroidSixValidation.state();save()
 end
 local function damage_probe(m,r)
  if not current or current.damage_probe or not RogueAffixes.enabled()then return end
  for _,group in ipairs({GROUP.ENEMY,GROUP.NONTJT})do for _,o in ObjList(group)do
   local native=o.original11_actor or(o.session==m and(o.actor or o.point or o.source_index~=nil))
   if native and o.IsBoss and o._hp_growth_source then
    local target,key,rows
    if o.original11_actor then target,key=o.original11_actor,'pending_damage'
    elseif o.actor then rows=o.actor.project_pending;o.actor.project_pending=rows or{};target,key=o.actor.project_pending,o.point
    elseif o.source_index~=nil then target,key=o,'pending'
    else target,key=o.point,'pending'end
    local old=target[key];local amount=GameDrops.damage(10,player)
    local want=amount*RogueAffixes.damageRate(o)*(o._hp_growth_source_rate or 1)/GameHPScale.targetFactor(o)
    Damage(o,amount);local actual=(target[key]or 0)-(old or 0);target[key]=old
    if o.actor and not rows then o.actor.project_pending=nil end
    assert(math.abs(actual-want)<1e-7*math.max(1,math.abs(want)),'原Boss伤害单位/HP倍率/不死词条不一致')
    current.damage_probe={applicable=true,input=amount,actual=actual,expected=want,hp_rate=RogueAffixes.hpRate,power_rate=RogueAffixes.powerRate,immortal=RogueAffixes.immortal,boss=true}
    return
   end
  end end
 end
 local function finish_entry()
  if not current then return end
  assert(current.root_seen and current.source_reason and current.ticks>0 and current.draws>0,'战记条目缺少完整原执行体')
  if not current.damage_probe then
   assert(current.script_phase or current.survival,'可受伤阶段缺少原Boss伤害探针：'..current.key)
   current.damage_probe={applicable=false,reason='原脚本自结束/耐久阶段没有Boss受伤代理'}
  end
  current.frames=frames-current.begin_frame;current.begin_frame=nil;current.passed=true;report.records[#report.records+1]=current;current=nil;save()
 end
 local function one()
  if complete then return true end
  local ok,err=xpcall(function()
   if begun then lstg.var.cheat=true;if level>=45 and player and IsValid(player)then player.protect=600 end end
   assert(not frame(),'战记检查提前退出');frames=frames+1;assert(frames<1500000,'战记检查超限')
   if level==42 then for _,o in ObjList(GROUP.ENEMY_BULLET)do local b=o.original11_bullet
    if b and b.state~=0 then assert(not o._affix_chaos and math.abs(o.x-b.x)<1e-4 and math.abs(o.y-(224-b.y))<1e-4,'TH11隐藏载体与原生弹池坐标不一致')end
   end end
   local scene,run=stage.current_stage,lstg.var.rogue_run
   if not begun then if scene and scene.stage_name=='menu'and scene.timer>=90 then launch()end;return end
   if scene.stage_name==RogueTen.modes.affixed.battle then
    assert(run.mode=='affixed'and lstg.var.player_name=='reimu_player','没有进入正式战记/固定灵梦')
    if not report.route then
     assert(#run.cards==38);report.route={};report.seed=run.seed
     for i,e in ipairs(run.cards)do assert(q.game==0 and games[e.level]or e.level==level);report.route[i]={key=e.key,cardId=e.cardId,kind=e.kind,spell=e.spell,stage=e.stage}end
    end
    if current and run.completed>=current.index then finish_entry()end
    if run.endless_choice then assert(run.completed==38 and run.cleared);run.endless_choice.answer=1 end
    local entry=run.encounter
    if entry and run.current>run.completed and(not current or current.index~=run.current)then
     assert(not current,'上一个战记条目未结束');current={index=run.current,key=entry.key,cardId=entry.cardId,level=entry.level,begin_frame=frames,tags={}}
     local case=assert(cases[entry.level][entry.cardId]);current.script_phase,current.survival,current.game=case.script_phase,case.survival,games[entry.level];current.ssg_slot=case.slot and case.slot>=0 and case.slot or nil
    end
    if current then
     if run.affixes then for i,id in ipairs(run.affixes.rows)do current.tags[i]=id end;current.affixes_active=current.affixes_active or run.affixes.active end
     local m,r=active();if r and IsValid(r)and not r.stopped then
      damage_probe(m,r)
      assert(run.source_hp and run.source_damage>0,'战记没有使用原作HP域');roots[r]=true;current.root_seen=true
      assert(frames-current.begin_frame<120000,'单张战记原作攻击超限')
     end
     if frames%240==0 then report.current={index=current.index,key=current.key,frames=frames-current.begin_frame};save()end
    end
   elseif scene.stage_name==RogueTen.modes.affixed.result then
    finish_entry();assert(#report.records==38 and run.cleared and run.finished,'战记没有正常完成首轮')
    report.native_stats=NativeRogueAffixes.stats[q.game]
    if q.game==0 then
     report.native_stats={};local seen={};for _,row in ipairs(report.records)do seen[row.game]=true end
     for game in pairs(levels)do
      local stats=NativeRogueAffixes.stats[game];assert(seen[game]and stats and stats.moves>0,'六作混合路线没有实际执行该作')
      report.native_stats[tostring(game)]=stats -- JSON对象键必须是字符串，不能把作品号写成稀疏数组。
     end
    else
     assert(report.native_stats and report.native_stats.moves>0,'原生弹池没有实际运行')
     if q.suite then for _,key in ipairs({'scaled','chaos','giants','tints'})do assert(report.native_stats[key]>0,'专项未实际执行：'..key)end end
    end
    report.completed,report.tech_earned=run.completed,run.tech_earned
    if not returning and scene.timer>=90 then returning=true;stage.group.ReturnToTitle(false,0)end
   elseif returning and scene.stage_name=='menu'and scene.timer>=90 then
    for r in pairs(roots)do assert(not IsValid(r),'战记返回标题后原执行体残留')end
    assert(not next(NativeRogueAffixes.pending),'战记退出残留原生混沌偏移')
    assert(not PC98NativeAudio or not next(PC98NativeAudio.owners),'战记退出遗留原声音会话')
    assert(RogueAffixes.bulletRate==1 and RogueAffixes.hpRate==1 and not RogueAffixes.chaos,'战记退出词条状态残留')
    report.current=nil;report.frames=frames;report.passed,report.finished,complete=true,true,true;save()
   end
  end,debug.traceback)
  if not ok then fail(err)end;return complete
 end
 FrameFunc=function()for _=1,((q.game==101 or q.game==102 or q.game==103) and q.steps_per_draw or 8)do if one()then return true end end;return false end
 RenderFunc=function()
  if complete then return end
  local ok,err=xpcall(function()render();local _,r=active()
   if (q.game==100 or q.game==101 or q.game==102 or q.game==103)and r and IsValid(r)and not r.stopped and r.renders>0 then r.options.manual=false end
   if current and r and IsValid(r)and not r.stopped and r.ticks>=180 and not current.captured then
    plus.CreateDirectory('snapshot');Snapshot('snapshot/war-six-'..q.game..'-'..current.index..'.png');current.captured=true
   end
  end,debug.traceback);if not ok then fail(err)end
 end
end
return T
