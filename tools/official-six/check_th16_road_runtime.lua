-- TH16真实道中逻辑诊断；伤害/碰撞固定为零、物品工厂和HUD等为显式记录边界，不含游戏内验收。
local chapter=assert(tonumber(arg[1]));assert(chapter>=1 and chapter<=7)
local full=arg[2]=='full';assert(arg[2]==nil or full,'TH16逻辑诊断模式未知')
local file=string.format('st%02d',chapter)
local stop,frame,items,signals,std={},0,0,0,nil
local M=dofile('mod/GAME/original/16/enemy_manager.lua')
local ANM=dofile('mod/GAME/original/16/anm_manager.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local STD=dofile('mod/GAME/original/16/stage_script.lua')
local Mesh=dofile('mod/GAME/original/16/mesh.lua')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local Bullets=dofile('mod/GAME/original/16/bullets.lua')
local safe,unsafe=R.new(12345),R.new(456)
local speed=1
local w={difficulty=chapter==7 and 4 or 3,rank=0,chapter=0,enemies_spawned_in_chapter=0,enemies_destroyed_in_chapter=0,
 player={pos={x=0,y=400,z=0},state=1,damage_multiplier=1,flags=0},gui={},
 spell={flags=0,bonus=0,time={current=0}},main_bomb={in_use=0},subseason_bomb={in_use=0},
 power=400,max_power=400,season_power=0,max_season_power=1140,replay_mode=0,new_game_started=1,
 spell_id=-1,miss_count=0,subseason=0,character=0,subshot=0,stage_num=chapter}
local Fog=dofile('mod/GAME/original/16/fog.lua')
local h={random=safe,safe_random=safe,unsafe_random=unsafe,scale=function()return speed end,set_scale=function(n)speed=n end,
 camera_delta=function()return std and std.position_delta or{0,0,0}end,set_chapter=function(n)w.chapter=n end,
 damage_at=function()return 0,0 end,contact_circle=function()return 0 end,contact_rect=function()return 0 end,
 update_fog=function(a)Mesh.enemy(a,speed)end,delete_fog=function(a)Fog.clear_enemy(a)end,
 sound=function()end,command=function(a,v,row)error('对象指令未实现：'..row.op..' '..v.name..' '..v.pc)end}
local Stage=dofile('mod/GAME/original/16/stage.lua')
local Generated=dofile('mod/GAME/original/16/anm_generated.lua')
h.allocate_vertices=Generated.allocate
h.update_vertices=function(v)Generated.update(v,{screen_scale=1,game_origin={224,16},hud_origin={224,16}})end
h.camera_variable=function(id)return Stage.camera_variable(std,id)end
local mesh_host={mesh_context={origin={224,16},width=640,height=480,arcade_x=32}}
mesh_host.mesh_create=function(mesh)Fog.attach(mesh,w.animations,function()error('逻辑诊断不可绘制网格')end)end
local Effects=dofile('mod/GAME/original/16/effects.lua');local effects
h.effect_new=function(v,kind)Effects.init(effects,v,kind)end
h.on_tick=function(v,scale)return Effects.tick(effects,v,scale)end
h.on_interrupt=function(v,event)return Effects.interrupt(effects,v,event,speed)end
h.on_destroy=function(v)return Effects.destroy(effects,v)end
w.animations=ANM.new(h);effects=Effects.new(w.animations,safe)
std=Stage.new(file,{animations=w.animations,scale=h.scale,unsafe_random=unsafe,spell_active=function()return require('bit').band(w.spell.flags,1)~=0 end,
 mesh_context=mesh_host.mesh_context,mesh_create=mesh_host.mesh_create,release_mesh=Fog.release})
h.std_jump=function(label)Stage.signal(std,label)end
local CancelItems=dofile('mod/GAME/original/16/cancel_items.lua')
local m,pool,lasers
local LaserManager=dofile('mod/GAME/original/16/laser_manager.lua')
local LaserLine=dofile('mod/GAME/original/16/laser_line.lua')
local LaserInfinite=dofile('mod/GAME/original/16/laser_infinite.lua')
local LaserCurve=dofile('mod/GAME/original/16/laser_curve.lua')
local LaserBeam=dofile('mod/GAME/original/16/laser_beam.lua')
local LaserPackets=dofile('mod/GAME/original/16/laser_packets.lua')
local LaserVisuals=dofile('mod/GAME/original/16/laser_visuals.lua')
local CollisionGeometry=dofile('mod/GAME/original/16/collision_geometry.lua')
local function item()items=items+1 end
pool=Bullets.new({animation=ANM.bullet_service(w.animations),random=safe,aim=function(p)return math.atan2(w.player.pos.y-p.y,w.player.pos.x-p.x)end,
 bounce_size=function()return{0,0}end,protect_range=function()return m.et_protect_range end,
 player_position=function()return w.player.pos end,collision=function()return 0 end,cancel_sound=71,
 event=function(name,...)
  if name=='spawn'or name=='update'or name=='delete'or name=='sound'then return end
  if name=='cancel_items'then local b,mode=...;CancelItems.emit(pool,w,{b.x,b.y,b.z},mode,safe,item);return end
  if name=='cancel_effect'then local b,id=...;ANM.create(w.animations,'bullet',id,{b.x,b.y,b.z},0,-1);return end
  if name=='laser_line'or name=='laser_infinite'then local r=...;local kind=name=='laser_line'and 0 or 1;local p,s=LaserPackets.from_transform(kind,r);h.laser_spawn(kind,p,s);return end
  error('探针未实现子弹事件：'..name)
 end})
local laser_host={types={[0]=LaserLine,[1]=LaserInfinite,[2]=LaserCurve,[3]=LaserBeam},visuals=LaserVisuals.new(w.animations),sound=h.sound,scale=h.scale,
 aim=function(p)return math.atan2(w.player.pos.y-p.y,w.player.pos.x-p.x)end,contact=function()return 0 end,player_position=function()return w.player.pos end,
 segment_intersection=CollisionGeometry.segment,line_intersection=CollisionGeometry.line,
 emit=function(r,s)Bullets.emit(pool,r,s,speed)end,
 cancel_items=function(p,mode)CancelItems.emit(pool,w,{p.x,p.y,p.z},mode,safe,item)end,
 cancel_effect=function(script,p,tracked)local v=ANM.create(w.animations,'bullet',script,{p.x,p.y,p.z},0,-1,false);if tracked then Effects.track(effects,v)end end}
lasers=LaserManager.new(laser_host)
laser_host.boss=function(index)return M.boss(m,index)end
h.laser_spawn=function(kind,p,s)return LaserManager.spawn(lasers,kind,p,s)end;laser_host.spawn=h.laser_spawn
h.laser_find=function(id)return LaserManager.find(lasers,id)end
local Drops=dofile('mod/GAME/original/16/drops.lua')
h.death_animation=function(a,index,script,angle,tracked)
 local p=a.final_pos.pos;local visual=ANM.create(w.animations,m.archives[index],script,{p.x,p.y,p.z},angle,3,false);if tracked then Effects.track(effects,visual)end
end
h.drop_items=function(a)Drops.all(a.drops,a.final_pos.pos,safe,item)end
h.stage_logo=function()ANM.create(w.animations,file..'logo',0,nil,0,-1,false)end
h.emit=function(a,record,strings)Bullets.emit(pool,record,strings,speed)end
h.bullet_pool=function()return pool end
h.cancel_lasers_radius=function(...)return LaserManager.cancel_radius(lasers,...)end
h.fog=function(a,radius,color)Fog.set_enemy(a,radius,color,mesh_host)end
h.life_marker=function(boss,index,ratio,color)w.gui.markers=w.gui.markers or{};w.gui.markers[boss..':'..index]={ratio,color}end
h.dialogue=function(id)
 if full then if id==1 then error(stop)end;assert(id==0 or id==2,'未覆盖的完整关卡对话：'..id);return end
 if id==0 then error(stop)end
 assert(chapter==7 and id==2,'未覆盖的对话边界：'..id) -- EX中Boss对话作为显式跳过边界。
end
h.clear_bullets=function()Bullets.clear_all(pool,speed)end
h.cancel_lasers=function()return LaserManager.cancel_all(lasers)end
h.clear_lasers=function(...)return LaserManager.clear_all(lasers,...)end
h.cancel_rectangle=function(pos,size,angle)return LaserManager.cancel_rectangle(lasers,pos,{x=size[1],y=size[2],z=0},angle)end
h.track_animation=function(v)return Effects.track(effects,v)end
h.stage_fog=function(...)STD.set_sky(std,...)end
h.screen_shake=function()signals=signals+1 end -- 记录边界，未模拟抖动像素/位移。
h.repopulate_options=function()w.probe_options_requests=(w.probe_options_requests or 0)+1 end
h.update_season_gauge=function()w.probe_gauge_requests=(w.probe_gauge_requests or 0)+1 end
if full then h.on_transition=function(a,name,reason)print('TH16_PHASE',frame,a.id,name,tostring(reason))end end
m=M.new(M.load(file),w,h)
local Spell=dofile('mod/GAME/original/16/spell.lua')
local records={}
local spell=Spell.new(w.animations,{boss=function(index)return M.boss(m,index)end,archive=function(index)return assert(m.archives[index])end,
 record_attempt=function(id,name)records[id]=records[id]or{attempts=0,captures=0};records[id].attempts=records[id].attempts+1 end,
 record_capture=function(id)records[id].captures=records[id].captures+1 end,
 format_name=function(v,name)v.probe_name=name end,timer_signal=function(event)w.gui.timer_event=event end,
 sound=h.sound,stage_visible=function(shown)w.stage_visible=shown end,
 add_score=function(amount)w.probe_score_request=(w.probe_score_request or 0)+amount end,
 notice=function(value,kind)w.gui.notice={value,kind}end})
w.spell=spell;h.spell_start=function(id,name,time,boss)
 Spell.start(spell,w,id,name,time,boss);if full then print('TH16_SPELL',frame,id,time,boss,name)end
end
h.spell_end=function()Spell.finish(spell,w)end
m.services.spell_start=h.spell_start;m.services.spell_end=h.spell_end
m.services.hide_boss_effect=function()Spell.hide_boss_effect(spell)end
local ok,why=pcall(function()
 M.spawn(m,'main')
 for n=1,full and(chapter==7 and 120000 or 60000)or 50000 do
  frame=n;Stage.update(std);M.update(m);LaserManager.update(lasers,speed);Bullets.update(pool,speed,false);Spell.tick(spell,w,speed);Effects.update(effects);ANM.update(w.animations,false,false)
 end
end)
if ok or why~=stop then error(ok and '未抵达原始518('..(full and 1 or 0)..')对话边界' or why)end
print(full and'TH16_STAGE'or'TH16_ROAD',chapter,frame,pool.emitted,items,safe.seed,safe.calls,unsafe.seed,unsafe.calls,signals,m.next_enemy_id-1)
M.stop(m);LaserManager.stop(lasers);Stage.stop(std);ANM.stop(w.animations)
assert(not m.first and lasers.count==0 and w.animations.owned==0,'逻辑诊断未回收')
