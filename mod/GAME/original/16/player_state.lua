-- TH16 442560/443CD0/443F10/444070：自机状态、死亡Bomb窗口、复活和逐帧射击门。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local I=dofile('mod/GAME/original/16/interpolation.lua')
local M=dofile('mod/GAME/original/16/player_motion.lua')
local K=dofile('mod/GAME/original/16/collision.lua')
local D=dofile('mod/GAME/original/16/player_damage.lua')
local Shots=dofile('mod/GAME/original/16/player_shots.lua')
local Tables=dofile('mod/GAME/original/16/player_tables.lua')
local f=V.f32;local State={}
local function call(p,name,...)return assert(p.controller.host[name],'TH16自机系统服务未提供：'..name)(...)end
local function trunc(x)return x<0 and math.ceil(x)or math.floor(x)end
local function spell_miss(p)
    local w=p.controller.world;local s=assert(w.spell)
    if bit.band(s.flags,1)~=0 then
        if s.time.current>=60 then s.bonus=0;s.flags=bit.band(s.flags,bit.bnot(34))
        elseif assert(w.main_bomb).in_use==1 then s.flags=bit.bor(s.flags,32)end
    end
end
local function box(p,h,scale)
    local lo,hi={},{}
    for _,k in ipairs({'x','y','z'})do local size=f(h[k]*scale);lo[k],hi[k]=f(p.pos[k]-size),f(p.pos[k]+size)end
    return{min=lo,max=hi}
end
function State.init(p,world,host)
    p.controller={world=assert(world),host=assert(host)};world.player=p
    p.state,p.damage_multiplier=1,1;p.state_time,p.shot_stage_time,p.iframes=T.new(),T.new(),T.new()
    T.reset(p.state_time);T.reset(p.shot_stage_time);T.reset(p.iframes)
    p.death_pos={x=0,y=0,z=0};p.scale_i=I.new(1)
    p.item_half={x=Tables.item_radii[p.character+1]*.5,y=Tables.item_radii[p.character+1]*.5,z=5}
    p.attract_half={x=Tables.attract_radii[p.character+1]*.5,y=Tables.attract_radii[p.character+1]*.5,z=5}
    p.item_collect_box=box(p,p.item_half,1);p.item_attract_box_unfocused=box(p,p.attract_half,1);p.item_attract_box_focused=box(p,p.attract_half,1)
    K.refresh(p)
end
function State.recover(p)T.set(p.state_time,60);p.state=1 end
function State.contact(p)
    if bit.band(p.flags,8)==0 then call(p,'sound',2)end
    call(p,'effect',29,false);spell_miss(p);T.reset(p.state_time);p.state=4;T.set(p.iframes,6);call(p,'body',0)
end
function State.lose_life(p)
    local w=p.controller.world;call(p,'effect',28,true);w.lives=bit.tobit(w.lives-1);w.bombs=3
    call(p,'resource','bombs');if w.lives>=0 then call(p,'resource','lives')end;call(p,'resource','bombs')
    p.state=2;T.reset(p.state_time);T.set(p.iframes,180);call(p,'body',0)
    for _,o in ipairs(p.main_options)do o.active=0;call(p,'option_signal',o,1);call(p,'option_glow_signal',o,1)end;p.num_main_options=0
    spell_miss(p);local manager=assert(w.manager);manager.miss_count=bit.tobit(manager.miss_count+1);manager.can_still_capture_spell=0
    if w.miss_count<999999 then w.miss_count=w.miss_count+1 end
end
local function can(p,which)
    local w=p.controller.world;return w[which..'_bomb']~=nil and call(p,'bomb_can',which)
end
local function normal(p,input,scale)
    if can(p,'main')and input.bomb_pressed then call(p,'bomb_activate','main')end
    if can(p,'subseason')and input.release_pressed then call(p,'bomb_activate','subseason')end
    M.move(p,input,f(call(p,'scale')))
