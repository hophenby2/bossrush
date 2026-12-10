-- TH11原作自机控制、生死时钟、受弹和伤害采样。灵击的具体对象由本作系统接口执行。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local P=dofile('mod/GAME/original/11/player.lua')
local B=dofile('mod/GAME/original/11/bullets.lua')
local L=dofile('mod/GAME/original/11/lasers.lua')
local Q=dofile('mod/GAME/original/11/clearing.lua')
local X=dofile('mod/GAME/original/11/special.lua')
local Spell=dofile('mod/GAME/original/11/spell.lua')
local f=V.f32
local C={Player=P}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function timer(n)return{current=n or 0,previous=(n or 0)-1,fraction=f(n or 0)}end
local function advance(t,scale,sign)
    local step=scale>f(.99)and scale<f(1.01)and 1 or scale
    t.previous=t.current;t.fraction=f(t.fraction+(sign or 1)*step);t.current=trunc(t.fraction)
end
local function event(c,name,...)return assert(c.host.event,'TH11自机系统事件缺失')(name,c,...)end
function C.new(selection,host,options)
    local c={host=assert(host),mode=0,time=timer(),aux=timer(),status=timer(120),lives=assert(options.lives),
        flags=0,special_active=false,saved_position={0,400,0},regions={},frame=0,gauge=0}
    local phost={random=assert(host.random),animation_random=assert(host.animation_random),event=function(name,_,...)
        if name=='damage_region'then C.region(c,...)end
        return event(c,name,...)
    end,
        scene=function()return assert(c.scene or assert(host.scene)())end,special_active=function()return c.special_active end,
        wrap=function(p,input)return C.wrap(c,p,input)end}
    c.player=P.new(selection,phost,options);X.bind(c,C.region);return c
end
function C.wrap(c,p,input)
    local state=p.fire_count or 0;local ticks=p.wrap_ticks or 0
    if state~=0 then
        if state>=99 or not input.shoot and not input.slow then
            if state==1 or state==3 then
                if p.direction==0 then ticks=0;state=state+1
                elseif p.direction~=(state==1 and 3 or 4)then state=0 end
            elseif state==2 or state==4 then
                if ticks<=8 then
                    if p.direction==(state==2 and 3 or 4)then state=state==2 and 99 or 100;ticks=0;event(c,'sound',state==99 and 47 or 48,p.x);P.reset_options(p)end
                else state=0;ticks=0 end
            elseif state==99 or state==100 then
                if state==99 and p.fixed_x<=-0x6800 then p.fixed_x=p.fixed_x+0xd000;for _,o in ipairs(p.options)do o.refresh=true end
                elseif state==100 and p.fixed_x>=0x6800 then p.fixed_x=p.fixed_x-0xd000;for _,o in ipairs(p.options)do o.refresh=true end end
                if ticks>=45 then state=0;ticks=0 end
            end
        else state=0;ticks=0 end
        ticks=ticks+1
    end
    if state<99 then
        if p.fixed_x< -0x5c00 then if state==0 then state,ticks=1,0 end
        elseif p.fixed_x>0x5c00 then if state==0 then state,ticks=3,0 end end
    end
    p.fire_count,p.wrap_ticks=state,ticks
end
function C.move_to(c,x,y)
    local p=c.player;p.fixed_x,p.fixed_y=trunc(f(x)*128),trunc(f(y)*128);p.x,p.y=f(p.fixed_x/128),f(p.fixed_y/128)
end
local function clear(c,s,radius,position,drops,filter)
    if radius then Q.radius(s,position,radius,drops,filter,filter)
    else Q.all(s,drops,filter)end
end
function C.region(c,x,y,radius,growth,duration,damage)
    for i=1,32 do
        if not c.regions[i]or c.regions[i].time.current<=0 then
            c.regions[i]={x=x,y=y,radius=radius,growth=growth,time=timer(duration),damage=damage,period=4,limit=999999,accumulated=0};return
        end
    end
end
local function special(c)
    assert(c.host.special_apply,'TH11本机体灵击对象尚未接入')(c)
    c.player.power=c.player.power-c.player.power_unit;P.reset_options(c.player)
end
local function begin_death(c)
    c.lives=c.lives-1;c.mode,c.time,c.status=2,timer(-1),timer(180)
    c.gauge=math.max(-1024,math.min(1024,c.gauge-1024))
    c.player.vm=OriginalANM.new(11,c.player.archive,0,nil,nil,c.host.random)
    c.player.options={};c.player.option_count=0
    Spell.invalidate(assert(c.scene),false)
    event(c,'death',c.lives)
end
function C.begin_collision(c)
    c.mode,c.time,c.status=4,timer(),timer(6)
    c.player.vm=OriginalANM.new(11,c.player.archive,0,nil,nil,c.host.random)
    event(c,'collision_effect',c.player.x,c.player.y);event(c,'sound',4,c.player.x)
