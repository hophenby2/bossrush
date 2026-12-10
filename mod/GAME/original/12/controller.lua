-- TH12 自机状态0..4、死亡/复活、八帧决死与射击时序；436BA0/4381E0/438370。
local bit=require('bit')
local P=dofile('mod/GAME/original/12/player.lua')
local Shots=dofile('mod/GAME/original/12/player_shots.lua')
local K=dofile('mod/GAME/original/12/collision.lua')
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local C={collision=K}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function event(c,name,...)return assert(c.host.event,'TH12 自机系统事件未接入：'..name)(name,c,...)end
local function timer(n)local t={};Shots.reset_timer(t,n);return t end
local function set_rank(c,n)c.rank=math.max(-1024,math.min(1024,n))end
local function reset_distortion(c)event(c,'contact_distortion')end
function C.new(selection,host,options)
    local c={host=assert(host),flags=0,grace=timer(120),lives=assert(options.lives),bombs=assert(options.bombs),
        rank=options.rank or 0,dialogue=false,frame=0,special_active=false,cheat=false}
    c.host=setmetatable({contact=function(owner)return C.hit(owner)end},{__index=host})
    local playerHost=setmetatable({event=function(name,p,...)return event(c,name,...)end,
        special_active=function()return c.special_active end,
        special_damage=function(...)return assert(host.special_damage,'TH12 Bomb 伤害未接入')(c,...)end},{__index=host})
    c.player=P.new(selection,playerHost,options)
    return c
end
function C.hit(c)
    if c.cheat then return end
    local p=c.player;p.state=4
    local position={p.x,p.y,0};P.effect(p,79,'bullet',position,0)
    for _=1,32 do P.effect(p,80,'bullet',position,0)end
    Shots.reset_timer(p.contact_timer,0);Shots.reset_timer(c.grace,6);P.rebind(p,0)
    event(c,'hit');reset_distortion(c)
end
local function death(c)
    local p=c.player;c.lives=c.lives-1;p.state=2
    Shots.reset_timer(p.contact_timer,0);Shots.reset_timer(c.grace,180);P.rebind(p,0)
    for _,o in ipairs(p.options)do o.active=0
        if o.vm then OriginalANM.signal(o.vm,1)end;if o.glow then OriginalANM.signal(o.glow,1)end
    end
    p.option_count=0;reset_distortion(c);set_rank(c,c.rank-1024);event(c,'death')
end
local function bomb(c)
    assert(c.host.start_special,'TH12 六机体 Bomb 启动未接入')(c)
    c.bombs=math.max(0,math.min(8,c.bombs-1));P.refresh(c.player);event(c,'bomb')
end
local function clear_all(c,filter,items,protect)
    event(c,'sweep_records',filter);event(c,'transition_lasers',items,protect)
end
local function dropped_power(c)
    local p=c.player;p.power=math.max(p.power_unit,p.power-p.power_unit)
    local aim=f(math.atan2(-224,-p.x))
    for i=0,6 do
        local theta=f(i*f(math.pi)/28+aim-f(math.pi/8))
        event(c,'drop',1,{p.x,p.y,0},theta,3)
    end
    P.refresh(p)
end
local function normal(c,input,scale)
    local p=c.player
    if not c.dialogue and p.controls_enabled and not c.special_active and c.bombs>0 and input.spell then bomb(c)end
    if p.contact_timer.current<30 then clear_all(c,1,0,1)end
    P.move(p,input,scale);P.update_offsets(p)
end
function C.update(c,input,scale)
    local p=c.player;scale=f(scale or 1);c.dialogue=assert(c.host.dialogue_active,'TH12 对话状态未接入')()
    p.controls_enabled=assert(c.host.scene_active,'TH12 ECL 场景状态未接入')()
    local time=p.contact_timer.current
    if p.state==0 then
        p.fixed_y=bit.tobit(0xf000-trunc(bit.tobit(time*0x2800)/60));p.y=f(p.fixed_y/128)
        for _,o in ipairs(p.options)do o.refresh=true end
        p.fire_count,p.fire_count2=0,0
        if time>=30 then clear_all(c,1,1,0)
        else
            local radius=f(time*512/30+64);local small=f(time*.25)
            event(c,'clear_circle',c.death_position,radius,0,1);event(c,'clear_circle',c.death_position,small,0,0)
            event(c,'laser_circle',c.death_position,radius,0,1);event(c,'laser_circle',c.death_position,small,0,0)
        end
        if time>=60 then p.state=1;Shots.reset_timer(p.contact_timer,0);normal(c,input,scale)end
    elseif p.state==1 then
        normal(c,input,scale)
    elseif p.state==4 then
        if time>=8 then
            death(c);event(c,'miss_count')
        elseif not c.special_active and c.bombs>0 and input.spell then
            Shots.reset_timer(p.contact_timer,60);bomb(c);p.state=1
        end
    elseif p.state==3 then
        if time==15 then clear_all(c,0,1,0)end
    end
    -- 状态4的死亡入口当帧继续执行状态2，使用刚重置的时钟。
    if p.state==2 then
        time=p.contact_timer.current
        if time==3 then dropped_power(c)end
        if time>=30 then
            if c.lives<0 then event(c,'game_over')
            else
                p.state=0;event(c,'time_scale',1);scale=1
                P.circular_damage(p,{p.x,p.y,0},32,16,30,150)
                if c.bombs<2 then c.bombs=2;event(c,'bomb_stock')end
                c.death_position={p.x,p.y,0};P.quantize(p,0,480)
                Shots.reset_timer(c.grace,280);Shots.reset_timer(p.contact_timer,0)
            end
        end
    end
    p.multiplier=1
    local was_protected=c.grace.current>0
    if was_protected then Shots.tick_timer(c.grace,scale,-1)end
    p.vm.secondary=was_protected and p.contact_timer.current~=p.contact_timer.previous and p.contact_timer.current%3==0
    if p.vm.secondary then p.vm.color2={0,0,255};p.vm.alpha2={255}end
    P.update_embedded(p,scale)
    c.frame=c.frame+1
    if not c.dialogue and p.controls_enabled and p.contact_timer.current%60==0 then set_rank(c,c.rank+1)end
    if not c.dialogue and p.controls_enabled and bit.band(c.flags,0x10)==0 then P.fire(p,input.shoot==true,scale)
    else Shots.reset_timer(p.shoot_timer,-1);p.tracked,p.tracking_locked=nil,false end
    P.advance_shots(p,scale)
end
function C.sample_damage(c,x,y,width,height)
    local damage=P.sample_damage(c.player,x,y,width,height)
    if c.player.state==2 or c.player.state==0 then damage=trunc(damage/5)end
    if c.dialogue then return 0 end
    return damage
end
return C
