-- 项目武器接入原作每个实际命中调用；移动、死亡和雷资源继续由项目自机所有。
local Collision=NativeActorCollision or dofile('THlib/native_actor_collision.lua')
local Bullets=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local HP=dofile('mod/GAME/original/th04_low_speed_hp.lua')
local P={}
local Actor,ActorBase,Hazard
local function valid(m)return m.root and IsValid(m.root)and not m.root.stopped end
local function player_of(m)return assert(m.carrier and IsValid(m.carrier)and m.carrier,'TH04项目自机已释放')end
local function trunc(x)return x<0 and math.ceil(x)or math.floor(x)end
function P.life(m)player_of(m);return ui.RunHUD.lives()end
function P.stock(m)
    local p=player_of(m);assert(GameDrops and GameDrops.enabled(),'TH04项目资源规则未启用')
    if not lstg.var.upgrades then GameDrops.reset()end;return assert(lstg.var.upgrades.players[GameDrops.slot(p)])
end
function P.new(m)
    if not Hazard then
        Hazard=Class(object,{
            init=function(o,root)o.owner=root;o.group,o.layer,o.colli,o.bound=GROUP.GHOST,LAYER.ENEMY_BULLET,false,false;o.x,o.y=0,0 end,
            frame=function(o)if not IsValid(o.owner)or o.owner.stopped then object.RawDel(o)end end,render=function()end,
        },true)
        ActorBase=Class(enemybase,{take_damage=function(o,damage)if damage>0 then o.point.pending=o.point.pending+damage end end},true)
        Actor=Class(ActorBase,{
            init=function(o,m,point)
                enemybase.init(o,1);o.session,o.point=m,point;o.group,o.layer,o.bound,o.hide=GROUP.ENEMY,LAYER.ENEMY,false,true;P.sync_actor(o)
            end,
            frame=function(o)if not valid(o.session)or not o.point.active then object.RawDel(o)else P.sync_actor(o)end end,
            colli=function(o,shot)
                if not Collision.acceptShot(o,shot)then return end
                if shot.dmg then Damage(o,GameDrops.damage(shot.dmg,shot))end
                shot.killerenemy=o;if not shot.killflag then object.Kill(shot)end
            end,
            render=function()end,kill=function(o)if valid(o.session)and o.point.active then object.Preserve(o)end end,
        },true)
    end
    local p=player_of(m);m.project_saved={dialog=p.dialog,hide=p.hide};m.project_rows={};m.hazard=New(Hazard,m.root)
end
function P.sync_actor(o)
    local q=o.point;o.IsBoss=q.IsBoss;o.x,o.y,o.vx,o.vy=q.x/16-192,184-q.y/16,0,0;o.hp,o.maxhp=math.max(1,q.owner.hp or q.owner.boss and q.owner.boss.hp or 1),32767
    local enabled=q.active and not o.session.root.session.dialog
    o._colli=enabled;SetAttr(o,'colli',enabled)
    local profile=Collision.bind(o,q.rx/16,q.ry/16,'box',0,0,'box');profile.noDamage,profile.noContact=not enabled,true
end
function P.begin_frame(m,w)
    local p=player_of(m);m.project_counts={}
    for _,rows in pairs(m.project_rows)do for _,q in ipairs(rows)do q.active=false end end
    local x,y=trunc((p.x+192)*16),trunc((184-p.y)*16)
    w.movement.px,w.movement.py,w.movement.x,w.movement.y=w.movement.x,w.movement.y,x,y
    w.movement.vx,w.movement.vy=0,0
    w.life.invincibility=(lstg.var.cheat or(p.protect or 0)>0 or(p.death or 0)>0)and 255 or 0
    w.score.power,w.score.remaining_lives,w.score.remaining_bombs=128,math.max(0,math.min(255,P.life(m))),math.max(0,math.min(255,P.stock(m).bombs))
    m.project_life_before,m.project_bombs_before=w.score.remaining_lives,w.score.remaining_bombs
    local bomb=p._original_bomb;m.project_bomb_active=bomb and IsValid(bomb)and bomb.colli or false
    if m.project_bomb_active then Bullets.cancel(w.bullets,(bomb.x+192)*16,(184-bomb.y)*16,bomb.r*16)end
end
function P.update_player(m,w)
    local p=player_of(m)
    if w.life.hit~=0 then m.hazard.x,m.hazard.y=p.x,p.y;p.class.colli(p,m.hazard)end
    w.life.hit=0;if P.life(m)<=0 then w.game_over=true end
    return true
end
function P.damage(m,w,kind,owner,x,y,rx,ry,against)
    assert(m.project_counts,'TH04项目命中缺少帧前缀')
    local rows=m.project_rows[owner]or{};m.project_rows[owner]=rows
    local index=(m.project_counts[owner]or 0)+1;m.project_counts[owner]=index
    local q=rows[index]or{owner=owner,pending=0,remainder=0};rows[index]=q;q.IsBoss=kind=='boss'or kind=='midboss'
    q.x,q.y,q.rx,q.ry,q.active=x,y,rx,ry,true
    local amount=q.pending;q.pending=0
    if not(lstg.var.rogue_run and lstg.var.rogue_run.source_hp)then amount=amount/HP.scale end
    -- 原Shots.hittest在Bomb期间对against_boss调用除4；其它BYTE/WORD转换由原调用者执行。
    if against and m.project_bomb_active then amount=math.floor(amount/4)end
    amount=amount+q.remainder;local integer=math.floor(amount);q.remainder=amount-integer
    return{damage=integer%65536,sparks={}}
end
function P.sync(m)
    if not valid(m)then return end
    local s=m.root.session;local w=s.world;local p=player_of(m)
    if m.project_life_before~=nil then
        local gain=w.score.remaining_lives-m.project_life_before
        if gain~=0 then local _,limit=ui.RunHUD.lives();stage.current_stage.AllowMissCount=limit+gain end
        local stock=P.stock(m);stock.bombs=stock.bombs+w.score.remaining_bombs-m.project_bombs_before
    end
    m.project_life_before,m.project_bombs_before=nil,nil
    p.dialog=s.dialog~=nil or m.project_saved.dialog;p.hide=s.dialog~=nil or m.project_saved.hide
    for owner,rows in pairs(m.project_rows)do
        local alive=false
        for _,q in ipairs(rows)do
            if q.active then alive=true
                if not q.object or not IsValid(q.object)then q.object=New(Actor,m,q)end;P.sync_actor(q.object)
            elseif q.object and IsValid(q.object)then object.RawDel(q.object);q.object=nil end
        end
        if not alive then m.project_rows[owner]=nil end
    end
end
function P.stop(m)
    for _,rows in pairs(m.project_rows or{})do for _,q in ipairs(rows)do if q.object and IsValid(q.object)then object.RawDel(q.object)end end end
    if m.hazard and IsValid(m.hazard)then object.RawDel(m.hazard)end
    if m.project_saved and m.carrier and IsValid(m.carrier)then m.carrier.dialog,m.carrier.hide=m.project_saved.dialog,m.project_saved.hide end
    m.project_rows,m.hazard,m.project_saved=nil,nil,nil
end
return P
