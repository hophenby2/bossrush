-- TH16 410550/4109D0/410AE0：灵梦八颗球的盘旋、追踪和爆炸。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local P=dofile('mod/GAME/original/16/position.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local E=dofile('mod/GAME/original/16/enemy_manager.lua')
local D=dofile('mod/GAME/original/16/player_damage.lua')
local B=dofile('mod/GAME/original/16/bullets.lua')
local L=dofile('mod/GAME/original/16/laser_manager.lua')
local f=V.f32;local pi,tau=f(math.pi),f(2*math.pi);local O={}
local function pos(o)return o.motion.pos end
local function array(p)return{tonumber(p.x),tonumber(p.y),tonumber(p.z)}end
local function cancel(b,p,radius,mode)
    B.clear(assert(b.world.bullets),array(p),radius,mode,assert(b.host.scale)(),true)
    L.cancel_radius(assert(b.world.lasers),{x=tonumber(p.x),y=tonumber(p.y),z=tonumber(p.z)},radius,mode,1)
end
function O.new()
    local out={};for n=1,8 do out[n]={motion=P.new(),timer=T.new(),move={x=0,y=0,z=0},active=0,index=0,target_id=0,damage_source=0,done=0,anm_id=0}end;return out
end
function O.start(b,o,index,start)
    local p=b.world.player;local m=o.motion;m.velocity.x,m.velocity.y,m.velocity.z=start.x,start.y,start.z
    o.anm_id=A.create(p.animations,p.archive,15,array(m.pos),0,-1,false).manager_id
    o.active=1;T.reset(o.timer);o.index=index
    o.damage_source=D.circle(p.areas,m.pos,56,0,9999,15)
    local a=D.get(p.areas,o.damage_source);a.flags=bit.bor(a.flags,4);a.period=3
end
local function closest(manager,p)
    local a,selected,limit=manager.first,nil,262144
    while a do
        if bit.band(a.flags_low,0xc000021)==0 then
            local dx,dy=f(p.x-a.final_pos.pos.x),f(p.y-a.final_pos.pos.y);local square=f(f(dx*dx)+f(dy*dy))
            if square<limit then limit,selected=square,a end
        end;a=a.next
    end;return selected and selected.id or 0
end
function O.update(b,o)
    local w=b.world;local p=w.player;local m=o.motion;local t=o.timer
    if t.current~=t.previous then
        local time=t.current
        if time<90 then
            m.velocity.x,m.velocity.y,m.velocity.z=p.pos.x,p.pos.y,p.pos.z
            m.radial.distance=f(m.radial.distance+f(1.5));m.angle=V.normalize(f(m.angle+f(pi/30)))
        elseif time<(o.index+9)*10 then
            m.velocity.x,m.velocity.y,m.velocity.z=p.pos.x,p.pos.y,p.pos.z;m.angle=V.normalize(f(m.angle+f(pi/30)))
        elseif time==(o.index+9)*10 then
            m.flags=bit.band(m.flags,bit.bnot(15));m.angle=V.normalize(f(math.atan2(o.move.y,o.move.x)))
            m.speed=f(math.sqrt(f(f(o.move.x*o.move.x)+f(o.move.y*o.move.y))))
        else
            if w.manager then o.target_id=closest(w.manager,m.pos)end
            if o.target_id~=0 then
                o.target_enemy=E.find(w.manager,o.target_id);local target=assert(o.target_enemy,'TH16 Bomb追踪引用不存在')
                if bit.band(target.flags_low,0xc000021)==0 then
                    local goal=f(math.atan2(f(target.final_pos.pos.y-m.pos.y),f(target.final_pos.pos.x-m.pos.x)))
                    local angle=tonumber(m.angle);local delta
                    if f(goal-angle)>pi then delta=f(goal-f(angle+tau))
                    elseif f(angle-goal)>pi then delta=f(goal-f(angle-tau))else delta=f(goal-angle)end
                    local speed=tonumber(m.speed)
                    if math.abs(delta)>=f(pi/4)then speed=math.max(1,f(speed-f(.7)))
                    elseif f(pi/12)>math.abs(delta)then speed=math.min(8,f(speed+f(.2)))end
                    m.angle=V.normalize(f(m.angle+f(delta*f(.1))));m.speed=speed
                end
            elseif m.pos.x<-160 or m.pos.x>160 or m.pos.y<32 or m.pos.y>416 then m.speed=f(m.speed*f(.9))end
        end
    end
    local old=array(m.pos);local scale=assert(b.host.scale)();P.secondary(m,scale);P.step(m,scale)
    local vm=A.get(p.animations,o.anm_id);if vm then vm.entity_pos=array(m.pos)end
    o.move={x=f(m.pos.x-old[1]),y=f(m.pos.y-old[2]),z=f(m.pos.z-old[3])};T.tick(t,scale)
end
function O.finish(b,o)
    local p=b.world.player
    if o.done==0 then
        if o.active~=0 then
            assert(b.host.sound)(27,tonumber(pos(o).x));cancel(b,pos(o),128,1)
            local a=D.get(p.areas,D.circle(p.areas,pos(o),64,8,11,100));a.flags=bit.bor(a.flags,4)
        end
        A.interrupt_tree(A.get(p.animations,o.anm_id),1);o.active=0
        if o.damage_source~=0 then local a=D.get(p.areas,o.damage_source);a.flags=bit.band(a.flags,bit.bnot(1))end
        o.damage_source=0
    else A.delete_tree(A.get(p.animations,o.anm_id));o.anm_id=0 end
end
function O.finish_all(b)for _,o in ipairs(assert(b.reimu_orbs))do O.finish(b,o)end end
function O.cancel(b)
    for i,o in ipairs(assert(b.reimu_orbs))do if o.active~=0 and b.timer.current%8==i-1 then cancel(b,pos(o),64,5)end end;return 0
end
function O.tick(b)
    local p=b.world.player;local t=b.timer;T.set(p.iframes,40)
    local secondary=A.get(p.animations,b.anm_id_secondary);if secondary then secondary.entity_pos=array(p.pos)end
    if t.current>=120 then
        local alive=false
        for _,o in ipairs(assert(b.reimu_orbs))do
            if A.get(p.animations,o.anm_id)then alive=true;break else o.anm_id=0 end
        end
        if not alive then A.interrupt_tree(secondary,1);b.reimu_orbs=nil;return -1 end
    end
    if t.current==200 then O.finish_all(b);A.interrupt_tree(secondary,1);assert(b.host.screen_effect)(1,8,6,6,0,0);return 0 end
    if t.current~=t.previous and t.current==0 then
        local angle=0
        for i,o in ipairs(b.reimu_orbs)do
            O.start(b,o,i-1,p.pos);o.motion.flags=bit.bor(bit.band(o.motion.flags,bit.bnot(13)),2)
            o.motion.radial.distance=0;o.motion.angle=V.normalize(angle);o.motion.radial.speed=f(pi/64)
            D.get(p.areas,o.damage_source).limit=300;angle=V.normalize(f(angle+f(pi/4)))
        end
    end
    for _,o in ipairs(b.reimu_orbs)do if o.active~=0 then
        O.update(b,o)
        if D.get(p.areas,o.damage_source).total>=300 then
            O.finish(b,o);assert(b.host.sound)(27,tonumber(pos(o).x));assert(b.host.screen_effect)(1,8,6,6,0,0)
        else local a=D.get(p.areas,o.damage_source);a.motion.pos.x,a.motion.pos.y,a.motion.pos.z=o.motion.pos.x,o.motion.pos.y,o.motion.pos.z end
    end end
    O.cancel(b);return 0
end
function O.end_stage(b)
    O.finish_all(b);A.interrupt_tree(A.get(b.world.player.animations,b.anm_id_secondary),1);b.reimu_orbs=nil
    assert(b.host.screen_effect)(1,8,6,6,0,0);b.in_use=0
end
return O
