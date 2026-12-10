-- TH16 Item.cpp：600普通槽/4096取消槽、六种运动状态、拾取及两个绘制层。
local bit=require('bit')
local A=dofile('mod/GAME/original/16/anm_manager.lua')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local Collect=dofile('mod/GAME/original/16/item_collect.lua')
local Resources=dofile('mod/GAME/original/16/resources.lua')
local Tables=dofile('mod/GAME/original/16/player_tables.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local I={};local pi=f(math.pi)
local scripts={{-1,-1},{112,134},{113,135},{114,136},{115,137},{116,138},{117,139},{118,140},{119,141},
    {120,-1},{121,-1},{122,-1},{123,-1},{124,-1},{125,-1},{-1,-1},{129,-1}}
local piv_values={[9]=true,[10]=true,[11]=true,[12]=true,[13]=true,[14]=true}
local function copy(p)return{x=p.x,y=p.y,z=p.z}end
local function call(m,name,...)return assert(m.host[name],'TH16物品服务未接入：'..name)(...)end
local function polar(p,angle,speed)p.x,p.y=f(math.cos(angle)*speed),f(math.sin(angle)*speed)end
local function offscreen(i)return i.position.y>472 or math.abs(i.position.x)>=200 end
local function graze_speed(m)return Tables.graze_radii[m.world.player.character+1]end
local function fly_angle(m,i)
    local p=m.world.player.pos;local dy,dx=f(p.y-i.position.y),f(p.x-i.position.x)
    return dy==0 and dx==0 and f(pi/2)or f(math.atan2(dy,dx))
end
local function animate(m,old,script)
    local v=A.copy_into(m.world.animations,'bullet',script,old);VM.run(v,call(m,'scale'),false);return v
end
function I.new(world,host)
    local m={world=assert(world),host=assert(host),items={},normal_free={},cancel_free={},total_items_created=0,num_cancel_items_this_frame=0,
        num_items_onscreen=0,unk_1c972e8=0,slowdown=1,count=0}
    m.resources=Resources.new(world,host)
    for n=1,600 do m.normal_free[n]=n end;for n=601,4696 do m.cancel_free[n-600]=n end;return m
end
function I.release(m,i)
    assert(i.state~=0,'TH16物品重复回收');i.state=0;m.count=m.count-1
    local list=i.index<=600 and m.normal_free or m.cancel_free;list[#list+1]=i.index
end
function I.spawn_effect(m,i)
    if i.kind==4 or i.kind==6 or i.kind==15 or i.kind==5 or i.kind==7 then
        A.create(m.world.animations,'effect',101,{i.position.x,i.position.y,i.position.z},0,-1,false)
        call(m,'centered_sound',(i.kind==4 or i.kind==5)and 74 or 48,0)
    end
end
function I.init_animation(m,i)
    i.state=i.kind==16 and 3 or 2
    i.vm=animate(m,i.vm,i.kind==16 and m.world.subseason+129 or scripts[i.kind+1][1])
    if i.vm_2 then i.vm_2.flags_lo=bit.band(i.vm_2.flags_lo,bit.bnot(1));i.vm_2.pc=-1 end
end
function I.spawn(m,kind,position,angle,speed,unused,force)
    assert(kind>=1 and kind<=16,'TH16物品种类越界')
    angle,speed=f(angle),f(speed)
    m.total_items_created=bit.tobit(m.total_items_created+1)
    local cancel=piv_values[kind]or kind==16;local list=cancel and m.cancel_free or m.normal_free
    local index=table.remove(list);if not index then return nil end
    local i=m.items[index]
    if not i then i={index=index,state=0,position={x=0,y=0,z=0},velocity={x=0,y=0,z=0},time=T.new(),angle=0,speed=0,speed_towards_player=0,force=0};m.items[index]=i end
    assert(i.state==0);m.count=m.count+1;i.position=copy(position);i.force=force or 0
    polar(i.velocity,angle,speed);i.velocity.z=0;T.set(i.time,0)
    if cancel then
        i.unk_c64=m.unk_1c972e8;local n=m.num_cancel_items_this_frame;local total=m.total_items_created
        if n>=1024 then i.intangibility=total%32+16 elseif n>=512 then i.intangibility=total%16+8
        elseif n>=256 then i.intangibility=total%8+4 else i.intangibility=total%4 end
        i.state,i.kind,i.unk_c58=6,kind,kind;i.angle,i.speed=angle,speed
    else
        i.state=1;i.position.x=math.max(-192,math.min(192,i.position.x))
        if kind==15 then m.world.item_spawn_count=bit.tobit(m.world.item_spawn_count+1)end
        i.kind=kind==15 and 6 or kind;i.speed,i.speed_towards_player,i.intangibility=0,0,0;I.spawn_effect(m,i);i.unk_c58=0
        i.vm=animate(m,i.vm,scripts[i.kind+1][1]);i.vm_2=animate(m,i.vm_2,scripts[i.kind+1][2]);i.vm.color_1={255,255,255,255}
    end
    return i
end
local function wants_auto(m)
    local w=m.world;local p=w.player
    return p.state~=2 and p.state~=4 and Collect.line(w)>p.pos.y
        or w.main_bomb.in_use==1 and w.main_bomb.timer.current<60
        or w.subseason_bomb.in_use==1 and w.subseason_bomb.timer.current<10000
        or w.gui.msg~=nil and w.gui.msg~=0
end
local function integrate(i,scale,slowdown)
    for _,k in ipairs({'x','y','z'})do local delta=f(i.velocity[k]*scale);if slowdown then delta=f(delta*slowdown)end;i.position[k]=f(i.position[k]+delta)end
end
local function fly(m,i,scale,automatic)
    if automatic and not piv_values[i.kind]then m.world.unk_dc=8 end
    polar(i.velocity,fly_angle(m,i),i.speed_towards_player);integrate(i,scale)
    if i.speed_towards_player<12 then i.speed_towards_player=f(i.speed_towards_player+f(.2))end
    if m.world.player.state==4 then i.state=1;i.velocity.x,i.velocity.y=0,0 end
end
local function autocollect(m,i,scale)
    i.speed_towards_player=graze_speed(m);i.state=4;fly(m,i,scale,true)
end
local function falling(m,i,scale)
    if i.intangibility>0 then
        i.intangibility=i.intangibility-1;if i.intangibility==0 then I.spawn_effect(m,i)end;return false
    end
    if wants_auto(m)then autocollect(m,i,scale);return true end
    integrate(i,scale,m.slowdown);i.velocity.y=f(i.velocity.y+f(f(scale*f(.03))*m.slowdown))
    if i.time.current>=32 then
        if m.slowdown<1 then
            local r=assert(m.host.unsafe_random);local y=R.signed(r);local x=R.signed(r);i.vm.pos={x,y,0};i.vm.color_1[1],i.vm.color_1[2]=255,160
        else i.vm.color_1[1],i.vm.color_1[2]=255,255 end
        i.vm.color_1[3],i.vm.color_1[4]=255,255
    end
    if i.velocity.y>=0 then i.velocity.x=0 end;if i.velocity.y>2 then i.velocity.y=2 end
    if offscreen(i)then I.release(m,i);return false end;return true
end
local function move(m,i,scale)
    if i.state==6 then
        i.intangibility=i.intangibility-1;if i.intangibility<0 then I.init_animation(m,i)end;return false
    elseif i.state==1 then return falling(m,i,scale)
    elseif i.state==2 then
        integrate(i,scale);i.velocity.y=f(i.velocity.y+f(scale*f(.03)))
        if i.velocity.y>=0 then
            i.speed_towards_player=graze_speed(m)
            if i.kind~=16 then i.state=4;fly(m,i,scale,true);return true end
            i.state=1;return falling(m,i,scale)
        end
        if offscreen(i)then I.release(m,i);return false end
    elseif i.state==3 then
        integrate(i,scale);i.velocity.y=f(i.velocity.y+f(scale*f(.03)));i.speed=f(i.speed-f(.03));polar(i.velocity,i.angle,i.speed)
        local w=m.world
        if w.main_bomb.in_use==1 and w.main_bomb.timer.current<60 or w.subseason_bomb.in_use==1 and w.subseason_bomb.timer.current<10000 then i.force=1 end
        if i.speed<=0 then
            i.velocity={x=0,y=0,z=0};i.speed=0;i.angle=f(pi/2);i.speed_towards_player=graze_speed(m);i.state=i.force==0 and 1 or 4
            return falling(m,i,scale)
        end
        if offscreen(i)then I.release(m,i);return false end
    elseif i.state==4 then fly(m,i,scale,true)
    elseif i.state==5 then if wants_auto(m)then autocollect(m,i,scale)else fly(m,i,scale,false)end end
    return true
end
local function inside(box,p)return not(box.min.x>p.x or box.min.y>p.y or p.x>box.max.x or p.y>box.max.y)end
function I.update(m,scale,focused)
    scale=f(scale);m.num_cancel_items_this_frame,m.num_items_onscreen=0,0
    for index=1,4696 do local i=m.items[index]
        if i and i.state~=0 and move(m,i,scale)then
            local p=m.world.player;local collected=false
            if p.state~=2 then
                if inside(p.item_collect_box,i.position)then Collect.collect(m,i);call(m,'sound',37,i.position.x);I.release(m,i);collected=true
                elseif i.state~=5 and i.state~=4 and i.state~=3 and inside(focused and p.item_attract_box_focused or p.item_attract_box_unfocused,i.position)and not piv_values[i.kind]then
                    i.state=5;i.speed_towards_player=f(graze_speed(m)/3)
                end
            end
            if not collected then
                if i.vm and bit.band(i.vm.flags_lo,1)~=0 then VM.run(i.vm,scale,false)end
                if i.vm_2 and bit.band(i.vm_2.flags_lo,1)~=0 then VM.run(i.vm_2,scale,false)end
                T.tick(i.time,scale);m.num_items_onscreen=m.num_items_onscreen+1
            end
        end
    end
    if m.slowdown<1 then m.slowdown=f(m.slowdown+f(.1))end;return 1
end
function I.draw(m,layer)
    for index=1,4696 do local i=m.items[index]
        if i and i.state~=0 and i.vm and bit.band(i.vm.flags_lo,1)~=0 and i.intangibility<=0 and(layer~=0 or i.kind==16)and(layer~=1 or i.kind~=16)then
            i.vm.entity_pos={i.position.x,i.position.y,i.position.z}
            if i.vm_2 then i.vm_2.entity_pos={i.position.x,i.position.y,i.position.z}end
            if i.vm.pos[2]<-8 then
                if i.vm_2 and bit.band(i.vm_2.flags_lo,1)~=0 then
                    local distance=f(i.vm_2.pos[2]+8);i.vm_2.pos[2]=8
                    i.vm_2.color_1[4]=distance>=32 and 255 or math.floor(f(f(distance*f(1/32))*255))%256;call(m,'draw',i.vm_2)
                end;i.unk_c58=1
            else call(m,'draw',i.vm);i.unk_c58=0 end
        end
    end
end
function I.stop(m)
    for _,i in pairs(m.items)do for _,v in ipairs({i.vm,i.vm_2})do for _,child in ipairs(v.children)do A.delete_tree(child)end end end
    m.items={};m.count=0
end
return I
