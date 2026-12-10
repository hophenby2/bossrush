-- TH16 BombSub.cpp：春夏秋冬及土用释放，半径/寿命交给原始ANM脚本。
local bit=require('bit')
local Core=dofile('mod/GAME/original/16/bomb.lua')
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local W=dofile('mod/GAME/original/16/anm_world.lua')
local D=dofile('mod/GAME/original/16/player_damage.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local Bullets=dofile('mod/GAME/original/16/bullets.lua')
local Lasers=dofile('mod/GAME/original/16/laser_manager.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local S={}
local radii={
    {[0]=0,60,100,140,190,240,300},{[0]=0,40,42,44,46,48,50},
    {[0]=0,60,60,60,60,60,60},{[0]=0,30,35,40,45,50,60},{[0]=0,50,52,54,56,58,60}}
local durations={
    {[0]=0,10,13,16,20,20,20},{[0]=0,30,30,30,30,30,30},
    {[0]=0,40,55,70,90,110,130},{[0]=0,30,70,110,150,170,190},{[0]=0,40,40,40,40,40,40}}
local function named(p)return{x=p[1],y=p[2],z=p[3]}end
local function get(b,id)return A.get(b.world.player.animations,id)end
function S.begin(b)
    local w=b.world;local p=w.player;local season=w.subseason;local level=Core.season_level(w)
    local radius=assert(radii[season+1])[level];local duration=durations[season+1][level]
    b.pos={p.pos.x,p.pos.y,p.pos.z};b.angle=f(-f(math.pi)/2);assert(b.host.centered_sound)(74,0)
    local second=level==0 and 0 or season==2 and 40 or season==4 and 30 or radius
    for i=1,2 do
        local script=(season==3 and 19 or 2)+i
        local vm=A.create(p.animations,p.season_archive,script,b.pos,0,-1,false)
        b[i==1 and'anm_id'or'anm_id_secondary']=vm.manager_id
        local r1,r2=radius,second
        if i==2 then
            local extra=season==0 and 16 or 8
            if season==3 then r1,r2=f(radius+f(radius*f(.2))),f(second+f(second*f(.2)))
            else r1,r2=f(radius+extra),f(second+extra)end
        end
        vm.vars[10004],vm.vars[10005],vm.vars[10003]=r1,r2,duration
    end
    T.set(p.iframes,(season==2 or season==3)and 30 or 10)
    w.manager.bomb_count=bit.tobit(w.manager.bomb_count+1);return 0
end
function S.cancel(b)
    local vm=get(b,b.anm_id);if not vm then b.anm_id=0;return 0 end
    local w=b.world;local pos=W.position(vm);local radius=vm.scale[1]
    Bullets.clear(assert(w.bullets),pos,radius,4,assert(b.host.scale)(),true)
    Lasers.cancel_radius(assert(w.lasers),named(pos),radius,4,1);return 0
end
function S.tick(b)
    local w=b.world;local p=w.player;local season=w.subseason;local vm=get(b,b.anm_id)
    if season==0 then T.set(p.iframes,50)
    elseif season==2 then p.multiplier=f(1.5)
    elseif season==3 then p.damage_multiplier=f(1.5)end
    if not vm then b.anm_id=0;Core.cooldown(b);return -1 end
    if season==2 then
        vm.entity_pos={p.pos.x,p.pos.y,p.pos.z};local other=get(b,b.anm_id_secondary)
        if other then other.entity_pos={p.pos.x,p.pos.y,p.pos.z}end
    end
    D.circle(p.areas,named(W.position(vm)),vm.scale[1],0,1,season==2 and 30 or season==3 and 9 or 100)
    if season~=0 or b.timer.current<=15 then S.cancel(b)end;return 0
end
function S.new(world,services)
    local host={};for k,v in pairs(services)do host[k]=v end;host.begin,host.tick=S.begin,S.tick
    return Core.new(world,true,host)
end
return S
