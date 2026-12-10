-- TH12 SessionActorEmission及原EXE 4099E0/40A020：2000槽、同帧变换重入、出生8帧判定门。
local ffi,bit=require('ffi'),require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local G=dofile('mod/GAME/original/12/emitters.lua')
local M=dofile('mod/GAME/original/12/bullet_motion.lua')
local tables=dofile('mod/GAME/original/12/bullet_types.lua')
local f=V.f32
local B={}
local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
local function event(p,name,...)return assert(p.host.event,'TH12子弹事件未接入：'..name)(name,...)end
local function outside(b,x,y)return b.x+x<=-192 or b.x-x>=192 or b.y+y<=0 or b.y-y>=448 end
local function appearance(p,b,kind,color,signal,birth)
    if b.vm then event(p,'release_animation',b.vm)end
    b.kind,b.color=kind,color;b.definition=assert(tables.types[kind],'TH12弹型不存在：'..kind)
    local d=b.definition;b.collision_size,b.collision_round=d.extent,d.cleanup_mode==2
    local vm=OriginalANM.new(12,'bullet',d.script,nil,function(sprite)
        return d.sprites[1]<0 and sprite or assert(d.sprites[color*3+sprite+1],'TH12弹型精灵越界')
    end,p.host.random,nil,p.host.animation_context)
    b.vm=vm
    local mode=d.cleanup_mode
    if mode==0 then b.cleanup_script=color*2+4
    elseif mode==1 then b.cleanup_script=assert(tables.cleanup_scripts[color+1],'TH12消弹脚本颜色越界')
    elseif mode==2 then b.cleanup_script=-1
    elseif mode==3 then b.cleanup_script=16
    elseif mode==4 then b.cleanup_script=6
    elseif mode==5 then if not birth then b.cleanup_script=12 end
    else error('TH12消弹模式未知：'..mode)end
    if signal then OriginalANM.signal(vm,2)end
    event(p,'appearance',b)
end
function B.clear_one(p,b)
    if b.state~=1 and b.state~=2 then return false end
    b.state=3;OriginalANM.signal(b.vm,1)
    if outside(b,8,8)then b.erase=true
    else b.age,b.fraction=0,0;if b.cleanup_script>=0 then event(p,'clear_effect',b,b.cleanup_script)end end
    return true
end
function B.new(host)return{host=assert(host),slots={},cursor=1,count=0,frame=0,emitted=0}end
function B.commands(p,b)
    for _=1,65536 do
        local i=b.command_index;if i>=18 then return end
        assert(i>=0,'TH12子弹变换索引为负')
        local c=b.record.controls[i];local op=tonumber(c.type);local values=c.values
        if op==0 or c.concurrent==0 and b.flags~=0 or bit.band(op,b.flags)~=0 then return end
        local advance=true
        if op==0x80000000 or op==2 then
        elseif M.apply(b,c)then
        elseif op==0x200 then b.filter=tonumber(values[2].integer)
        elseif op==0x800 or op==0x1000000 then appearance(p,b,tonumber(values[2].integer),tonumber(values[3].integer),op==0x1000000,false)
        elseif op==0x2000 then B.clear_one(p,b)
        elseif op==0x4000 then event(p,'sound',tonumber(values[2].integer),b.x)
        elseif op==0x200000 then b.group=tonumber(values[2].integer)
        elseif op==0x400000 then b.command_index=tonumber(values[2].integer);advance=false
        elseif op==0x4000000 then
            local angle,speed=tonumber(values[0].real),tonumber(values[1].real)
            if angle>=990 then b.angle=V.normalize(f(assert(p.host.aim)(b)+f(angle-999)))elseif angle>=-990 then b.angle=angle end
            if speed>=-990 then b.speed=speed end;b.vx,b.vy=f(math.cos(b.angle)*b.speed),f(math.sin(b.angle)*b.speed)
        elseif op==0x10000000 then b.vm.blend=values[2].integer~=0 and'mul+add'or''
        elseif op==0x80000 then
            local r=ffi.new(G.Record);r.followupSound=-1;r.speed,r.minimumSpeed=values[0].real,values[1].real;r.position.x,r.position.y,r.position.z=b.x,b.y,b.z
            local packed=tonumber(values[2].bits);r.pattern=bit.band(bit.rshift(packed,24),127);r.firstControl=bit.band(packed,255)
            r.variant=ffi.cast('int8_t',bit.rshift(packed,8));r.descriptor=bit.band(bit.rshift(packed,16),255);r.columns=values[3].integer
            b.command_index=i+1;assert(b.command_index<18,'TH12派生发弹缺少后续记录')
            local next=b.record.controls[b.command_index];r.rows=next.values[2].integer;r.angle,r.spread,r.flags=next.values[0].real,next.values[1].real,next.values[3].bits
            ffi.copy(r.controls,b.record.controls,432);B.emit(p,r);b.command_index=b.command_index+1
            if bit.band(packed,0x80000000)~=0 then B.clear_one(p,b)else advance=false end
        else error('TH12子弹变换未接入：'..op)end
        if advance then b.command_index=b.command_index+1 end
    end
    error('TH12子弹变换同帧未收敛')
