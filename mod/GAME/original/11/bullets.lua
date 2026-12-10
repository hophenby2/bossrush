-- TH11 BulletSpawn/BulletCommands/BulletRecordUpdate/BulletManagerUpdate。
-- 2000个物理槽，出生/消散仍占槽；按槽序更新，绘制按原作六层再按槽序。
local ffi=require('ffi')
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local G=dofile('mod/GAME/original/11/emitters.lua')
local M=dofile('mod/GAME/original/11/motion.lua')
local types=dofile('mod/GAME/original/11/bullet_types.lua').types
local f=V.f32
local B={}
local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
local function event(pool,name,...)
    assert(pool.host.event,'TH11子弹缺少外部事件接口：'..name)
    assert(pool.host.event(name,...)==true,'TH11子弹事件未接入：'..name)
end
local function anm(pool,kind,color)
    local definition=assert(types[kind],'TH11原始弹型不存在：'..kind)
    return OriginalANM.new(11,'bullet',definition.script,nil,function(sprite)
        if definition.sprites[1]<0 then return sprite end
        return assert(definition.sprites[sprite+color*3+1],'TH11原始弹色/精灵索引越界')
    end,assert(pool.host.random,'TH11子弹ANM随机源缺失'))
end
local function change(pool,b,kind,color,signal)
    b.kind,b.color=kind,color;b.definition=assert(types[kind],'TH11换形弹型缺失')
    b.collision_size=b.definition.collision_size
    b.collision_round=b.definition.clear_kind==2
    b.vm=anm(pool,kind,color)
    if signal then OriginalANM.interrupt(b.vm,2) end
    event(pool,'appearance',b)
end
local function clear(pool,b)
    if b.state~=1 and b.state~=2 then return end
    b.state=3;OriginalANM.interrupt(b.vm,1)
    if b.x+8<=-192 or b.x-8>=192 or b.y+8<=0 or b.y-8>=448 then b.erase=true
    else event(pool,'clear_effect',b) end
end
function B.new(host)
    return {host=assert(host),slots={},cursor=1,count=0,frame=0,emitted=0}
end
B.clear_one=clear
B.change=change
function B.commands(pool,b)
    for budget=1,65536 do
        if b.command_index>=18 then return end
        local c=b.record.patterns[b.command_index]
        local op=tonumber(ffi.cast('uint32_t',c.value4))
        local advance=true
        if op==0 or c.value5==0 and b.flags~=0 then return end
        if op==0x80000000 then
        elseif M.apply(b,c) then
        elseif op==2 then -- 仅出生时读取的动画标记；原命令执行器此处默认空操作。
        elseif op==0x200 then b.countdown=tonumber(c.value2)
        elseif op==0x400 then b.outside_grace=tonumber(c.value2)
        elseif op==0x800 or op==0x1000000 then change(pool,b,tonumber(c.value2),tonumber(c.value3),op==0x1000000)
        elseif op==0x2000 then clear(pool,b)
        elseif op==0x4000 then event(pool,'sound',tonumber(c.value2),b.x)
        elseif op==0x400000 then b.command_index=tonumber(c.value2)-1
        elseif op==0x200000 then b.group=tonumber(c.value2)
        elseif op==0x4000000 then
            local angle,speed=tonumber(c.real0),tonumber(c.real1)
            if angle>=990 then b.angle=V.normalize(f(assert(pool.host.aim)(b)+f(angle-999)))
            elseif angle>=-990 then b.angle=angle end
            if speed>=-990 then b.speed=speed end
            b.vx,b.vy=f(math.cos(b.angle)*b.speed),f(math.sin(b.angle)*b.speed)
        elseif op==0x10000000 then b.vm.blend=c.value2~=0 and 'mul+add' or ''
        elseif op==0x80000 then
            local r=ffi.new(G.Record);r.speed,r.speed2=c.real0,c.real1;r.position.x,r.position.y,r.position.z=b.x,b.y,b.z
            local packed=tonumber(ffi.cast('uint32_t',c.value2))
            r.kind=bit.band(bit.rshift(packed,24),0x7f);r.subtype=ffi.cast('int8_t',bit.rshift(packed,8));r.type=bit.band(bit.rshift(packed,16),255)
            r.count0=c.value3
            b.command_index=b.command_index+1;local next=b.record.patterns[b.command_index]
            r.count1=next.value2;r.angle,r.angle2=next.real0,next.real1;r.flags=next.value3;r.value208=-1
            -- unknown20c是原始word存储的程序起点，不是浮点数值转换。
            ffi.cast('uint32_t*',ffi.cast('uint8_t*',r)+0x20c)[0]=bit.band(packed,255)
            ffi.copy(r.patterns,b.record.patterns,18*24)
            B.emit(pool,r)
            b.command_index=b.command_index+1
            if bit.band(packed,0x80000000)~=0 then clear(pool,b)else advance=false end
        else error('TH11子弹变换未接入：'..op) end
        if advance then b.command_index=b.command_index+1 end
    end
    error('TH11子弹变换程序同帧未收敛')