end
function C.rectangle(c,x,y,width,height)
    local p=c.player;local half=p.half_size
    local l,t,r,b=f(x-width*.5),f(y-height*.5),f(x+width*.5),f(y+height*.5)
    if not(r<p.x-half or b<p.y-half or p.x+half<l or p.y+half<t)then
        if c.mode~=2 and c.mode~=4 and c.mode~=3 and bit.band(c.flags,2)==0 and not c.blocked then
            if c.status.current<=0 and not c.cheat then C.begin_collision(c)end;return 1
        end
    elseif not(x+24<p.x-half or y+24<p.y-half or p.x+half<x-24 or p.y+half<y-24)then return 2 end
    return 0
end
function C.circle(c,x,y,radius)
    local p=c.player;local dx,dy=f(p.x-x),f(p.y-y);local squared=f(dx*dx+dy*dy);local own=f(p.half_size*2)
    if not(own*own+radius*radius<=squared)then
        if not c.blocked and c.mode~=2 and c.mode~=4 and c.mode~=3 and bit.band(c.flags,2)==0 then
            if c.status.current<=0 and not c.cheat then C.begin_collision(c)end;return 1
        end
    else
        local extra=math.max(40,f(radius/2.5))
        if not((own+extra)*(own+extra)+radius*radius<=squared)then return 2 end
    end
    return 0
end
function C.laser(c,l,x,y,width,length,probe)
    local p=c.player;local dx,dy=f(p.x-x),f(p.y-y);local sine,cosine=f(math.sin(-l.angle)),f(math.cos(-l.angle))
    local xx,yy=f(dx*cosine-sine*dy),f(dy*cosine+dx*sine);local outer=f(p.half_size*16)
    if xx-outer>length or yy-outer>width*.5 or xx+outer<0 or yy+outer< -width*.5 then return 0 end
    if xx-p.half_size>length or yy-p.half_size>width*.5 or xx+p.half_size<0 or yy+p.half_size< -width*.5 then return 2 end
    if probe then return 1 end
    if c.blocked or c.mode==2 or c.mode==4 or c.mode==3 or bit.band(c.flags,2)~=0 or c.status.current>0 or c.cheat then return 0 end
    C.begin_collision(c);return 1
end
local function raw_damage(c,x,y,width,height)
    if c.time.current==c.time.previous then return 0 end
    local damage=P.sample_damage(c.player,x,y,width,height)
    for _,r in pairs(c.regions)do
        if r.time.current>0 and(r.time.current==r.time.previous or r.time.current%r.period~=0)then
            local dx,dy=f(r.x-x),f(r.y-y)
            if f(dx*dx+dy*dy)<=f(r.radius*r.radius)then
                damage=bit.tobit(damage+r.damage);r.accumulated=bit.tobit(r.accumulated+r.damage)
                if r.accumulated>=r.limit then r.damage=0 end
            end
        end
    end
    if c.special_active then damage=bit.tobit(damage+assert(c.host.special_damage,'TH11灵击伤害采样缺失')(c,x,y,width,height))end
    -- SecondaryDamage.cpp在每个矩形采样点分别限幅；圆弧回调还会对总和再限幅。
    if damage>=30 then
        damage=trunc(bit.tobit(bit.tobit(damage*3)-90)/5)+30
        if damage>=70 then damage=math.min(80,trunc((damage-50)/5)+50)end
    end
    if damage~=0 then event(c,'damage_score',trunc((trunc(damage/10)+10)/10))end
    return damage
end
function C.sample_damage(c,a,scene)
    scene=scene or assert(c.host.scene)();c.scene=scene
    local active=scene.spell_active
    local extra=active and scene.spell_phase>=0xa5 and scene.spell_phase<=0xae and c.special_active and bit.band(c.flags,4)==0
    if bit.band(a.flags or 0,0x80020)==0x80000 then
        if extra then a.extent[1],a.extent[2]=192,192;a.special_extent=true
        elseif a.special_extent then a.extent[1],a.extent[2]=48,48;a.special_extent=false end
    end
    local position=a.world.position;local damage
    if a.damage_hook and a.damage_hook~=0 then
        assert(a.damage_hook==1,'TH11自机伤害回调越界')
        local vm=assert(a.animations[0]);vm.rotation[1]=f(a.life*f(5.8904862)/a.total_life+f(.3926991))
        local angle=V.normalize(f(vm.rotation[3]-vm.rotation[1]*.5+vm.rotation[1]*.015625));damage=0
        for _=1,31 do
            local x,y=f(math.cos(angle)*vm.scale[2]),f(math.sin(angle)*vm.scale[2])
            damage=bit.tobit(damage+raw_damage(c,f(position[1]+x),f(position[2]+y),16,16))
            angle=V.normalize(f(angle+f(vm.rotation[1]*.03125)))
        end
        if damage>=30 then
            damage=bit.tobit(trunc(bit.tobit((damage-30)*3)/5)+30)
            if damage>=70 then damage=math.min(80,trunc(bit.tobit(damage-50)/5)+50)end
        end
    else damage=raw_damage(c,position[1],position[2],a.extent[1],a.extent[2])end
    if c.mode==2 or c.mode==0 then damage=trunc(damage/5)end
    if active and scene.spell_phase>=0x9e and scene.spell_phase<=0xa1 and(c.special_active or c.status.current>0 or bit.band(c.flags,2)~=0)and bit.band(c.flags,4)==0 then damage=trunc(damage/5)end
    if extra then return 0 end
    return damage
