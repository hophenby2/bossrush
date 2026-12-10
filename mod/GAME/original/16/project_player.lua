-- 项目自机保持自身武器和雷；原作分类碰撞、敌机生命/转段及掉落继续由TH16执行。
local bit=require('bit')
local Collision=NativeActorCollision or dofile('THlib/native_actor_collision.lua')
local Player=dofile('mod/GAME/original/16/player.lua')
local Timer=dofile('mod/GAME/original/16/timer.lua')
local Areas=dofile('mod/GAME/original/16/player_damage.lua')
local Resources=dofile('mod/GAME/original/16/resources.lua')
local Objects=dofile('mod/GAME/original/16/object_commands.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local HP=dofile('mod/GAME/original/th16_low_speed_hp.lua')
local P={}
local Actor,ActorBase,Hazard
local function valid(m)return m.root and IsValid(m.root)and not m.root.stopped end
local function project(m)return assert(m.carrier and IsValid(m.carrier)and m.carrier,'TH16项目自机被提前释放')end
function P.life(m)project(m);local n=ui.RunHUD.lives();return n-1 end
function P.stock(m)
    local p=project(m);assert(GameDrops and GameDrops.enabled(),'TH16项目资源规则尚未启用')
    if not lstg.var.upgrades then GameDrops.reset()end
    return assert(lstg.var.upgrades.players[GameDrops.slot(p)])
end
local function invalidate(runtime)
    local s=runtime.spell
    if bit.band(s.flags,1)~=0 then
        if s.time.current>=60 then s.flags=bit.band(s.flags,bit.bnot(34));s.bonus=0
        elseif runtime.world.main_bomb.in_use==1 then s.flags=bit.bor(s.flags,32)end
    end
end
function P.new(m)
    if not Hazard then
        Hazard=Class(object,{
            init=function(o,root)o.owner=root;o.group,o.layer,o.hide,o.colli,o.bound=GROUP.GHOST,LAYER.ENEMY_BULLET,true,false,false;o.x,o.y=0,0 end,
            frame=function(o)if not IsValid(o.owner)or o.owner.stopped then object.RawDel(o)end end,
            render=function()end,
        },true)
        ActorBase=Class(enemybase,{take_damage=function(o,damage)
            if o.actor.deleted or damage<=0 then return end
            local pending=o.actor.project_pending or{};o.actor.project_pending=pending
            pending[o.point]=(pending[o.point]or 0)+damage
        end},true)
        Actor=Class(ActorBase,{
            init=function(o,m,a,index)
                enemybase.init(o,math.max(1,a.life.current));o.session,o.actor,o.point=m,a,index
                o.bound,o.hide=false,true;o.group,o.layer=GROUP.ENEMY,LAYER.ENEMY;P.sync_actor(o)
            end,
            frame=function(o)
                if not valid(o.session)or o.actor.deleted or not o.actor.project_points[o.point]then object.RawDel(o)else P.sync_actor(o)end
            end,
            colli=function(o,shot)
                if not Collision.acceptShot(o,shot)then return end
                if shot.dmg then Damage(o,GameDrops.damage(shot.dmg,shot))end
                shot.killerenemy=o;if not shot.killflag then object.Kill(shot)end
            end,
            render=function()end,
            kill=function(o)if valid(o.session)and not o.actor.deleted then object.Preserve(o)end end,
        },true)
    end
    m.hazard=New(Hazard,m.root);m.project_actors={}
    local runtime=m.root.runtime;Player.stop(runtime.player)
    runtime.player.host.contact=function()
        if runtime.preparing then return end
        local p=project(m);m.hazard.x,m.hazard.y=p.x,p.y;local before=p.death or 0
        p.class.colli(p,m.hazard)
        if(p.death or 0)>before then invalidate(runtime)end
    end
end
function P.refresh(_,p)p.vm.visible=false end
function P.sync_actor(o)
    local a=o.actor;local q=a.project_points[o.point];o.IsBoss=a.own_boss_id>=0
    local accepts=not a.deleted and q[3]>0 and q[4]>0 and bit.band(a.flags_low,0x21)==0
    o.x,o.y,o.vx,o.vy=q[1],224-q[2],0,0;o.hp,o.maxhp=math.max(1,a.life.current),math.max(1,a.life.maximum)
    o.rot=-q[6]*180/math.pi;o._colli=accepts;SetAttr(o,'colli',accepts)
    local profile=Collision.bind(o,q[3],q[4],q[5],0,0,q[5]);profile.keepRotation=true
    profile.noDamage,profile.noContact=not accepts,true
end
function P.actors(m)
    local runtime=m.root.runtime
    for a,rows in pairs(m.project_actors)do if a.deleted then
        for _,o in pairs(rows)do if IsValid(o)then object.RawDel(o)end end;m.project_actors[a]=nil
    end end
    local a=runtime.manager.first
    while a do
        local p=a.final_pos.pos;local rect=bit.band(a.flags_low,0x1000)~=0
        local radius=f(a.hurtbox_size[1]*.5)
        a.project_points={{p.x,p.y,radius,rect and f(a.hurtbox_size[2]*.5)or radius,rect and 'box'or'ellipse',rect and a.rotation or 0}}
        if a.func_from_ecl_flag_ext_dmg==2 then local v=Objects.vm(a,1,runtime.animations)
            if v then a.project_points[2]={p.x,f(p.y+24),f(f(v.scale[1]*192)*.5),f(f(v.scale[2]*32)*.5),'box',v.rotation[3]}
                a.project_points[3]={p.x,f(f(p.y+24)+32),48,48,'ellipse',0}end
        end
        local rows=m.project_actors[a]or{};m.project_actors[a]=rows
        for index in ipairs(a.project_points)do if not rows[index]or not IsValid(rows[index])then rows[index]=New(Actor,m,a,index)end end
        for index=#a.project_points+1,#rows do if IsValid(rows[index])then object.RawDel(rows[index])end;rows[index]=nil end
        if bit.band(a.flags_low,0x21)~=0 then a.project_pending={}end
        a=a.next
    end
end
function P.damage(runtime,a,_,_,_,_,no_score,index)
    assert(index>=1 and index<=3,'TH16项目伤害框缺少原调用槽位')
    local pending=a.project_pending or{};local amount=pending[index]or 0
    if not no_score then pending[index]=0 end
    local run=lstg.var.rogue_run
    if not(run and run.source_hp)then amount=amount/HP.scale end
    a.project_remainder=a.project_remainder or{}
    amount=amount+(a.project_remainder[index]or 0);local integer=math.floor(amount)
    if not no_score then a.project_remainder[index]=amount-integer end
    integer=math.min(integer,runtime.player.data.max_damage)
    if not no_score and integer~=0 then Resources.score(runtime.resources,math.floor(integer/10)+10)end
    return integer,0
end
function P.update(m,runtime,input,scale)
    if runtime.preparing then Player.update(runtime.player,input,scale);return end
    local p=project(m);local s,w=runtime.player,runtime.world
    Player.motion.quantize(s,p.x,224-p.y);s.focused=p.slow==1
    local death=p.death or 0;s.state=death>90 and 4 or death>=50 and 2 or 1
    s.hitbox_radius=math.max(p.a or 0,p.b or 0);s.hurtbox_halfsize={x=p.a or 0,y=p.b or 0,z=0}
    Timer.set(s.iframes,p.protect or 0);Timer.tick(s.state_time,scale);Player.collision.refresh(s)
    local function box(half)return{min={x=s.pos.x-half,y=s.pos.y-half,z=-5},max={x=s.pos.x+half,y=s.pos.y+half,z=5}}end
    s.item_collect_box=box(s.hitbox_radius);s.item_attract_box_unfocused=box(s.item_half.x);s.item_attract_box_focused=box(s.attract_half.x)
    w.lives,w.bombs,w.power=math.min(8,P.life(m)),math.min(8,P.stock(m).bombs),400
    m.project_life_before,m.project_bombs_before=w.lives,w.bombs
    local bomb=p._original_bomb;local active=bomb and IsValid(bomb)and bomb.colli
    w.main_bomb.in_use=active and 1 or 0
    if active and not m.project_bomb_active then
        Timer.set(w.main_bomb.timer,0);invalidate(runtime);runtime.manager.bomb_count=bit.tobit(runtime.manager.bomb_count+1)
        runtime.manager.can_still_capture_spell=0
    elseif active then Timer.tick(w.main_bomb.timer,scale)end
    m.project_bomb_active=active or false
    if active then
        local pos={x=bomb.x,y=224-bomb.y,z=0}
        runtime.services.cancel_bullets(pos,bomb.r,0);runtime.services.cancel_lasers(pos,bomb.r,0,1)
    end
    Areas.update(s.areas,scale)
end
function P.sync(m)
    local runtime=m.root.runtime;if runtime.preparing then return end
    local w=runtime.world;local stock=P.stock(m)
    if m.project_life_before~=nil then
        local gained=w.lives-m.project_life_before
        if gained~=0 then local _,limit=ui.RunHUD.lives();stage.current_stage.AllowMissCount=limit+gained end
        stock.bombs=stock.bombs+w.bombs-m.project_bombs_before
    end
    m.project_life_before,m.project_bombs_before=nil,nil;P.actors(m)
end
function P.stop(m)
    for _,rows in pairs(m.project_actors or{})do for _,o in pairs(rows)do if IsValid(o)then object.RawDel(o)end end end
    if m.hazard and IsValid(m.hazard)then object.RawDel(m.hazard)end
    m.project_actors,m.hazard,m.project_bomb_active=nil,nil,nil
end
return P
