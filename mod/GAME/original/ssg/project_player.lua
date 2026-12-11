-- 项目自机通过原敌机矩形命中及原Damage入口扣血，原弹池负责受弹和擦弹。
local Collision=NativeActorCollision or dofile('THlib/native_actor_collision.lua')
local A=dofile('mod/GAME/original/ssg/api.lua');local count=A.ffi.new('int[1]')
local P={};local Actor,Hazard,Base
local function trunc(v)return v<0 and math.ceil(v)or math.floor(v)end
function P.life(m)return ui.RunHUD.lives()end
function P.stock(m)
 assert(GameDrops and GameDrops.enabled(),'秋霜玉项目自机资源规则未启用')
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
 local e=m.root;local rows=e.lib.BRSSG_Enemies(count);local seen={}
 for i=0,count[0]-1 do local q=rows[i];local id=tonumber(q.index);seen[id]=true
  local o=m.actors[id]
  if o and IsValid(o)and o.source_generation~=q.generation then object.RawDel(o);o=nil end
  if not o or not IsValid(o)then o=New(Actor,m,id);m.actors[id]=o end
  o.source_generation=tonumber(q.generation)
  o.IsBoss=q.boss~=0;o.x,o.y,o.vx,o.vy=q.x/64-320,240-q.y/64,0,0
  o.hp,o.maxhp=math.max(1,tonumber(q.hp)),math.max(1,tonumber(q.hp))
  local enabled=bit.band(q.flags,4)~=0;o._colli=enabled;SetAttr(o,'colli',enabled)
  local p=Collision.bind(o,q.width/64,q.height/64,'box',0,0,'box',true);p.noContact=true;p.noDamage=not enabled
 end
 for id,o in pairs(m.actors)do if not seen[id]then if IsValid(o)then object.RawDel(o)end;m.actors[id]=nil end end
end
function P.before(m)
 local p=assert(m.carrier and IsValid(m.carrier)and m.carrier,'秋霜玉项目自机已释放');local lib=m.root.lib
 local stock=P.stock(m);m.life_before,m.bombs_before=math.max(0,math.min(255,P.life(m)-1)),math.max(0,math.min(255,stock.bombs))
 lib.BRSSG_Loadout(m.weapon,255,m.life_before,m.bombs_before,0)
 local protect=lstg.var.cheat or(p.protect or 0)>0 or(p.death or 0)>0
 local bomb=p._original_bomb;local bombing=bomb and IsValid(bomb)and bomb.colli
 lib.BRSSG_Project(1,trunc((p.x+320)*64),trunc((240-p.y)*64),(protect and 1 or 0)+(bombing and 2 or 0))
 for _,o in pairs(m.actors)do if IsValid(o)and o.pending>0 then
  local amount=o.pending;o.pending=0
  if not(lstg.var.rogue_run and lstg.var.rogue_run.source_hp)then amount=amount*P.damage_unit end
  amount=amount+o.remainder;local n=math.floor(amount);o.remainder=amount-n
  if n>0 then lib.BRSSG_Hit(o.source_index,o.source_generation,n)end
 end end
 if bombing then lib.BRSSG_Cancel(trunc((bomb.x+320)*64),trunc((240-bomb.y)*64),trunc(bomb.r*64))end
end
function P.after(m)
 local s=m.root.lib.BRSSG_State()[0];local p=m.carrier
 if m.life_before~=nil then
  local gain=tonumber(s.lives)-m.life_before
  if gain~=0 then local _,limit=ui.RunHUD.lives();stage.current_stage.AllowMissCount=limit+gain end
  local stock=P.stock(m);stock.bombs=stock.bombs+tonumber(s.bombs)-m.bombs_before
 end
 if s.project_hit>0 then m.hazard.x,m.hazard.y=p.x,p.y;p.class.colli(p,m.hazard)end
 local dead=lstg.var.dead or 0
 if dead~=m.last_dead then m.root.lib.BRSSG_Cancel(320*64,240*64,1024*64);m.last_dead=dead end
 P.sync(m)
end
function P.stop(m)
 for _,o in pairs(m.actors or{})do if IsValid(o)then object.RawDel(o)end end
 if m.hazard and IsValid(m.hazard)then object.RawDel(m.hazard)end
 if m.project_saved and m.carrier and IsValid(m.carrier)then m.carrier.dialog,m.carrier.hide=m.project_saved.dialog,m.project_saved.hide end
 m.actors,m.hazard=nil,nil
end
function P.next(m)
 -- 原始StageInit清空友方弹池并重置起点；不能把上关代理上的待结算伤害带到新关。
 for _,o in ObjList(GROUP.PLAYER_BULLET)do object.RawDel(o)end
 local s=m.root.lib.BRSSG_State()[0];local p=m.carrier
 p.x,p.y,p.vx,p.vy=s.x/64-320,240-s.y/64,0,0
 P.new(m);P.sync(m)
end
-- 由原作低速满火力标定工具写入；校验记录和标定模型见同目录说明。
P.damage_unit=dofile('mod/GAME/original/ssg/hp.lua').unit
return P
