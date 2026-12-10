-- 离线MAIN逻辑边界观察：只保留原对象池/计时/状态机，显示、对话和声音是明确空服务；不代替游戏内验收。
local W=dofile('mod/GAME/original/pc98/th02_world.lua');local F=dofile('mod/GAME/original/2/practice.lua')
local noop=function()end
for _,row in ipairs(F.cases)do if row.role=='boss'then
 local h={};for _,k in ipairs({'request','stage_begin','stage_ready','overlay_update','tile_row','page_flip','dialog','fade','stage_bonus','draw_player','save_clear','game_clear','extra_clear','key_delay','overlay_leave'})do h[k]=noop end
 h.before_frame=function(w)w.player.invincibility=203 end
 h.sample_damage=function(w,x,y,width,height)
  if row.stage==3 and row.phase==2 then if width==48 and height==48 or row.pattern>=1 then return 0 end;return 1 end
  if w.boss_active and F.phase(w)==row.phase then return 0 end;return 2
 end
 local w=W.new({stage=row.stage,rank=row.rank,shot_type=0,power=80,lives=3,bombs=3,start_bombs=3,seed=17,repair_unowned_lines=true,repair_bombs_last_frame=true},h);local s={world=w};local n=0
 while not F.matches(s,row)do W.step(w,0);n=n+1;assert(n<300000,row.id);assert(not w.completed and not w.game_over,row.id)end
 h.sample_damage=function()return 0 end;local start=w.completed_frames;local count=0
 while F.matches(s,row)and w.completed_frames-start<6000 do W.step(w,0);count=count+1;assert(count<100000,row.id)end
 print(row.id,row.boss,row.phase,row.pattern,w.completed_frames-start,F.matches(s,row)and'OBSERVED_STILL_ACTIVE'or'SOURCE_BOUNDARY');io.flush()
end end
