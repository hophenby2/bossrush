-- 项目自机保留移动/武器/雷；受弹分类、敌机分段和消弹仍调用TH12规则。
local bit=require('bit')
local Contact=dofile('mod/GAME/original/12/actor_contact.lua')
local Collision=NativeActorCollision or dofile('THlib/native_actor_collision.lua')
local Player=dofile('mod/GAME/original/12/player.lua')
local Scene=dofile('mod/GAME/original/12/scene.lua')
local Spell=dofile('mod/GAME/original/12/spell.lua')
local Resources=dofile('mod/GAME/original/12/resources.lua')
local Bullets=dofile('mod/GAME/original/12/bullets.lua')
local Lasers=dofile('mod/GAME/original/12/lasers.lua')
local Timers=dofile('mod/GAME/original/12/player_shots.lua')
local HP=dofile('mod/GAME/original/th12_low_speed_hp.lua')
local P={}
local Actor,ActorBase,Hazard
local function valid(m)return m.root and IsValid(m.root)and not m.root.stopped end
local function project(m)return assert(m.carrier and IsValid(m.carrier)and m.carrier,'TH12 项目自机被提前释放')end
function P.life(m)
    project(m);local remaining=ui.RunHUD.lives()
    return remaining-1 -- 项目以受击次数限额记账；换成原作不含当前机的残机口径。
end
function P.stock(m)
    local p=project(m)
    assert(GameDrops and GameDrops.enabled(),'TH12 项目资源规则尚未启用')
    if not lstg.var.upgrades then GameDrops.reset()end
    return assert(lstg.var.upgrades.players[GameDrops.slot(p)])
end
function P.new(m)
    if not Hazard then
        Hazard=Class(object,{
            init=function(o,root)o.owner=root;o.group,o.layer,o.hide,o.colli,o.bound=GROUP.GHOST,LAYER.ENEMY_BULLET,true,false,false;o.x,o.y=0,0 end,
            frame=function(o)if not IsValid(o.owner)or o.owner.stopped then object.RawDel(o)end end,
            -- 仅为已经过原作分类的接触提供引擎对象身份，不参与框架碰撞/消弹遍历。
            render=function()end,
        },true)
        ActorBase=Class(enemybase,{take_damage=function(o,damage)
            local a=o.actor;if a.done or damage<=0 then return end
            local pending=a.project_pending or{};a.project_pending=pending
            pending[o.point]=(pending[o.point]or 0)+damage
        end},true)
        Actor=Class(ActorBase,{
            init=function(o,m,a,index)
                enemybase.init(o,math.max(1,a.life));o.session,o.actor,o.point=m,a,index
                o.bound,o.hide=false,true;o.group=GROUP.ENEMY;o.layer=LAYER.ENEMY
                P.sync_actor(o)
            end,
            frame=function(o)
                if not valid(o.session)or o.actor.done or not o.actor.project_points[o.point]then object.RawDel(o);return end
                P.sync_actor(o)
            end,
            colli=function(o,shot)
                if not Collision.acceptShot(o,shot)then return end
                if shot.dmg then Damage(o,GameDrops.damage(shot.dmg,shot))end
                shot.killerenemy=o;if not shot.killflag then object.Kill(shot)end
            end,
            render=function()end,
            kill=function(o)if valid(o.session)and not o.actor.done then object.Preserve(o)end end,
        },true)
    end
    m.hazard=New(Hazard,m.root);m.project_actors={}
    local c=m.root.runtime.controller;Player.stop(c.player);Scene.release_animation(m.root.scene,c.player.vm)
    c.host.contact=function()
        local runtime=m.root.runtime;if runtime.preparing then return end
        local p=project(m);m.hazard.x,m.hazard.y=p.x,p.y
        local before=p.death or 0;p.class.colli(p,m.hazard)
        if(p.death or 0)>before then Spell.invalidate(runtime.spell,c.special_active)end
    end
end
function P.refresh(_,p)
    -- 项目武器由自身系统刷新；这里仅维持供原作ECL读取的满火力和隐藏的规则载体。
    assert(p.power==p.maximum_power,'TH12 项目规则载体火力不应改变')
    p.vm.visible=false
end
function P.sync_actor(o)
    local a=o.actor;local q=a.project_points[o.point];o.IsBoss=bit.band(a.flags,0x400000)~=0
    o.x,o.y,o.vx,o.vy=q[1],224-q[2],0,0;o.hp,o.maxhp=math.max(1,a.life),math.max(1,a.total_life)
    local accepts=not a.done and bit.band(a.flags,0x21)==0
    o._colli=accepts;SetAttr(o,'colli',accepts)
    local profile=Collision.bind(o,q[3]*.5,q[4]*.5,'box',0,0,'box')
    profile.noDamage,profile.noContact=not accepts,true