end
function C.update(c,input,scene,scale)
    c.scene=assert(scene);scale=f(scale or 1);local p=c.player
    c.blocked=assert(c.host.blocked,'TH11自机对话状态缺失')()
    P.step_shot_animations(p,scale)
    X.step_animations(c,scale)
    local requested=input.spell and not c.special_active and math.floor(p.power/p.power_unit)~=0
    if c.mode==0 then
        c.gauge=0;p.fixed_y=bit.tobit(0xf000-trunc(c.time.current*0x2800/60));p.y=f(p.fixed_y/128)
        for _,o in ipairs(p.options)do o.refresh=true end;p.fire_count,p.wrap_ticks=0,0
        if c.time.current>=30 then clear(c,scene,nil,nil,false,true)
        else local radius=f(c.time.current*512/30+64);clear(c,scene,radius,c.saved_position,false,true);clear(c,scene,f(radius*.25),c.saved_position,false,false)end
        if c.time.current>=60 then c.mode,c.time=1,timer()end
    end
    if c.mode==1 then
        if not c.blocked and requested then special(c)end
        if c.time.current<30 then clear(c,scene,nil,nil,false,true)end
        local keys={};for k,v in pairs(input)do keys[k]=v end
        if c.aux.current<4 then keys.slow=false;p.blend=30 end
        P.move(p,keys,scale)
    elseif c.mode==4 then
        c.gauge=0
        if c.time.current>=8 then begin_death(c)
        elseif requested then c.time=timer(60);special(c);c.mode=1 end
    end
    if c.mode==2 then
        c.gauge=0
        if c.time.current==3 then
            local power=p.power;p.power=math.max(0,p.power-p.maximum_power);local kinds={1,1,1,1,1,1,1}
            if c.lives<=0 then kinds[4]=6
            else
                local level=math.floor(power/p.power_unit)
                local selected=level>=7 and {1,2,3,4,5,6,7}or level>=6 and {1,2,3,5,6,7}or level>=5 and {2,3,4,5,6}or level>=4 and {2,3,5,6}or(level>=3 or c.lives<3)and {2,4,6}or {3,5}
                for _,i in ipairs(selected)do kinds[i]=4 end
            end
            local angle=f(math.atan2(-224,-p.x))
            for i=0,6 do event(c,'drop',kinds[i+1],p.x,p.y,f(i*f(math.pi)/28+angle-f(.3926991)),3)end
            P.reset_options(p)
        end
        if c.time.current>=30 then
            if c.lives<0 then event(c,'game_over')
            else
                c.mode,c.time,c.status=0,timer(),timer(280);c.saved_position={p.x,p.y,0}
                C.region(c,p.x,p.y,32,16,30,150);p.x,p.y,p.fixed_x,p.fixed_y=0,480,0,0xf000
            end
        end
    elseif c.mode==3 and c.time.current==15 then clear(c,scene,nil,nil,true,false)end
    for _,r in pairs(c.regions)do if r.time.current>0 then r.radius=f(r.radius+r.growth);advance(r.time,scale,-1)end end
    if c.status.current>0 then advance(c.status,scale,-1)end
    p.special_animation=bit.band(c.flags,2)~=0
    OriginalANM.step(p.vm,scale)
    advance(c.time,scale);advance(c.aux,scale)
    -- 原EXE431AC8写4A5744；上游该编译单元将此槽命名为PlayerValue，实际是控制槽。
    if not c.blocked and c.time.current%60==0 then c.gauge=math.max(-1024,math.min(1024,c.gauge+1))end
    if not c.blocked and c.mode==1 then P.fire(p,input.shoot==true,scale)
    else p.shoot_time,p.shoot_previous,p.tracked=-1,-2,nil end
    P.advance_shots(p,scale);X.update(c,scale);c.frame=c.frame+1
end
function C.track(c,a)
    local p=c.player
    if not a.done and bit.band(a.flags,0xc00021)==0 then
        if not p.tracked or p.tracked.done or math.abs(f(p.tracked.world.position[1]-p.x))<math.abs(f(a.world.position[1]-p.x))then p.tracked=a end
    end
