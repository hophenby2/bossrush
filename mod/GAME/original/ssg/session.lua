local E=dofile('mod/GAME/original/ssg/engine.lua');local F=E.practice
local Project=dofile('mod/GAME/original/ssg/project_player.lua')
local Audio=dofile('mod/GAME/original/ssg/audio.lua')
local M={engine=E,practice=F,project=Project};local Carrier
local function live(m)return m and m.root and IsValid(m.root)and not m.root.stopped end
local function sync(m)
 if not live(m)then return end
 local s=m.root.lib.BRSSG_State()[0];local v=lstg.var
 v.score,v.graze=tonumber(s.score),tonumber(s.graze)
 if m.project then m.state.life,m.state.power,m.state.bombs=Project.life(m)-1,255,Project.stock(m).bombs;return end
 m.state.life,m.state.power,m.state.bombs=s.gameover~=0 and-1 or tonumber(s.lives),tonumber(s.power),tonumber(s.bombs)
 v.lifeleft,v.power,v.bomb=m.state.life,m.state.power,m.state.bombs
 local o=m.carrier;if o and IsValid(o)then o.x,o.y,o.vx,o.vy=s.x/64-320,240-s.y/64,0,0;o.death=s.invincible>=150 and 90 or 0;o.a,o.b=2,2 end
end
function M.spawn(state)
 assert(NativePlayers.enabled(lstg.var,48),'秋霜玉原作自机尚未配置')
 if M.active then M.stop();M.active=nil end
 if not Carrier then Carrier=Class(object,{
  init=function(o,m)o.session=m;o.group,o.layer,o.colli,o.bound=GROUP.PLAYER,LAYER.PLAYER,false,false;o.x,o.y,o.vx,o.vy=0,-176,0,0;o.a,o.b,o.protect,o.nextspell,o.death,o.slow=2,2,0,0,0,0;o.dialog,o.lock=false,false end,
  frame=function(o)if M.active~=o.session then object.RawDel(o)else sync(o.session)end end,
  render=function()end,del=function(o)if M.active==o.session then M.stop();M.active=nil end end,
 },true)end
 local machine=assert(NativePlayers.machine(48,lstg.var.native_player_id));local m={state=state,weapon=machine.weapon}
 m.carrier=New(Carrier,m);m.carrier.name=machine.name;M.active=m;player,lstg.player=m.carrier,m.carrier;return m.carrier
end
function M.start(case,options)
 options=options or{};local m=M.active
 if m and(m.carrier~=player or not IsValid(m.carrier))then M.stop(m);M.active=nil;m=nil end
 if not m then
  assert(player and IsValid(player),'秋霜玉项目自机尚未生成');m={project=true,carrier=player,weapon=0,state={power=255}};M.active=m
  m.state.life,m.state.bombs=Project.life(m)-1,Project.stock(m).bombs
 end
 if options.continuous and live(m)and m.continuous and m.case.stage+1==case.stage then
  if m.project then Project.stop(m)end
  E.next(m.root,case);m.case=case
  if m.project then Project.next(m)end
  return m.root
 end
 M.stop(m);m.case,m.continuous=case,options.continuous==true
 local services={
  should_run=function(e)return options.continuous and e.lib.BRSSG_State()[0].ended==0 or not options.continuous and not F.finished(e.lib,case)end,
  before_step=function(e,keys,invincible)
   if m.project then Project.before(m);return 0,invincible end
   local o=m.carrier
   if o and IsValid(o)then
    o.slow=KeyIsDown('slow')and 1 or 0
    if(o.protect or 0)>0 then invincible=true;o.protect=o.protect-1 end
    if o.dialog or o.lock then keys=0 end
   end
   return keys,invincible
  end,
  after_step=function()if m.project then Project.after(m)end;sync(m)end,
  stop=function()if m.project then Project.stop(m)end end,
 }
 local root=E.create({stage=case.stage,rank=case.rank,weapon=options.continuous and m.weapon or case.prefix_weapon or 0,seed=options.continuous and ran:Int(0,2147483647)or 1,project=m.project},services)
 m.root=root
 if not m.project then root.touch_motion=dofile('mod/GAME/original/native_touch.lua').bind(m.carrier,64,320,240,root)end
 if not options.continuous then root.preroll=F.prepare(root.lib,case)end
 root.lib.BRSSG_Loadout(m.weapon,m.state.power,math.max(0,m.state.life),m.state.bombs,1)
 E.affixes.start(root)
 Audio.start(root)
 if m.project then Project.new(m);Project.sync(m)end
 sync(m);return root
end
function M.finished(root)
 if M.active and M.active.continuous then return root.lib.BRSSG_State()[0].ended~=0,'clear'end
 return F.finished(root.lib,assert(M.active and M.active.case))
end
function M.stop(m)
 m=m or M.active;if not m then return end
 if live(m)then sync(m);E.stop(m.root)end;m.root=nil
end
return M
