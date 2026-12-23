local Collision=NativeActorCollision or dofile('THlib/native_actor_collision.lua')
local A=dofile('mod/GAME/original/bsm/api.lua');local count=A.ffi.new('int[1]')
local P={};local Actor,Hazard,Base
function P.life(m)return ui.RunHUD.lives()end
function P.stock(m)
 assert(GameDrops and GameDrops.enabled(),'魔宝城项目自机资源规则未启用')
 if not lstg.var.upgrades then GameDrops.reset()end
 return assert(lstg.var.upgrades.players[GameDrops.slot(m.carrier)])
end
function P.new(m)
 if not Actor then
  Base=Class(enemybase,{take_damage=function(o,damage)if damage>0 then o.pending=o.pending+damage end end},true)
  Actor=Class(Base,{
   init=function(o,m,id)enemybase.init(o,1);o.session,o.source_index=m,id;o.pending,o.remainder=0,0;o.group,o.layer,o.bound,o.hide=GROUP.ENEMY,LAYER.ENEMY,false,true end,
   frame=function(o)if not o.session.root or o.session.root.stopped then object.RawDel(o)end end,
   colli=function(o,shot)
    if not Collision.acceptShot(o,shot)then return end
    if shot.dmg then Damage(o,GameDrops.damage(shot.dmg,shot))end
    shot.killerenemy=o;if not shot.killflag then object.Kill(shot)end
   end,
   render=function()end,kill=function(o)if o.session.root and not o.session.root.stopped then object.Preserve(o)end end,
  },true)
  Hazard=Class(object,{
   init=function(o)o.group,o.layer,o.colli,o.bound=GROUP.GHOST,LAYER.ENEMY_BULLET,false,false;o.x,o.y=0,0 end,
   render=function()end,
  },true)
 end
 m.actors={};m.hazard=New(Hazard);m.project_saved={dialog=m.carrier.dialog,hide=m.carrier.hide};m.last_dead=lstg.var.dead or 0
end

function P.sync(m)
 local rows=m.root.lib.BRBSM_Targets(count);local seen={}
 for i=0,count[0]-1 do
  local q=rows[i];local id=tonumber(q.id);seen[id]=true
  local o=m.actors[id]
  if not o or not IsValid(o)then o=New(Actor,m,id);m.actors[id]=o end
  o.IsBoss=q.boss~=0;o.x,o.y,o.vx,o.vy=q.x-192,224-q.y,0,0
  o.hp,o.maxhp=math.max(1,tonumber(q.hp)),math.max(1,tonumber(q.hp))
  local enabled=q.r>0;o._colli=enabled;SetAttr(o,'colli',enabled)
  local p=Collision.bind(o,q.r,q.r,'ellipse',0,0,'ellipse',true);p.noContact=true;p.noDamage=not enabled
 end
 for id,o in pairs(m.actors)do if not seen[id]then if IsValid(o)then object.RawDel(o)end;m.actors[id]=nil end end
end
function P.before(m)
 local p=m.carrier;local lib=m.root.lib
 for _,o in pairs(m.actors)do if IsValid(o)and o.pending>0 then
  lib.BRBSM_Hit(o.source_index,o.pending);o.pending=0
 end end
 local bomb=p._original_bomb
 if bomb and IsValid(bomb)and bomb.colli then lib.BRBSM_Cancel(bomb.x+192,224-bomb.y,bomb.r)end
end
function P.after(m,s)
 local p=m.carrier
 if s.hit>0 and not lstg.var.cheat and(p.protect or 0)<=0 and(p.death or 0)<=0 then
  m.hazard.x,m.hazard.y=p.x,p.y;p.class.colli(p,m.hazard)
 end
 local dead=lstg.var.dead or 0
 if dead~=m.last_dead then m.root.lib.BRBSM_Cancel(192,224,1024);m.last_dead=dead end
 P.sync(m)
end
function P.stop(m)
 for _,o in pairs(m.actors or{})do if IsValid(o)then object.RawDel(o)end end
 if m.hazard and IsValid(m.hazard)then object.RawDel(m.hazard)end
 if m.project_saved and m.carrier and IsValid(m.carrier)then m.carrier.dialog,m.carrier.hide=m.project_saved.dialog,m.project_saved.hide end
 m.actors,m.hazard=nil,nil
end
return P