end
local function dead(p,scale)
    local w=p.controller.world;local time=p.state_time.current
    if time==3 then
        w.power=math.max(p.power_unit,bit.tobit(w.power-trunc(p.power_unit/2)));p.power=w.power
        local dx,dy=f(-p.pos.x),f(f(p.pos.y-224)-p.pos.y)
        local angle
        if dx~=0 or dy~=0 then angle=f(math.atan2(dy,dx))else angle=f(math.pi/2)end
        for i=0,6 do call(p,'item',1,p.pos,f(f(f(f(i*f(math.pi))/28)+angle)-f(f(math.pi)/8)),3)end
        M.refresh(p)
    end
    if time<30 then return end
    if w.lives<0 and time==30 then
        if w.replay_mode~=1 then call(p,'game_over')end;T.tick(p.state_time,scale);return
    end
    p.state=0;call(p,'set_scale',1);D.circle(p.areas,p.pos,32,16,30,150);w.bombs=3;call(p,'resource','bombs')
    p.death_pos={x=p.pos.x,y=p.pos.y,z=p.pos.z};M.quantize(p,0,480);T.set(p.iframes,280);T.reset(p.state_time)
end
function State.update(p,input,scale)
    local w=p.controller.world;scale=f(scale);p.power=w.power
    if p.state==0 then
        p.fixed.y=bit.tobit(480*128-trunc(bit.tobit(p.state_time.current*80*128)/60));p.pos.y=f(p.fixed.y/128)
        for _,o in ipairs(p.main_options)do o.jump=true end
        local center,radius
        if p.state_time.current>=30 then center,radius=p.pos,640;call(p,'cancel_bullets',center,radius,0)
        else center=p.death_pos;radius=f(f(f(p.state_time.current*512)/30)+64);call(p,'cancel_lasers',center,radius,0,1);radius=f(radius*.25)end
        call(p,'cancel_lasers',center,radius,0,0)
        if p.state_time.current>=60 then p.state=1;T.set(p.state_time,0);normal(p,input,scale)end
    elseif p.state==1 then normal(p,input,scale)
    elseif p.state==4 then
        if p.state_time.current>=8 then State.lose_life(p);dead(p,scale)
        elseif w.main_bomb~=nil and input.bomb_pressed and can(p,'main')then
            call(p,'bomb_activate','main');State.recover(p)
            if can(p,'subseason')and input.release_pressed then call(p,'bomb_activate','subseason');State.recover(p)end
        end
    elseif p.state==2 then dead(p,scale)
    elseif p.state==3 then if p.state_time.current==15 then call(p,'clear_lasers',1,0)end
    else error('TH16自机状态未知：'..tostring(p.state))end
    scale=f(call(p,'scale'));D.update(p.areas,scale)
    local vm=p.vm;vm.flags_lo=bit.band(vm.flags_lo,bit.bnot(0x60000))
    if p.iframes.current>0 then
        T.decrement(p.iframes,scale)
        if p.state_time.current~=p.state_time.previous and p.state_time.current%3==0 then vm.color_2={0,0,255,255};vm.flags_lo=bit.bor(vm.flags_lo,0x20000)end
    elseif bit.band(p.flags,32)~=0 then
        if p.state_time.current%8<4 then vm.color_2={255,0,0,255};vm.flags_lo=bit.bor(vm.flags_lo,0x20000)end;call(p,'afterimage',true)
    elseif p.multiplier>f(1.01)then
        if p.state_time.current%8<4 then vm.color_2={255,255,0,255};vm.flags_lo=bit.bor(vm.flags_lo,0x20000)end;call(p,'afterimage',false)
    end
    p.multiplier=1;p.push_velocity={x=0,y=0,z=0};call(p,'update_body',scale)
    local visual=1
    if bit.band(p.flags,16)~=0 then
        if p.scale_i.duration~=0 then p.player_scale=I.step(p.scale_i,scale)[1];visual=p.scale_i.duration~=0 and p.state_time.current%3==0 and 1 or p.player_scale
        else visual=p.player_scale end
    end
    vm.scale[1],vm.scale[2]=visual,visual;vm.flags_lo=bit.bor(vm.flags_lo,8);K.refresh(p)
    local factor=bit.band(p.flags,16)~=0 and p.player_scale or 1
    local half={};for _,k in ipairs({'x','y','z'})do half[k]=f(p.item_half[k]*.5)end
    p.item_collect_box=box(p,half,factor);p.item_attract_box_focused=box(p,p.attract_half,factor);p.item_attract_box_unfocused=box(p,p.item_half,factor)
    T.tick(p.state_time,scale);T.tick(p.stage_time,scale);T.tick(p.shot_stage_time,scale)
    if not call(p,'dialogue')and w.manager~=nil and w.manager.enemy_count_real~=0 and not call(p,'game_cleared')
      and p.shot_stage_time.current>=20 and bit.band(p.flags,20)==0 then Shots.shooting.tick(p,input.shot,scale)
    else Shots.shooting.disable(p)end
    Shots.update(p,scale);return 1
end
return State