end
local function spawn(pool,r,column,row,aim,cutoff)
    local slot=pool.cursor
    for scanned=1,2000 do
        if not pool.slots[slot] or pool.slots[slot].state==0 then break end
        slot=slot%2000+1
        if scanned==2000 then return false end
    end
    local p=G.geometry(r,column,row,aim,assert(pool.host.random32))
    if cutoff and cutoff>0 then
        local player=assert(pool.host.player)();local dx,dy=f(p.x-player[1]),f(p.y-player[2])
        if f(dx*dx+dy*dy)<cutoff then return true end
    end
    p.sound=tonumber(r.value208)
    local b=M.new(p,{aim=pool.host.aim,sound=function(id,o)event(pool,'sound',id,o.x)end})
    b.record=ffi.new(G.Record);ffi.copy(b.record,r,ffi.sizeof(G.Record))
    b.command_index=tonumber(ffi.cast('uint32_t*',ffi.cast('uint8_t*',r)+0x20c)[0])
    b.state,b.countdown,b.outside_grace,b.grazed,b.group=1,0,10,false,0
    b.kind,b.color=tonumber(r.type),tonumber(r.subtype);b.definition=assert(types[b.kind],'TH11原始弹型缺失')
    b.collision_round=b.definition.clear_kind==2
    b.vm=anm(pool,b.kind,b.color)
    if r.patterns[0].value4==2 then
        b.state=2;OriginalANM.interrupt(b.vm,tonumber(r.patterns[0].value2)+7)
        b.x,b.y,b.z=f(b.x-f(b.vx*4)),f(b.y-f(b.vy*4)),f(b.z-f(b.vz*4))
    else OriginalANM.interrupt(b.vm,2) end
    pool.slots[slot]=b;b.slot=slot
    B.commands(pool,b);OriginalANM.step(b.vm)
    pool.cursor=slot%2000+1;pool.emitted=pool.emitted+1
    event(pool,'spawn',b)
    return true
end
function B.emit(pool,r,cutoff)
    local aim=assert(pool.host.aim)({x=tonumber(r.position.x),y=tonumber(r.position.y),z=tonumber(r.position.z)})
    local full=false
    for row=0,r.count1-1 do
        for column=0,r.count0-1 do if not spawn(pool,r,column,row,aim,cutoff) then full=true;break end end
        if full then break end
    end
    if bit.band(r.flags,0x80)~=0 then event(pool,'sound',tonumber(r.value204),tonumber(r.position.x)) end
end
function B.clear(pool,radius,position,group,filter,effects)
    for i=1,2000 do
        local b=pool.slots[i]
        if b and b.state~=0 and b.state~=3 and(not filter or b.group==0)and (not group or b.group==group) then
            local dx,dy=b.x-(position and position[1]or 0),b.y-(position and position[2]or 0)
            local expanded=radius and f((b.collision_size or b.definition.collision_size)*.5+radius)
            if not radius or not(f(dx*dx+dy*dy)>f(expanded*expanded))then
                clear(pool,b)
                if effects and not(b.x+2<=-192 or b.x-2>=192 or b.y+2<=0 or b.y-2>=448)then event(pool,'drop',b,8)end
            end
        end
    end
end
function B.update(pool,scale)
    scale=f(scale or 1);pool.count=0;pool.frame=pool.frame+1
    local function move(b,rate)
        local x,y=Affix.position(11,b)
        b.x=f(b.x+f(f(b.vx*scale)*rate));b.y=f(b.y+f(f(b.vy*scale)*rate));b.z=f(b.z+f(f(b.vz*scale)*rate))
        Affix.move(11,b,x,y,Affix.radius11(b))
    end
    for i=1,2000 do
        local b=pool.slots[i]
        if b and b.state~=0 then
            if b.erase then b.state=0
            else
                if b.state==3 then move(b,.5)
                elseif b.state==2 then move(b,.5);if (b.vm.vars[10000]or 0)~=0 then b.state=1 end end
                if b.state==1 then
                    Affix.position(11,b);B.commands(pool,b);M.update(b,scale);move(b,1)
                    local collision=assert(pool.host.collision,'TH11原作子弹判定接口缺失')(b)
                    if collision==1 then clear(pool,b)
                    elseif collision==2 and not b.grazed then b.grazed=true;event(pool,'graze',b)end
                end
                local s=b.vm.data.sprites[b.vm.sprite]
                if s then M.wrap(b,scale,s[4],s[5])end
                if s and b.outside_grace<=0 and (b.x+s[4]*.5<=-192 or b.x-s[4]*.5>=192 or b.y+s[5]*.5<=-64 or b.y-s[5]*.5>=448)then b.state=0 end
                if b.countdown~=0 then b.countdown=b.countdown-1 end
                if b.outside_grace>0 then b.outside_grace=b.outside_grace-1 end
                OriginalANM.step(b.vm,scale)
                if b.vm.finished and not b.vm.visible then b.state=0 end
            end
            if b.state~=0 then pool.count=pool.count+1;event(pool,'update',b)
            else event(pool,'delete',b)end
        end
    end
end
function B.draw(pool)
    local target=Affix.beginDraw(11)
    for layer=0,5 do for i=1,2000 do
        local b=pool.slots[i]
        if b and b.state~=0 and b.definition.draw_layer==layer then
            local rotation=b.vm.follow and -V.normalize(f(b.angle+f(math.pi/2)))*180/math.pi or nil
            if not Affix.giant(11,b,b.vm.alpha and b.vm.alpha[1],b.vm.visible)then OriginalANM.draw(b.vm,b.x,224-b.y,nil,nil,nil,nil,nil,nil,rotation)end
        end
    end end
    Affix.endDraw(target)
end
return B