end
function C.contact(c,a)
    if c.blocked or c.mode==2 or c.mode==4 or c.mode==3 or bit.band(c.flags,2)~=0 then return 0 end
    local p=c.player;local position=a.world.position
    if a.contact_hook and a.contact_hook~=0 then
        assert(a.contact_hook==1,'TH11体术回调越界')
        local vm=assert(a.animations[0]);local angle=V.normalize(f(vm.rotation[3]-vm.rotation[1]*.5+vm.rotation[1]*.015625))
        local extent=f(a.life*16/a.total_life+4)
        for _=1,32 do
            local x,y=f(position[1]+f(math.cos(angle)*vm.scale[2])),f(position[2]+f(math.sin(angle)*vm.scale[2]))
            C.laser(c,{angle=angle},f(x-f(math.cos(angle)*6)),f(y-f(math.sin(angle)*6)),extent,12,false)
            angle=V.normalize(f(angle+f(vm.rotation[1]*.03125)))
        end
        return 0
    end
    local dx,dy=f(p.x-position[1]),f(p.y-position[2]);local radius=f(a.extent[3]*.5);local squared=f(dx*dx+dy*dy);local own=f(p.half_size*2)
    if not(own*own+radius*radius<=squared)then
        if c.status.current<=0 and not c.cheat then C.begin_collision(c)end;return 1
    end
    local extra=math.max(40,f(radius/2.5))
    return not((own+extra)*(own+extra)+radius*radius<=squared)and 2 or 0
end
local Carrier,ShotLayer,SpecialLayer,CaptureLayer
function C.attach(c,owner)
    if not Carrier then
        Carrier={}
        function Carrier:init(controller,root)
            self.controller,self.owner=controller,root
            self.group,self.layer,self.colli,self.bound=GROUP.PLAYER,LAYER.PLAYER,false,false
            self.x,self.y,self.a,self.b=controller.player.x,224-controller.player.y,controller.player.half_size,controller.player.half_size
            self.protect=0
            self.nextspell,self.death,self.slow,self.dialog,self.lock=0,0,0,false,false
        end
        function Carrier:frame()
            if not IsValid(self.owner)then object.RawDel(self);return end
            local controller=self.controller;local p=controller.player
            self.x,self.y,self.vx,self.vy=p.x,224-p.y,0,0
            self.slow,self.death= p.focused and 1 or 0,controller.mode==2 and 90 or 0
            if self.protect>0 then
                if controller.status.current<self.protect then controller.status=timer(self.protect)end
                self.protect=self.protect-1
            end
        end
        function Carrier:render()
            if self.controller.mode~=2 then
                SetViewMode('world');P.draw_body(self.controller.player)
                self.controller.body_draws=(self.controller.body_draws or 0)+1
            end
        end
        ShotLayer={}
        function ShotLayer:init(controller,root)
            self.controller,self.owner=controller,root;self.group,self.layer,self.colli,self.bound=GROUP.GHOST,LAYER.PLAYER_BULLET,false,false
        end
        function ShotLayer:frame()if not IsValid(self.owner)then object.RawDel(self)end end
        function ShotLayer:render()SetViewMode('world');P.draw_shots(self.controller.player)end
        SpecialLayer={}
        function SpecialLayer:init(controller,root)
            self.controller,self.owner=controller,root;self.group,self.layer,self.colli,self.bound=GROUP.GHOST,LAYER.ENEMY_BULLET+1,false,false
        end
        function SpecialLayer:frame()if not IsValid(self.owner)then object.RawDel(self)end end
        function SpecialLayer:render()SetViewMode('world');X.draw(self.controller)end
        CaptureLayer={}
        function CaptureLayer:init(controller,root)
            self.controller,self.owner=controller,root;self.group,self.layer,self.colli,self.bound=GROUP.GHOST,LAYER.BG-1,false,false
        end
        function CaptureLayer:frame()if not IsValid(self.owner)then object.RawDel(self)end end
        function CaptureLayer:render()X.capture(self.controller)end
        Carrier=Class(object,Carrier,true);ShotLayer=Class(object,ShotLayer,true)
        SpecialLayer=Class(object,SpecialLayer,true);CaptureLayer=Class(object,CaptureLayer,true)
    end
    c.carrier,c.shot_layer=New(Carrier,c,owner),New(ShotLayer,c,owner)
    c.special_layer,c.capture_layer=New(SpecialLayer,c,owner),New(CaptureLayer,c,owner)
    return c.carrier
end
function C.detach(c)
    for _,o in ipairs({c.carrier,c.shot_layer,c.special_layer,c.capture_layer})do if o and IsValid(o)then object.RawDel(o)end end
end
return C