end
function P.actors(m)
    local runtime=m.root.runtime
    for a,rows in pairs(m.project_actors)do if not runtime.scene.actors[a]then
        for _,o in pairs(rows)do if IsValid(o)then object.RawDel(o)end end
        m.project_actors[a]=nil
    end end
    for a in pairs(runtime.scene.actors)do
        a.project_points=Contact.sample_points(a)
        local rows=m.project_actors[a]or{};m.project_actors[a]=rows
        for i in ipairs(a.project_points)do
            if not rows[i]or not IsValid(rows[i])then rows[i]=New(Actor,m,a,i)end
        end
        for i=#a.project_points+1,#rows do if IsValid(rows[i])then object.RawDel(rows[i])end;rows[i]=nil end
        if bit.band(a.flags,0x21)~=0 then a.project_pending={}end
    end
end
function P.before_damage(_,a)a.project_cursor=0 end
function P.damage(runtime,a)
    a.project_cursor=(a.project_cursor or 0)+1;local index=a.project_cursor
    local pending=a.project_pending or{};local amount=pending[index]or 0;pending[index]=0
    local run=lstg.var.rogue_run
    if not(run and run.source_hp)then amount=amount/HP.scale.normal end
    a.project_remainder=a.project_remainder or{}
    amount=amount+(a.project_remainder[index]or 0);local integer=math.floor(amount)
    a.project_remainder[index]=amount-integer;integer=math.min(80,integer)
    if integer>0 then Resources.score(runtime.resources,10)end
    return integer
end
function P.update(m,runtime,scale)
    local p=project(m);local c=runtime.controller;local s=c.player
    if runtime.preparing then return end
    s.x,s.y=p.x,224-p.y;s.half_size=math.max(p.a or 0,p.b or 0);s.focused=p.slow==1
    local death=p.death or 0
    s.state=death>90 and 4 or death>=50 and 2 or 1
    if s.state~=m.project_previous_state then
        if s.state==2 then c.rank=math.max(-1024,c.rank-1024)end
        Timers.reset_timer(s.contact_timer,0);m.project_previous_state=s.state
    end
    c.dialogue=p.dialog or false;c.grace.current=p.protect or 0
    c.flags=p.lock and bit.bor(c.flags,2)or bit.band(c.flags,bit.bnot(2))
    Timers.tick_timer(s.contact_timer,scale,1)
    if not c.dialogue and not p.lock and s.contact_timer.current%60==0 then c.rank=math.min(1024,c.rank+1)end
    c.lives,c.bombs=math.min(8,P.life(m)),math.min(8,P.stock(m).bombs)
    m.project_life_before,m.project_bombs_before=c.lives,c.bombs
    local bomb=p._original_bomb;local active=bomb and IsValid(bomb)and bomb.colli
    if active and not m.project_bomb_active then Spell.invalidate(runtime.spell,true)end
    m.project_bomb_active,c.special_active=active,active or false
    if active then
        local distorted=bit.band(runtime.spell.flags,1)~=0 and runtime.spell.frame>=96 and runtime.spell.frame<=99
        Bullets.clear(runtime.scene.bullets,{bomb.x,224-bomb.y,0},bomb.r,true,true,distorted)
        Lasers.clear_radius(runtime.scene.lasers,{bomb.x,224-bomb.y,0},bomb.r,true,true)
    end
end
function P.sync(m)
    local runtime=m.root.runtime;if runtime.preparing then return end
    local c=runtime.controller;local stock=P.stock(m)
    if m.project_life_before~=nil then
        local gained=c.lives-m.project_life_before
        if gained~=0 then
            local _,limit=ui.RunHUD.lives();stage.current_stage.AllowMissCount=limit+gained
        end
        stock.bombs=stock.bombs+c.bombs-m.project_bombs_before
    end
    m.project_life_before,m.project_bombs_before=nil,nil
    P.actors(m)
end
function P.stop(m)
    for _,rows in pairs(m.project_actors or{})do
        for _,o in pairs(rows)do if IsValid(o)then object.RawDel(o)end end
    end
    if m.hazard and IsValid(m.hazard)then object.RawDel(m.hazard)end
    m.project_actors,m.hazard,m.project_bomb_active=nil,nil,nil
end
return P
