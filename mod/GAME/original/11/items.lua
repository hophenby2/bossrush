-- Item/ItemUpdate/SecondaryPlayerDrop：150普通槽与2048消弹道具槽保持独立。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local P=dofile('mod/GAME/original/11/player.lua')
local constants=dofile('mod/GAME/original/11/player_constants.lua')
local rewards=dofile('mod/GAME/original/11/reward_constants.lua')
local f=V.f32
local I={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function event(i,name,...)return assert(i.host.event)(name,...)end
local function gauge(i,n)local c=i.controller;c.gauge=math.max(-1024,math.min(1024,bit.tobit(c.gauge+n)))end
local function bind(i,o)o.vm=OriginalANM.new(11,'bullet',o.visible+0x60,nil,nil,i.random)end
function I.new(controller,random,host,difficulty)
    return{controller=controller,random=random,host=host,slots={},head=0,history_count=0,count=0,frames=0,
        gauge=0,collision_gauge=0,gauge_time=0,graze=0,fragments=0,score=0,popups={},popup_head=0,
        value=assert(rewards.initial_value[difficulty+1]),minimum_value=assert(rewards.initial_value[difficulty+1]),
        maximum_value=assert(rewards.maximum_value[difficulty+1])}
end
function I.spawn(i,x,y,kind,angle,speed)
    local index,group
    if kind~=8 then
        for n=1,150 do if not i.slots[n]or i.slots[n].state==0 then index=n;break end end
        if not index then return end
        x=math.max(-192,math.min(192,x))
        if i.controller.player.power>=i.controller.player.maximum_power and(kind==1 or kind==4 or kind==10 or kind==11)then kind=9 end
        if kind==5 then event(i,'effect',0x73,x,y);event(i,'sound',52,x)end
    else
        i.history_count=bit.tobit(i.history_count+1);index=151+i.head
        local count=i.history_count;group=count>=1024 and i.head%32+16 or count>=512 and i.head%16+8 or count>=256 and i.head%8+4 or i.head%4
        i.head=(i.head+1)%2048
        if i.slots[index]and i.slots[index].state~=0 then return end
    end
    local o={kind=kind,visible=kind==10 and 1 or kind==11 and 4 or kind,x=x,y=y,vx=f(math.cos(angle)*speed),vy=f(math.sin(angle)*speed),
        time=-1,fraction=-1,state=kind==8 and 5 or 1,delay=group,speed=0}
    if o.state~=5 then bind(i,o)end;i.slots[index]=o;return o
end
function I.effect(i,a,random)
    local effect=a.effect;local origin=a.world.position
    if effect.id>0 then I.spawn(i,origin[1],origin[2],effect.id,f(-math.pi/2),f(2.2))end
    local angle=random:Float(-math.pi,math.pi)
    for kind=1,11 do for _=1,effect.values[kind]or 0 do
        local scale=f(.5+random:Float(0,1)*.5)
        I.spawn(i,f(origin[1]+scale*f(math.cos(angle)*effect.width)),f(origin[2]+scale*f(math.sin(angle)*effect.height)),kind,f(-math.pi/2),f(2.2))
        angle=V.normalize(f(angle+f(math.pi/2)+random:Float(-math.pi,math.pi)*.25))
    end end
    effect.id,effect.values=0,{}
end
function I.score(i,n)i.score=math.min(999999999,bit.tobit(i.score+trunc(n/10)));event(i,'score',i.score*10)end
function I.popup(i,n,o)
    i.popup_head=i.popup_head%10+1;i.popups[i.popup_head]={value=n,x=o.x,y=o.y,time=-1,fraction=-1}
end
local function life(i)
    local c=i.controller;c.lives=c.lives+1
    if c.lives>9 then c.lives=9 else event(i,'sound',44,0)end
end
local function add_power(i,amount)
    local p=i.controller.player
    if p.power>=p.maximum_power then return false end
    p.power=math.min(p.maximum_power,p.power+amount)
    return trunc((p.power-amount)/p.power_unit)~=trunc(p.power/p.power_unit)
end
local function pickup(i,o)
    local c=i.controller;local p=c.player;local kind=o.kind;local convert=false
    if kind==1 or kind==10 or kind==6 or kind==4 or kind==11 then
        local amount=kind==6 and 1 or(kind==1 or kind==10)and p.maximum_power or p.power_unit
        if add_power(i,amount)then
            P.reset_options(p);I.popup(i,-1,o);event(i,'sound',29,o.x)
            gauge(i,(kind==4 or kind==11)and 24 or 12);convert=p.power>=p.maximum_power
        elseif kind==4 or kind==11 then I.popup(i,trunc(p.power/2),o)end
    elseif kind==2 then
        local hundreds=trunc(i.value/100);local base=hundreds-hundreds%10;local graze=math.min(899,trunc(i.graze/100))
        local value
        if i.gauge<10000 then value=trunc((trunc(i.gauge*100/10000)+graze)*base/100);value=math.max(10,value-value%10)
        else value=trunc(base*(graze+100)/100);value=value-value%10 end
        I.popup(i,value,o);I.score(i,value)
    elseif kind==5 then
        if c.lives>=9 then i.fragments=0 else i.fragments=i.fragments+1;if i.fragments>=5 then i.fragments=0;life(i)end end;gauge(i,256)
    elseif kind==7 then life(i);gauge(i,256)
    elseif kind==3 then I.popup(i,100,o);i.value=math.min(i.maximum_value,bit.tobit(i.value+10000))
    elseif kind==8 then i.value=math.min(i.maximum_value,bit.tobit(i.value+10));I.score(i,10)
    elseif kind==9 then I.popup(i,10,o);i.value=math.min(i.maximum_value,bit.tobit(i.value+1000))
    else error('TH11未知道具类别：'..kind)end
    o.state=0;event(i,'sound',20,o.x);return convert
end
function I.convert(i)
    for index=1,150 do local o=i.slots[index]
        if o and o.state~=0 and(o.kind==1 or o.kind==4 or o.kind==10 or o.kind==11)then
            o.state=0;I.spawn(i,o.x,o.y,9,f(-math.pi/2),f(2.2));event(i,'effect',0x73,o.x,o.y)
        end
    end
end
function I.attract(i)
    for _,o in pairs(i.slots)do if o.state==1 then o.state=3;o.speed=i.controller.player.data.raw_radii[2]end end
end
function I.graze(i,x,y)
    i.graze=math.min(99999999,i.graze+1);i.collision_gauge=math.min(13000,i.collision_gauge+100);i.gauge_time=10
    event(i,'effect',0x9c,i.controller.player.x,i.controller.player.y)
end
local function clock(o,scale)
    local step=scale>f(.99)and scale<f(1.01)and 1 or scale
    o.fraction=f(o.fraction+step);o.time=trunc(o.fraction)
end
function I.update(i,scale)
    local c=i.controller;local p=c.player;local convert=false;i.count=0
    if i.frames>=90 and not c.blocked then
        if p.y<128 then
            if i.gauge<10000 then i.gauge=math.min(10000,i.gauge+5000)else i.gauge=i.gauge+(p.y<64 and 16 or p.y<80 and 12 or 9)end
        else i.gauge=math.max(0,i.gauge-30)end
        if i.gauge_time<=0 then i.collision_gauge=math.max(0,i.collision_gauge-30)end
        i.gauge_time=i.gauge_time-scale;i.gauge=math.min(13000,i.gauge);i.collision_gauge=math.min(i.collision_gauge,i.gauge)
    end
    i.history_count=0
    for index=1,2198 do local o=i.slots[index]
        if o and o.state~=0 then
            if o.state==5 then o.delay=o.delay-1;if o.delay<0 then o.state=2;bind(i,o)end
            else
                local attract=o.state==3 or o.state==4
                local speed=p.data.raw_radii[2]
                if o.state==1 then
                    if(c.mode==2 or c.mode==4 or o.time<40 and p.y>=128 or i.gauge<10000 and p.y>=128)and not c.blocked then
                        o.x,o.y=f(o.x+o.vx*scale),f(o.y+o.vy*scale);o.vy=f(o.vy+scale*f(.03));if o.vy>=0 then o.vx=0 end;o.vy=math.min(2,o.vy)
                        if o.y>472 then o.state=0 end
                    else o.state,o.speed,attract=3,speed,true end
                elseif o.state==2 then
                    o.x,o.y=f(o.x+o.vx*scale),f(o.y+o.vy*scale);o.vy=f(o.vy+scale*f(.03))
                    if o.vy>=0 then o.state,o.speed,attract=3,speed,true
                    elseif o.y>472 then o.state=0;gauge(i,-4)end
                end
                if attract then
                    local dx,dy=p.x-o.x,p.y-o.y;local angle=dx==0 and dy==0 and f(math.pi/2)or f(math.atan2(dy,dx))
                    o.vx,o.vy=f(math.cos(angle)*o.speed),f(math.sin(angle)*o.speed)
                    o.x,o.y=f(o.x+o.vx*scale),f(o.y+o.vy*scale)
                    if o.speed<12 then o.speed=f(o.speed+f(.2))end
                    if c.mode==4 then o.state,o.vx,o.vy=1,0,0 end
                end
                if o.state~=0 and c.mode~=2 then
                    local extent=constants.collect_extent[p.character+1]
                    if math.abs(o.x-p.x)<=extent*.5 and math.abs(o.y-p.y)<=extent*.5 then convert=pickup(i,o)or convert
                    elseif o.state~=3 and o.state~=4 then
                        local range=p.focused and constants.focus_collect_extent[p.character+1]or extent
                        if math.abs(o.x-p.x)<=range and math.abs(o.y-p.y)<=range then o.state,o.speed=4,f(speed/3)end
                    end
                end
                if o.state~=0 then OriginalANM.step(o.vm,scale);clock(o,scale);i.count=i.count+1 end
            end
        end
    end
    for _,o in pairs(i.popups)do if o.time<=60 then o.y=f(o.y-scale*.5);clock(o,scale)end end
    if convert then I.convert(i)end;i.frames=i.frames+1
end
function I.draw(i)
    for index=1,2198 do local o=i.slots[index]
        if o and o.state~=0 and o.vm then
            local y=o.y;local sprite=o.visible+0x158
            if y+16<8 then
                local distance=y+8;y=8;sprite=o.visible+0x161
                o.vm.alpha[1]=trunc(distance/32*255)%256
            else o.vm.alpha[1]=255 end
            OriginalANM.sprite(o.vm,sprite);OriginalANM.draw(o.vm,o.x,224-y)
        end
    end
end
return I