end
local function spawn(p,r,column,row,reference,cutoff)
    local slot=p.cursor
    for n=1,2000 do if not p.slots[slot]or p.slots[slot].state==0 then break end;slot=slot%2000+1;if n==2000 then return false end end
    local birth=G.geometry(r,column,row,reference,assert(p.host.random32))
    if cutoff and cutoff>0 then local player=assert(p.host.player)();local dx,dy=birth.x-player[1],birth.y-player[2];if f(dx*dx+dy*dy)<cutoff then return true end end
    birth.sound=tonumber(r.followupSound)
    local b=M.new(birth,{aim=p.host.aim,sound=function(id,o)event(p,'sound',id,o.x)end,sprite_size=function(o)
        local s=o.vm.sprite and OriginalANM.sprite_info(o.vm);assert(s,'TH12轨迹出屏检测缺少精灵');return s[4],s[5]end})
    b.record=ffi.new(G.Record);ffi.copy(b.record,r,ffi.sizeof(r));b.command_index=tonumber(r.firstControl)
    b.state,b.filter,b.protection,b.grazed,b.group,b.age,b.fraction,b.cleanup_script=1,0,10,false,0,0,0,0
    appearance(p,b,tonumber(r.descriptor),tonumber(r.variant),false,true)
    if r.controls[b.command_index].type==2 then
        OriginalANM.signal(b.vm,tonumber(r.controls[b.command_index].values[2].integer)+7);b.state=2
        b.x,b.y,b.z=f(b.x-f(b.vx*4)),f(b.y-f(b.vy*4)),f(b.z-f(b.vz*4));b.command_index=b.command_index+1
    else OriginalANM.signal(b.vm,2)end
    p.slots[slot]=b;b.slot=slot;B.commands(p,b);OriginalANM.step(b.vm)
    p.cursor=slot%2000+1;p.emitted=p.emitted+1;event(p,'spawn',b);return true
end
function B.emit(p,r,cutoff)
    local reference=assert(p.host.aim)({x=tonumber(r.position.x),y=tonumber(r.position.y),z=tonumber(r.position.z)})
    local full=false
    for row=0,r.rows-1 do for column=0,r.columns-1 do if not spawn(p,r,column,row,reference,cutoff)then full=true;break end end;if full then break end end
    if bit.band(r.flags,0x80)~=0 then event(p,'sound',tonumber(r.sound),tonumber(r.position.x))end
end
function B.clear(p,center,radius,items,filter,distorted)
    if distorted then radius=f(radius/3)end
    for i=1,2000 do local b=p.slots[i]
        if b and b.state~=0 and b.state~=3 and(not filter or b.filter==0)then
            local dx,dy=f(b.x-center[1]),f(b.y-center[2]);local reach=f(b.collision_size*.5+radius)
            if not(f(dx*dx+dy*dy)>f(reach*reach))then B.clear_one(p,b);if items and not outside(b,2,2)then event(p,'drop',b,9)end end
        end
    end
