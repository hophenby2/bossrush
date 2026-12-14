-- TH11自机的固定点移动、子机、SHT发射和256槽子弹执行层。
-- 来源：SecondaryPlayerMovement/EmitterReset/EmitterMotion/Pattern/Projectile/Damage。
-- 生死、灵击和资源事件由本作控制器调用；本文件不借用其他作品的机体数值。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local tables=dofile('mod/GAME/original/11/players.lua').tables
local constants=dofile('mod/GAME/original/11/player_constants.lua')
local Touch=dofile('mod/GAME/original/native_touch.lua')
local f=V.f32
local P={}
local function trunc(n)return n<0 and math.ceil(n)or math.floor(n)end
local function difference(target,current)
    if target-current>f(math.pi)then return f(target-(current+f(2*math.pi)))end
    if current-target>f(math.pi)then return f(target-(current-f(2*math.pi)))end
    return f(target-current)
end
local function event(p,name,...)return assert(p.host.event,'TH11自机事件接口缺失')(name,p,...)end
local function animation(p,id,inline)
    return OriginalANM.new(11,p.archive,id,nil,nil,assert(inline and p.host.random or p.host.animation_random))
end
local function point(p,offset,index)
    local base=(offset-p.data.option_position_base)/8
    return assert(p.data.option_positions[base+index+1],'TH11子机原始位置表越界')
end
function P.new(selection,host,options)
    options=assert(options);assert(selection>=0 and selection<6 and selection==math.floor(selection))
    local character=math.floor(selection/3);local name=string.format('pl%02d%s',character,string.char(97+selection%3))
    local data=assert(tables[name]);local p={selection=selection,character=character,archive=string.format('pl%02d',character),data=data,host=assert(host),
        x=0,y=400,fixed_x=0,fixed_y=51200,previous_x=0,previous_y=0,direction=0,focused=false,
        angle=0,movement={0,0},remembered={0,0},blend=30,multiplier=0,options={},shots={},effects={},
        power=assert(options.power),option_count=-1,shoot_time=-1,shoot_previous=-2,shot_count=0,frame=0}
    p.power_unit=data.power_unit;p.maximum_power=data.power_levels*data.power_unit;p.half_size=constants.hitbox[character+1]*.5
    assert(p.power>=0 and p.power<=p.maximum_power,'TH11初始火力越界')
    p.speeds={};for i,n in ipairs(data.speed)do p.speeds[i]=trunc(n*128)end
    p.vm=animation(p,0,true);P.reset_options(p);return p
end
function P.reset_options(p)
    local count=math.floor(p.power/p.power_unit)
    if count==p.option_count then return end
    if p.option_count==0 then p.angle=0 end
    p.option_count=count
    local layouts=assert(constants.layouts[p.selection]);local base=count>0 and assert(layouts[count])or 0
    for i=0,count-1 do
        local o={x=p.fixed_x,y=p.fixed_y,offsets={},refresh=true,index=i,flags=0}
        local function offset(slot,address)
            local q=point(p,address,base+i);o.offsets[slot]={trunc(q[1]*128),trunc(q[2]*128)}
        end
        offset(0,0x28);offset(1,p.selection==3 and 0x148 or p.selection==4 and 0x28 or 0x78)
        if p.selection==0 then o.angle=V.normalize(f(i*f(2*math.pi)/count-f(math.pi/2)))
        elseif p.selection==2 then o.polar={point(p,0x28,base+i),point(p,0x78,base+i)};o.angle=0
        elseif p.selection==4 then for slot,address in ipairs({0x28,0x78,0xc8,0x118,0x168})do offset(slot+1,address)end end
        local script=({[0]=20,21,22,[5]=39})[p.selection]
        if p.selection==3 then script=assert(constants.option_scripts[count][i+1])+21
        elseif p.selection==4 then script=p.multiplier+34 end
        o.vm=animation(p,assert(script));p.options[i+1]=o
        if p.power>=p.maximum_power then o.glow=animation(p,({23,24,25,40,41,42})[p.selection+1])end
    end
    for i=count+1,8 do p.options[i]=nil end
