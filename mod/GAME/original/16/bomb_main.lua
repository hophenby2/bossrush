-- TH16 BombMain.cpp：机体Bomb；动画/伤害/消弹直接使用本作后端。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local Core=dofile('mod/GAME/original/16/bomb.lua')
local Timer=dofile('mod/GAME/original/16/timer.lua')
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local W=dofile('mod/GAME/original/16/anm_world.lua')
local Orbs=dofile('mod/GAME/original/16/bomb_orbs.lua')
local D=dofile('mod/GAME/original/16/player_damage.lua')
local Bullets=dofile('mod/GAME/original/16/bullets.lua')
local Lasers=dofile('mod/GAME/original/16/laser_manager.lua')
local Effects=dofile('mod/GAME/original/16/effects.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local f=V.f32;local pi=f(math.pi);local M={}
local function vector(p)return{p.x,p.y,p.z}end
local function named(p)return{x=p[1],y=p[2],z=p[3]}end
local function player(b)return assert(b.world.player)end
local function animations(b)return assert(player(b).animations)end
local function create(b,id,pos)return A.create(animations(b),player(b).archive,id,pos,0,-1,false).manager_id end
local function get(b,id)return A.get(animations(b),id)end
local function interrupt(b,id)A.interrupt_tree(get(b,id),1)end
local function spell_on_bomb(b)
    local s=assert(b.world.spell)
    if bit.band(s.flags,1)~=0 then
        if s.time.current>=60 then s.bonus=0;s.flags=bit.band(s.flags,bit.bnot(34))
        elseif assert(b.world.main_bomb).in_use==1 then s.flags=bit.bor(s.flags,32)end
    end
end
local function shake(b,a,c,d,e)assert(b.host.screen_effect,'TH16屏幕效果未接入')(8,a,c,d,e,0)end
local function started(b)
    spell_on_bomb(b);Timer.set(player(b).iframes,120)
    local m=assert(b.world.manager);m.bomb_count=bit.tobit(m.bomb_count+1)
end
local function rectangle(b,pos,width,height)
    local w=b.world;local size={x=width,y=height,z=0};local center=named(pos)
    Bullets.clear_rectangle(assert(w.bullets),center,size,b.angle,5,assert(b.host.scale)())
    -- 原431950把mode/skip折叠为1/1，不能沿用子弹的mode=5。
    Lasers.cancel_rectangle(assert(w.lasers),center,size,b.angle)
end
local function circle(b,pos,radius)
    local w=b.world
    Bullets.clear(assert(w.bullets),pos,radius,5,assert(b.host.scale)(),true)
    Lasers.cancel_radius(assert(w.lasers),named(pos),radius,5,1)
end
local function sparkle(b,pos)
    local v=Effects.create(assert(b.world.effects),3,pos,true)
    -- 原作在追踪槽耗尽时会解引用空VM；保持动画池上限并安全结束本次创建。
    if v then v.flags_lo=bit.bor(bit.band(v.flags_lo,bit.bnot(0x1c0)),0x20)end
end
local function random_sparkle(b)
    local r=assert(b.world.random)
    sparkle(b,{f(R.signed(r)*192),f(R.float01(r)*448),0})
end
function M.begin(b)
    local p=player(b);local ch=p.character;b.pos=vector(p.pos)
    if ch==2 then
        b.pos[2]=224
        b.angle=f(f(f(f(p.attempted_velocity.x*f(1/128))*f(.017453292))*f(.5))-f(pi/2))
        b.speed=f(f(p.attempted_velocity.x*f(1/128))*f(.05))
        assert(b.host.centered_sound)(30,0);b.anm_id=create(b,14,b.pos)
        local v=get(b,b.anm_id);if v then v.rotation[3]=b.angle;v.flags_lo=bit.bor(v.flags_lo,4)end
        b.anm_id_secondary=create(b,19,vector(p.pos));started(b);shake(b,0,8,300,30)
    elseif ch==1 then
        b.angle=f(-pi/2);assert(b.host.centered_sound)(30,0)
        b.anm_id=create(b,10,b.pos);b.anm_id_secondary=create(b,13,b.pos);started(b);shake(b,0,8,300,30)
    elseif ch==3 then
        b.angle=f(-pi/2);assert(b.host.centered_sound)(49,0);b.anm_id=create(b,17,b.pos)
        started(b);shake(b,3,60,240,30);b.anm_id_secondary=create(b,25,b.pos);p.flags=bit.bor(p.flags,4)
    elseif ch==0 then
        assert(b.host.centered_sound)(49,0);spell_on_bomb(b)
        b.world.manager.bomb_count=bit.tobit(b.world.manager.bomb_count+1)
        b.reimu_orbs=Orbs.new();b.anm_id_secondary=create(b,23,b.pos)
    else error('TH16机体Bomb尚未移植：'..tostring(ch))end
    return 0
end
function M.cancel(b)
    local ch=player(b).character
    if ch==0 then return Orbs.cancel(b)
    elseif ch==2 then rectangle(b,b.pos,640,118)
    elseif ch==1 then
        local t=b.timer;local radius
        if t.current<=60 then radius=f(f(f(t.fraction*160)/60)+16)
        else radius=f(f(f(f(t.fraction-60)*32)/290)+176)end
        circle(b,b.pos,radius)
    elseif ch==3 then
        local n=0
        while true do
            local root=get(b,b.anm_id);if not root then b.anm_id=0;return 0 end
            local vm=W.search(root,24,n);if not vm then return 0 end
            rectangle(b,W.position(vm),f(vm.scale[1]*48),f(vm.scale[2]*160));n=n+1
        end
    else error('TH16机体Bomb消弹尚未移植：'..tostring(ch))end
    return 0
end
function M.tick(b)
    local p=player(b);local ch=p.character;if ch==0 then return Orbs.tick(b)end
    local v=get(b,b.anm_id)
    if not v then b.anm_id=0 end;Timer.set(p.iframes,40)
    if not v then interrupt(b,b.anm_id_secondary);return -1 end
    local t=b.timer.current
    if ch==2 then
        if t==300 then interrupt(b,b.anm_id)end
        v.entity_pos[1]=f(v.entity_pos[1]+b.speed);b.pos[1]=f(b.pos[1]+b.speed)
        D.rectangle(p.areas,named(b.pos),640,118,b.angle,1,18);random_sparkle(b)
    elseif ch==1 then
        if t==0 then D.circle(p.areas,named(b.pos),16,f(160/60),60,15)
        elseif t==60 then D.circle(p.areas,named(b.pos),176,f(32/290),290,15)end
        if t<250 and t>=30 then
            local r=assert(b.world.random);local angle=f(R.signed(r)*pi);local radius=f(R.float01(r)*v.scale[1])
            sparkle(b,{f(f(math.cos(angle)*radius)+b.pos[1]),f(f(math.sin(angle)*radius)+b.pos[2]),b.pos[3]})
        elseif t>=250 then random_sparkle(b)end
    elseif ch==3 then
        if t>300 then return 0 end
        if t==300 then interrupt(b,b.anm_id);interrupt(b,b.anm_id_secondary);p.flags=bit.band(p.flags,bit.bnot(4));p.multiplier=1 end
        v.rotation[3]=b.angle;v.flags_lo=bit.bor(v.flags_lo,4)
        if p.attempted_velocity.x<0 then b.angle=f(b.angle-f(.0026179939))
        elseif p.attempted_velocity.x>0 then b.angle=f(b.angle+f(.0026179939))end
        -- 原作300帧先恢复到1，再在同帧存回0.2；下一自机帧会重置multiplier。
        p.multiplier=f(.2);b.pos=vector(p.pos)
        if b.timer.current~=b.timer.previous and t%3==0 then
            local z=0
            for _,beam in ipairs({{208,32,60},{240,128,20},{304,256,20}})do
                -- sincosmul只写XY；原作复用beam_pos，Z随三次+=连续累加。
                z=f(z+b.pos[3])
                local pos={x=f(f(math.cos(b.angle)*beam[1])+b.pos[1]),y=f(f(math.sin(b.angle)*beam[1])+b.pos[2]),z=z}
                local id=D.rectangle(p.areas,pos,512,beam[2],b.angle,0,beam[3]);local a=D.get(p.areas,id);a.flags=bit.bor(a.flags,4)
            end
        end
        local main,secondary=get(b,b.anm_id),get(b,b.anm_id_secondary)
        if main then main.entity_pos={unpack(b.pos)}end;if secondary then secondary.entity_pos={unpack(b.pos)}end
    else error('TH16机体Bomb逐帧尚未移植：'..tostring(ch))end
    M.cancel(b);return 0
end
function M.end_stage(b)if player(b).character==0 and b.in_use~=0 then Orbs.end_stage(b)end end
function M.new(world,services)
    local host={};for k,v in pairs(services)do host[k]=v end;host.begin,host.tick=M.begin,M.tick
    return Core.new(world,false,host)
end
return M