end
function B.mark_rectangle(p,center,size,items,distorted)
    if distorted then return end
    local left,right,top,bottom=center[1]-size[1]*.5,center[1]+size[1]*.5,center[2]-size[2]*.5,center[2]+size[2]*.5
    for i=1,2000 do local b=p.slots[i]
        if b and b.state~=0 and b.state~=3 then
            local half=b.collision_size*.5
            if not(left>b.x+half or right<b.x-half or top>b.y+half or bottom<b.y-half)then
                b.erase=true;if items then event(p,'drop',b,9)end;event(p,'rectangle_effect',b,96)
            end
        end
    end
end
function B.update(p,scale)
    scale=f(scale or 1);p.count=0;p.frame=p.frame+1
    local function move(b,rate)local x,y=Affix.position(12,b);b.x,b.y,b.z=f(b.x+f(f(b.vx*scale)*rate)),f(b.y+f(f(b.vy*scale)*rate)),f(b.z+f(f(b.vz*scale)*rate));Affix.move(12,b,x,y,b.collision_round and b.collision_size or b.collision_size*.5)end
    local function collision(b)
        local n=assert(p.host.collision,'TH12子弹碰撞接口未接入')(b)
        if n==1 then B.clear_one(p,b)elseif n==2 and not b.grazed then b.grazed=true;event(p,'graze',b)end
    end
    for i=1,2000 do local b=p.slots[i]
        if b and b.state~=0 then
            if b.erase then b.state=0
            else
                if b.state==3 then move(b,.5)
                elseif b.state==2 then
                    move(b,.5);if b.age>=8 then collision(b)end
                    if(b.vm.vars[10000]or 0)~=0 then b.state=1 end
                end
                if b.state==1 then
                    Affix.position(12,b);local settled=false
                    for _=1,65536 do B.commands(p,b);local complete=M.update(b,scale);if b.filter~=0 then b.filter=b.filter-1 end;if complete==0 then settled=true;break end end
                    assert(settled,'TH12子弹运动重入未收敛');move(b,1);collision(b)
                end
                local sprite=b.vm.sprite and OriginalANM.sprite_info(b.vm)
                if sprite then
                    M.wrap(b,scale,sprite[4],sprite[5])
                    if bit.band(b.flags,0x400)==0 and b.protection<1 and(b.x+sprite[4]*.5<=-192 or b.x-sprite[4]*.5>=192 or b.y+sprite[5]*.5<=-64 or b.y-sprite[5]*.5>=448)then b.state=0 end
                end
                if b.filter~=0 then b.filter=b.filter-1 end;if b.protection>0 then b.protection=b.protection-1 end
                OriginalANM.step(b.vm,scale);if b.vm.finished then b.state=0 end
            end
            if b.state~=0 then p.count=p.count+1;b.fraction=f(b.fraction+(scale>f(.99)and scale<f(1.01)and 1 or scale));b.age=b.fraction<0 and math.ceil(b.fraction)or math.floor(b.fraction);event(p,'update',b)
            else event(p,'delete',b)end
        end
    end
end
function B.draw(p)
    local target=Affix.beginDraw(12)
    for layer=0,5 do for i=1,2000 do local b=p.slots[i]
        if b and b.state~=0 and b.definition.metadata_script==layer then
            local rotation=b.vm.follow and -V.normalize(f(b.angle+f(math.pi/2)))*180/math.pi or nil
            if not Affix.giant(12,b,b.vm.alpha and b.vm.alpha[1],b.vm.visible)then OriginalANM.draw(b.vm,b.x,224-b.y,nil,nil,nil,nil,nil,nil,rotation)end
        end
    end end
    Affix.endDraw(target)
end
return B