end
function P.move(p,input,scale)
    scale=f(scale or 1)
    local left,right,up,down=input.left,input.right,input.up,input.down
    local direction=up and left and 5 or down and left and 7 or up and right and 6 or down and right and 8 or down and 2 or up and 1 or left and 3 or right and 4 or 0
    p.direction,p.focused=direction,input.slow==true
    local speed=p.speeds[p.focused and 2 or 1];local diagonal=p.speeds[p.focused and 4 or 3]
    local dx,dy=0,0
    if direction==1 then dy=-speed elseif direction==2 then dy=speed elseif direction==3 then dx=-speed elseif direction==4 then dx=speed
    elseif direction==5 then dx,dy=-diagonal,-diagonal elseif direction==6 then dx,dy=diagonal,-diagonal
    elseif direction==7 then dx,dy=-diagonal,diagonal elseif direction==8 then dx,dy=diagonal,diagonal end
    if p.touch_motion then
        local factor=p.selection==2 and not input.shoot and not input.slow and(p.moving_frames or 0)>=10 and 2 or 1
        local tx,ty=p.touch_motion(p.fixed_x,p.fixed_y,speed*factor,scale)
        if tx then dx,dy=tx/factor,ty/factor;direction=Touch.direction(dx,dy);p.direction=direction end
    end
    if p.fire_count==99 then dx=-150 elseif p.fire_count==100 then dx=150 end
    local script
    if dx<0 and p.previous_x>=0 then script=1 elseif dx>0 and p.previous_x<=0 then script=3
    elseif dx==0 and p.previous_x<0 then script=2 elseif dx==0 and p.previous_x>0 then script=4 end
    if script then p.vm=animation(p,script+(p.special_animation and 26 or 0),true)end;p.previous_x,p.previous_y=dx,dy
    if p.focused then
        if not p.focus_vm then p.focus_vm=OriginalANM.new(11,'bullet',74,nil,nil,p.host.animation_random)end
    elseif p.focus_vm then
        OriginalANM.signal(p.focus_vm,1);p.effects[#p.effects+1]={vm=p.focus_vm,x=p.x,y=p.y};p.focus_vm=nil
    end
    if p.selection==2 then
        if not input.shoot and not input.slow then p.moving_frames=(p.moving_frames or 0)+1
            if p.moving_frames>10 then dx,dy=dx+dx,dy+dy;event(p,'fast_move_afterimage')end
        else p.moving_frames=0 end
    end
    p.movement={f(dx*scale),f(dy*scale)};if direction~=0 then p.remembered={unpack(p.movement)}end
    p.fixed_x=bit.tobit(p.fixed_x+trunc(p.movement[1]));p.fixed_y=bit.tobit(p.fixed_y+trunc(p.movement[2]))
    -- 紫的横向穿屏状态由控制器在限位前调用，保持原始整数坐标。
    if p.selection==0 then assert(p.host.wrap,'TH11紫机体穿屏状态未接入')(p,input)end
    if not p.fire_count or p.fire_count<99 then
        p.fixed_x=math.max(-0x5c00,math.min(0x5c00,p.fixed_x));p.fixed_y=math.max(0x1000,math.min(0xd800,p.fixed_y))
    end
    p.x,p.y=f(p.fixed_x/128),f(p.fixed_y/128)
    if p.selection==1 then
        if direction==0 and not input.shoot and not input.slow then p.still_frames=(p.still_frames or 0)+1;if p.still_frames>10 then event(p,'attract_items')end
        else p.still_frames=0 end
    end
    if p.selection==4 and input.change then
        p.multiplier=(p.multiplier+1)%5
        for _,o in ipairs(p.options)do o.vm=animation(p,p.multiplier+34);o.offsets[1]=o.offsets[p.multiplier+2];o.offsets[0]=o.offsets[1]end
    end
    for _,o in ipairs(p.options)do
        local offset=o.offsets[p.focused and 1 or 0];local x,y=bit.tobit(p.fixed_x+offset[1]),bit.tobit(p.fixed_y+offset[2])
        if p.selection==0 then
            local radius=p.focused and 24 or 64
            x,y=bit.tobit(p.fixed_x-trunc(f(math.cos(o.angle)*radius)* -128)),bit.tobit(p.fixed_y-trunc(f(math.sin(o.angle)*radius)* -128))
            o.angle=V.normalize(f(o.angle+f(.10471976)))
            if x< -0x6600 then x=x+0xcc00;o.refresh=true;o.flags=1
            elseif x>0x6600 then x=x-0xcc00;o.refresh=true;o.flags=1
            else if o.flags==1 then o.refresh=true end;o.flags=0 end
        elseif p.selection==2 then
            if o.index==0 and not p.focused and(math.abs(p.movement[1])>.001 or math.abs(p.movement[2])>.001)then
                local target=f(math.atan2(p.remembered[2],p.remembered[1]));local diff=V.normalize(difference(target,p.angle));local magnitude=math.abs(diff)
                if magnitude<f(.19634955)then p.angle=target
                else p.angle=V.normalize(f(p.angle+V.normalize(f(diff/(magnitude<f(.7853982)and 3 or 5)))))end
            end
            local q=o.polar[p.focused and 2 or 1];o.angle=V.normalize(f(q[1]+p.angle))
            x,y=bit.tobit(p.fixed_x-trunc(f(math.cos(o.angle)*q[2])* -128)),bit.tobit(p.fixed_y-trunc(f(math.sin(o.angle)*q[2])* -128))
        end
        if o.refresh then o.x,o.y,o.refresh=x,y,false
        elseif p.blend>=30 then
            local mx,my=trunc(bit.tobit(bit.tobit(x-o.x)*p.blend)/100),trunc(bit.tobit(bit.tobit(y-o.y)*p.blend)/100)
            if mx~=0 or my~=0 then o.x,o.y=bit.tobit(o.x+mx),bit.tobit(o.y+my)else o.x,o.y=x,y end
        end
    end
end
local function target(p,x,y,radius)
    local found,limit=nil,radius*radius;local node=assert(p.host.scene)().head
    while node do local a=node.actor
        if not a.done and bit.band(a.flags,0xc00021)==0 then
            local dx,dy=f(x-a.world.position[1]),f(y-a.world.position[2]);local distance=f(dx*dx+dy*dy)
            if distance<limit then found,limit=a,distance end
        end;node=node.next
    end
    return found
end
function P.spawn(p,row,position)
    local slot=1;while p.shots[slot]and p.shots[slot].state~=0 do slot=slot+1;if slot>256 then return false end end
    local x,y=position and position[1]or p.x,position and position[2]or p.y;local emitter=row.option>0 and assert(p.options[row.option])or nil
    if emitter then x,y=f(emitter.x/128),f(emitter.y/128)end
    local angle,speed=row.angle,row.speed
    if angle>=1000 and emitter then
        angle=V.normalize(f(emitter.angle+p.host.random:Float(-1,1)*f(math.pi)/12))
        local random=p.host.random:Float(-1,1);speed=f(random+random+speed)
    elseif angle>=995 and emitter then angle=V.normalize(emitter.angle)
    else angle=V.normalize(angle)end
    local vx,vy=f(math.cos(angle)*speed),f(math.sin(angle)*speed)
    local b={state=1,row=row,x=f(row.position[1]-vx+x),y=f(row.position[2]-vy+y),z=0,angle=angle,speed=speed,
        vx=vx,vy=vy,frame=0,damage=row.damage,acceleration=0,vm=animation(p,row.animation+5),target=nil}
    local callback=row.callbacks[1]
    if row.retaliation and p.tracked and not p.tracked.done and math.abs(p.tracked.world.position[1])<=224 then b.target=p.tracked end
    if callback==2 then b.angle=V.normalize(emitter.vm.vars[10004]or 0) -- ResetAnimationVm将浮点变量清零。
    elseif callback==3 then b.acceleration=f(p.host.random:Float(-1,1)*f(.002))
    elseif callback~=0 and callback~=1 then error('TH11自机出生回调尚未接入：'..callback)end
    assert(row.callbacks[3]==0 and row.callbacks[4]==0,'TH11射击表含未接入的其他/命中回调')
    p.shots[slot]=b;p.shot_count=p.shot_count+1
    if row.sound>=0 then event(p,'sound',row.sound,b.x)end
    return true
end
function P.fire(p,shoot,scale)
    scale=f(scale or 1)
    if p.shoot_time<0 then if not shoot or(p.fire_count or 0)>=99 then return end;p.shoot_time,p.shoot_previous=0,-1 end
    local current=trunc(p.shoot_time)
    if current~=p.shoot_previous then
        local level=math.floor(p.power/p.power_unit)
        level=level+(p.data.power_levels+1)*(p.selection==4 and p.multiplier or p.focused and 1 or 0)
        local group=assert(p.data.groups[level+1],'TH11射击等级越界')
        for _,row in ipairs(group.shots)do if current%row.interval==row.phase then P.spawn(p,row)end end
    end
    p.shoot_previous=current
    if current>=14 then
        p.shoot_time=shoot and f(p.shoot_time-(scale>f(.99)and scale<f(1.01)and 14 or f(14*scale)))or -1
        if not shoot then p.shoot_previous=-2 end
    else p.shoot_time=f(p.shoot_time+(scale>f(.99)and scale<f(1.01)and 1 or scale))end
end
function P.step_shot_animations(p,scale)
    for _,o in ipairs(p.options)do OriginalANM.step(o.vm,scale);if o.glow then OriginalANM.step(o.glow,scale)end end
    if p.focus_vm then OriginalANM.step(p.focus_vm,scale)end
    for i=#p.effects,1,-1 do local vm=p.effects[i].vm;OriginalANM.step(vm,scale);if vm.finished and not vm.visible then table.remove(p.effects,i)end end
    for _,b in ipairs(p.shots)do if b.state~=0 then OriginalANM.step(b.vm,scale or 1)end end
end
function P.advance_shots(p,scale)
    scale=f(scale or 1)
    for _,b in ipairs(p.shots)do
        if b.state~=0 then
            local callback=b.row.callbacks[2]
            if b.state==1 and b.row.retaliation then
                local a=b.target
                if a and(a.done or bit.band(a.flags,0xc00021)~=0)then b.target=nil;a=nil end
                if not a then b.speed=math.min(16,f(b.speed+f(.1)))
                else
                    local angle=f(math.atan2(f(a.world.position[2]-b.y),f(a.world.position[1]-b.x)));local d=difference(angle,b.angle)
                    if b.frame>=240 then b.speed=f(b.speed+f(.2))
                    else
                        if math.abs(d)<f(.7853982)then if math.abs(d)<f(.2617994)then b.speed=math.min(16,f(b.speed+f(.1)))end
                        else b.speed=math.max(4,f(b.speed-f(.3)))end
                        b.angle=V.normalize(f(d*f(.1)+b.angle))
                    end
                end
                if b.frame>=120 then b.state=0;b.vm.visible=false;b.vm.finished=true end
            elseif b.state==1 and callback==1 then
                if not b.target then b.target=target(p,b.x,f(b.y-128),80)end
                local a=b.target
                if a and not a.done and bit.band(a.flags,0xc00021)==0 then
                    local angle=f(math.atan2(f(a.world.position[2]-b.y),f(a.world.position[1]-b.x)));local d=difference(angle,b.angle)
                    if b.frame>=40 then b.speed=f(b.speed+f(.2))
                    else
                        if math.abs(d)>=f(2.0943952)then d=0 end
                        if math.abs(d)<f(.7853982)then if math.abs(d)<f(.2617994)then b.speed=math.min(16,f(b.speed+f(.1)))end
                        else b.speed=math.max(4,f(b.speed-f(.3)))end
                        b.angle=V.normalize(f(d*f(.04)+b.angle))
                    end
                else b.target=nil;b.speed=math.min(16,f(b.speed+f(.1)))end
            elseif b.state==1 and callback==2 then
                b.vy=f(b.vy-f(assert(p.host.special_active)()and .6 or .38));b.vx=f(b.acceleration+b.vx)
                b.angle=V.normalize(f(math.atan2(b.vy,b.vx)));b.speed=f(math.sqrt(f(b.vx*b.vx+b.vy*b.vy)))
            elseif callback~=0 and callback~=1 and callback~=2 then error('TH11自机更新回调未接入：'..callback)end
            b.vx,b.vy=f(math.cos(b.angle)*b.speed),f(math.sin(b.angle)*b.speed)
            b.x,b.y=f(b.x+f(b.vx*scale)),f(b.y+f(b.vy*scale))
            local sprite=b.vm.data.sprites[b.vm.sprite]
            if sprite and b.frame>=10 then
                local width,height=sprite[5]*b.vm.scale[1],sprite[4]*b.vm.scale[2]
                local outside=b.x+width<=-192 or b.x-width>=192 or b.y+height<=0 or b.y-height>=448
                if outside and not(b.row.kind==2 and b.x> -224 and b.x<224 and b.y>=-32)then b.state=0 end
            end
            if b.vm.finished and not b.vm.visible then b.state=0 end
            b.frame=b.frame+1
        end
    end
    p.frame=p.frame+1
end
function P.sample_damage(p,x,y,width,height)
    local damage=0;local left,top,right,bottom=f(x-width*.5),f(y-height*.5),f(x+width*.5),f(y+height*.5)
    for _,b in ipairs(p.shots)do
        if b.state==1 then
            local r=b.row;local l,t,rr,bb=f(b.x-r.hitbox[1]*.5),f(b.y-r.hitbox[2]*.5),f(b.x+r.hitbox[1]*.5),f(b.y+r.hitbox[2]*.5)
            if t<=bottom and right>=l and top<=bb and left<=rr and t>=0 then
                damage=bit.tobit(damage+b.damage);OriginalANM.interrupt(b.vm,2)
                if r.kind~=1 then
                    local angle=b.vm.rotation[3];local active=assert(p.host.special_active)()
                    b.vm=animation(p,r.hit_script+(r.kind==2 and active and 6 or 5));b.vm.rotation[3]=angle
                    if r.kind==2 and active then damage=bit.tobit(damage+trunc(b.damage/3))end
                    b.z,b.state,b.speed=f(.1),2,f(b.speed*.125)
                elseif b.damage>1 then b.damage=math.max(1,trunc(b.damage/10))end
                if r.kind==2 then event(p,'sound',50,b.x)
                elseif r.kind==3 then event(p,'damage_region',b.x,b.y,32,1.4,13,trunc(b.damage/3))end
            end
        end
    end
    return damage
end
function P.draw_body(p)
    OriginalANM.draw(p.vm,p.x,224-p.y)
    for _,o in ipairs(p.options)do OriginalANM.draw(o.vm,o.x/128,224-o.y/128);if o.glow then OriginalANM.draw(o.glow,o.x/128,224-o.y/128)end end
    if p.focus_vm then OriginalANM.draw(p.focus_vm,p.x,224-p.y)end
    for _,effect in ipairs(p.effects)do OriginalANM.draw(effect.vm,effect.x,224-effect.y)end
end
function P.draw_shots(p)
    for _,b in ipairs(p.shots)do if b.state~=0 then OriginalANM.draw(b.vm,b.x,224-b.y,nil,nil,nil,nil,nil,nil,b.vm.follow and -b.angle*180/math.pi or nil)end end
end
return P
