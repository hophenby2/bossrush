-- 项目自机拥有移动/死亡/资源；原敌机和Boss每次实际hittest仍决定伤害消费时机。
local Collision=NativeActorCollision or dofile('THlib/native_actor_collision.lua')
local HP=dofile('mod/GAME/original/th02_low_speed_hp.lua')
local bit=require('bit')
local P={};local Actor,ActorBase,Hazard
local function valid(m)return m.root and IsValid(m.root)and not m.root.stopped end
local function player_of(m)return assert(m.carrier and IsValid(m.carrier)and m.carrier,'TH02项目自机已释放')end
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
function P.life(m)player_of(m);return ui.RunHUD.lives()end
function P.stock(m)
    local p=player_of(m);assert(GameDrops and GameDrops.enabled(),'TH02项目资源未启用')
    if not lstg.var.upgrades then GameDrops.reset()end;return assert(lstg.var.upgrades.players[GameDrops.slot(p)])
end
function P.sync_actor(o)
    local q=o.point;o.IsBoss=q.IsBoss;o.x,o.y,o.vx,o.vy=q.x-224,200-q.y,0,0;o.hp,o.maxhp=32767,32767
    local enabled=q.active and not o.session.project_dialog;o._colli=enabled;SetAttr(o,'colli',enabled)
    local profile=Collision.bind(o,q.rx,q.ry,'box',0,0,'box');profile.noDamage,profile.noContact=not enabled,true
end
function P.new(m)
    if not Actor then
        Hazard=Class(object,{init=function(o,root)o.owner=root;o.group,o.layer,o.colli,o.bound=GROUP.GHOST,LAYER.ENEMY_BULLET,false,false end,
            frame=function(o)if not IsValid(o.owner)or o.owner.stopped then object.RawDel(o)end end,render=function()end},true)
        ActorBase=Class(enemybase,{take_damage=function(o,n)if n>0 then o.point.pending=o.point.pending+n end end},true)
        Actor=Class(ActorBase,{
            init=function(o,m,q)enemybase.init(o,1);o.session,o.point=m,q;o.group,o.layer,o.bound,o.hide=GROUP.ENEMY,LAYER.ENEMY,false,true;P.sync_actor(o)end,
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
function P.begin_frame(m,w)
    local p=player_of(m);m.project_counts={}
    for _,rows in pairs(m.project_rows)do for _,q in ipairs(rows)do q.active=false end end
    local lives,bombs=P.life(m)-1,P.stock(m).bombs
    local lives_changed,bombs_changed=w.player.lives~=lives,w.player.bombs~=bombs
    w.player.power,w.player.lives,w.player.bombs=80,lives,bombs
    if lives_changed then w.sink('hud_lives')end;if bombs_changed then w.sink('hud_bombs')end
    w.player.invincibility=(lstg.var.cheat or(p.protect or 0)>0 or(p.death or 0)>0)and 203 or 0
    m.project_lives_before,m.project_bombs_before=w.player.lives,w.player.bombs
end
function P.controls(m,w)
    local p=player_of(m);local q=w.player;q.x,q.y=trunc(p.x+208),trunc(176-p.y)
    for page=0,1 do q.pos[page].x,q.pos[page].y=q.x,q.y;q.option[page].x,q.option[page].y=q.x-16,q.y+16 end
    local bomb=p._original_bomb
    if bomb and IsValid(bomb)and bomb.colli and bomb~=m.project_bomb then
        m.project_bomb=bomb;local stock=q.bombs;q.bombs=stock+1
        m.root.session.world.host.bomb();q.bombs=stock
    end
    return true
end
function P.update_player(m,w)
    local p=player_of(m);if w.player.hit~=0 and w.player.invincibility==0 and not w.player.bomb_invincible then m.hazard.x,m.hazard.y=p.x,p.y;p.class.colli(p,m.hazard)end
    w.player.hit=0;if P.life(m)<=0 then w.game_over=true end;return true
end
function P.damage(m,w,x,y,width,height,owner)
    assert(m.project_counts,'TH02项目命中缺少原逻辑帧前缀');owner=assert(owner,'TH02项目命中缺少原对象所有者')
    local rows=m.project_rows[owner]or{};m.project_rows[owner]=rows;local index=(m.project_counts[owner]or 0)+1;m.project_counts[owner]=index
    local q=rows[index]or{owner=owner,pending=0,remainder=0};rows[index]=q;q.IsBoss=not w.in_enemies;q.x,q.y,q.rx,q.ry,q.active=x+(width-8)/2,y-8+height/2,(width+8)/2,height/2,true
    local amount=q.pending;q.pending=0;if not(lstg.var.rogue_run and lstg.var.rogue_run.source_hp)then amount=amount/HP.scale end
    amount=amount+q.remainder;local integer=math.floor(amount);q.remainder=amount-integer
    if w.context.bombing and bit.band(w.context.stage_frame%256,w.player.shots.bomb_mask)==0 then
        local rate=RogueAffixes and RogueAffixes.damageRate(q)or 1
        local factor=GameHPScale and GameHPScale.targetFactor(q.object)or 1
        local damage=rate/factor+(q.bomb_remainder or 0);local whole=math.floor(damage);q.bomb_remainder=damage-whole;integer=integer+whole
    end
    integer=integer%65536
    w.score.delta=math.floor(w.score.delta/65536)*65536+(w.score.delta%65536+integer)%65536
    if w.in_enemies then w.enemies.score_delta=w.score.delta%4294967296 end
    return integer
end
function P.sync(m)
    if not valid(m)then return end;local s,w=m.root.session,m.root.session.world;local p=player_of(m)
    if m.project_lives_before~=nil then local gain=w.player.lives-m.project_lives_before
        if gain~=0 then local _,limit=ui.RunHUD.lives();stage.current_stage.AllowMissCount=limit+gain end
        local stock=P.stock(m);stock.bombs=stock.bombs+w.player.bombs-m.project_bombs_before
    end;m.project_lives_before,m.project_bombs_before=nil,nil
    m.project_dialog=s.in_dialog or s.in_bonus or s.preparing or not w.initialized or w.clock.done and not w.boss_active or w.stage_result==2
    p.dialog=m.project_dialog or m.project_saved.dialog;p.hide=m.project_dialog or m.project_saved.hide
    for owner,rows in pairs(m.project_rows)do local alive=false
        for _,q in ipairs(rows)do if q.active then alive=true;if not q.object or not IsValid(q.object)then q.object=New(Actor,m,q)end;P.sync_actor(q.object)
            elseif q.object and IsValid(q.object)then object.RawDel(q.object);q.object=nil end
        end;if not alive then m.project_rows[owner]=nil end
    end
end
function P.stop(m)
    for _,rows in pairs(m.project_rows or{})do for _,q in ipairs(rows)do if q.object and IsValid(q.object)then object.RawDel(q.object)end end end
    if m.hazard and IsValid(m.hazard)then object.RawDel(m.hazard)end
    if m.project_saved and m.carrier and IsValid(m.carrier)then m.carrier.dialog,m.carrier.hide=m.project_saved.dialog,m.project_saved.hide end
    m.project_rows,m.project_saved,m.hazard,m.project_bomb=nil,nil,nil,nil
end
return P
