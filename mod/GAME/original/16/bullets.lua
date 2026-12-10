-- TH16 BulletManager/Bullet：2000槽及原作链表顺序、变换重入、出生/取消/命中生命周期。
-- 动画、伤害、掉落和激光由本作宿主提供；未接入的服务必须报错。
local ffi,bit=require('ffi'),require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local G=dofile('mod/GAME/original/16/emitters.lua')
local M=dofile('mod/GAME/original/16/bullet_motion.lua')
local I=dofile('mod/GAME/original/16/interpolation.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local Collision=dofile('mod/GAME/original/16/collision_geometry.lua')
local definitions=dofile('mod/GAME/original/16/bullet_types.lua')
local f=V.f32
local B={}
local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
local function flag(b,n)return bit.band(b.flags,n)~=0 end
local function event(p,name,...)return assert(p.host.event,'TH16子弹事件服务缺失：'..name)(name,...)end
local function has(b,n)return bit.band(b.ex_flags,n)~=0 end
local function move(b,scale,rate)
    local x,y=Affix.position(16,b)
    b.x,b.y,b.z=f(b.x+f(f(b.vx*scale)*rate)),f(b.y+f(f(b.vy*scale)*rate)),f(b.z+f(f(b.vz*scale)*rate))
    Affix.move(16,b,x,y,b.hitbox_diameter*.5)
end
local function bounded(n,maximum)assert(n>=0 and n<maximum and n==math.floor(n),'TH16子弹记录索引越界');return n end
local function cancel_script(b,birth)
    local d=b.definition;local mode=d.cleanup_mode
    if mode==0 then b.cancel_script=b.color*2+4
    elseif mode==1 then b.cancel_script=assert(definitions.cleanup_scripts[b.color+1])
    elseif mode==2 then b.cancel_script=-1
    elseif mode==3 then b.cancel_script=16
    elseif mode==4 then b.cancel_script=6
    elseif mode==5 then if not birth then b.cancel_script=12 end
    elseif mode==6 then b.cancel_script=assert(d.sprites[b.color*4+4])
    elseif mode==7 then b.cancel_script=260
    elseif mode==8 then b.cancel_script=263
    elseif mode==9 then b.cancel_script=266
    elseif mode==10 then b.cancel_script=275
    else error('TH16消弹脚本模式未知：'..mode)end
end
local function appearance(p,b,kind,color,birth)
    local A=p.animation;if b.vm then A.release(b.vm)end;if b.overlay then A.release(b.overlay)end
    b.kind,b.color=kind,color;b.definition=assert(definitions.types[kind],'TH16弹型不存在：'..kind)
    local d=b.definition;b.hitbox_diameter,b.hitbox_height,b.layer=d.extent,d.extent,d.layer
    b.flags=bit.bor(b.flags,16)
    local function resolver(id)return d.sprites[1]>=0 and assert(d.sprites[b.color*4+id+1],'TH16精灵映射越界')or id end
    b.vm=A.new(d.script,resolver,b,false);b.overlay=d.overlay_script~=0 and A.new(d.overlay_script,nil,b,true)or nil
    cancel_script(b,birth)
end
function B.new(host)
    local p={host=assert(host),animation=assert(host.animation,'TH16动画服务尚未接入'),slots={},free={},layers={},count=0,emitted=0,frame=0,
        cancel_count=0,bullet_count_canceled_by_bombs=0}
    for i=1,2000 do p.free[i]=i end
    return p
end
function B.release(p,b)
    if b.state==0 then return end
    if b.previous then b.previous.next=b.next else p.first=b.next end
    if b.next then b.next.previous=b.previous end
    b.state=0;T.reset(b.state_time);T.reset(b.time_alive);T.reset(b.timer_1420);T.reset(b.timer_1434)
    b.flags=bit.band(b.flags,bit.bnot(1+64+256+512));b.tag=0;b.next,b.previous=nil,nil
    p.free[#p.free+1]=b.slot;event(p,'delete',b)
end
function B.cancel(p,b,mode,scale)
    local A=p.animation;A.signal(b.vm,1);A.run(b.vm,scale);if b.overlay and A.visible(b.overlay)then A.signal(b.overlay,1)end
    if not flag(b,512)then
        if b.cancel_script>=0 then event(p,'cancel_effect',b,b.cancel_script,false,scale)end
        event(p,'sound',assert(p.host.cancel_sound),b.x);event(p,'cancel_items',b,mode)
    end
    move(b,scale,.5);b.state=4;T.reset(b.state_time)
end
local function angle(p,b,value)
    return value<= -999990 and b.angle or V.normalize(value>=999990 and assert(p.host.aim)(b)or value)
end
function B.commands(p,b,scale)
    local A=p.animation
    for _=1,65536 do
        local index=b.command_index;if index>=18 then return end;bounded(index,18)
        local c=b.record.ex[index];local op=tonumber(c.type)
        if op==0 or c.slot==0 and bit.band(b.ex_flags,bit.bnot(256))~=0 or bit.band(b.ex_flags,op)~=0 then return end
        local advance=true
        if op==2 then
            A.signal(b.vm,ffi.cast('int16_t',c.a)+7);b.state=2
            b.x,b.y,b.z=f(b.x-f(b.vx*4)),f(b.y-f(b.vy*4)),f(b.z-f(b.vz*4))
        elseif M.apply(b,c)then
        elseif op==512 then
            appearance(p,b,tonumber(c.a),bit.band(c.b,0x7fff),false)
            if bit.band(c.b,0x8000)~=0 then A.signal(b.vm,2)end
        elseif op==1024 then if c.a==1 then b.cancel_script=-1 end;B.cancel(p,b,0,scale)
        elseif op==2048 then event(p,'sound',tonumber(c.a),b.x)
        elseif op==0x8000 then b.tag=tonumber(c.a)
        elseif op==0x10000 then
            if c.b<=0 then b.command_index=tonumber(c.a);advance=false
            elseif b.loop_count==0 then b.loop_count=tonumber(c.b);b.command_index=tonumber(c.a);advance=false
            elseif b.loop_count==1 then b.loop_count=0
            else b.loop_count=b.loop_count-1;b.command_index=tonumber(c.a);advance=false end
        elseif op==0x2000 then
            local r=ffi.new(G.Record);r.shot_transform_sfx=-1;r.pos.x,r.pos.y,r.pos.z=b.x,b.y,b.z
            r.aim_type,r.start_transform,r.count,r.layers=c.a,c.b,c.c,c.d
            r.ang_aim,r.ang_bullet_dist=angle(p,b,tonumber(c.r)),c.s;r.spd1,r.spd2=c.m<= -999990 and b.speed or c.m,c.n
            local next=b.record.ex[bounded(index+1,18)];r.type,r.color=next.a,next.b
            local cancel=next.c;ffi.copy(r.ex,b.record.ex,18*0x2c);b.command_index=index+1
            B.emit(p,r,b.strings,scale);b.command_index=b.command_index+1;advance=false
            if cancel~=0 then B.cancel(p,b,0,scale)end
        elseif op==0x100000 then A.blend(b.vm,c.a==2 and 2 or c.a==1 and 1 or 0)
        elseif op==0x2000000 then b.layer=tonumber(c.a)
        elseif op==0x1000000 then
            local name=assert(b.strings[tonumber(c.string_id)-1],'TH16派生敌机子程序引用不存在')
            event(p,'spawn_enemy',name,{position={b.x,b.y,b.z},life=10000,score=0,item=0,ints={tonumber(c.a),tonumber(c.b),tonumber(c.c),tonumber(c.d)},floats={tonumber(c.r),tonumber(c.s),tonumber(c.m),tonumber(c.n)}})
        elseif op==0x8000000 then
            local subtype=tonumber(c.a)
            if subtype==0 or subtype==1 then
                local next=b.record.ex[bounded(index+1,18)]
                local packet={position={b.x,b.y,b.z},kind=tonumber(c.b),color=tonumber(c.c),angle=angle(p,b,tonumber(c.r)),speed=c.s<= -999990 and b.speed or tonumber(c.s),
                    arg1=tonumber(c.m),arg2=tonumber(c.n),record=ffi.new(G.Record),strings=b.strings}
                ffi.copy(packet.record.ex,b.record.ex,18*0x2c)
                local cancel
                if subtype==0 then
                    packet.flags=1;packet.arg3,packet.arg4,packet.distance=tonumber(next.r),tonumber(next.s),tonumber(next.m)
                    packet.shot_sound,packet.transform_sound,packet.first=tonumber(next.a),tonumber(next.b),tonumber(next.c);cancel=c.d~=0
                else
                    packet.flags=bit.bor(bit.band(c.d,0xfd),2);packet.first=bit.band(bit.rshift(c.d,8),255)
                    packet.start_time,packet.expand_time,packet.duration,packet.shrink_time=tonumber(next.a),tonumber(next.b),tonumber(next.c),tonumber(next.d)
                    packet.shot_sound,packet.transform_sound,packet.arg4,packet.distance=18,-1,tonumber(next.r),tonumber(next.s);cancel=bit.band(c.d,0x10000)~=0
                end
                b.command_index=index+1;event(p,subtype==0 and'laser_line'or'laser_infinite',packet);b.command_index=b.command_index+1;advance=false
                if cancel then B.cancel(p,b,0,scale)end
            else advance=false end -- 原始未知激光类型保持当前位置，循环预算暴露不收敛。
        elseif op==0x20000000 then
            local size=tonumber(c.r);if size<0 then size=b.definition.extent end;b.hitbox_diameter,b.hitbox_height=size,size
        elseif op==0x10000000 then -- 仅曲线激光使用，普通子弹分发器原始default只推进。
        else error('TH16子弹变换未接入：'..op)end
        if advance then b.command_index=b.command_index+1 end
    end
    error('TH16子弹变换同帧未收敛')
end
local function spawn(p,r,strings,column,layer,reference,scale)
    local slot=table.remove(p.free);if not slot then return false end
    local birth=G.geometry(r,column,layer,reference,assert(p.host.random));birth.sound=tonumber(r.shot_transform_sfx)
    local b=p.slots[slot]
    if not b then
        b=M.new(birth,{random=p.host.random,aim=p.host.aim,sound=function(id,o)event(p,'sound',id,o.x)end,
            bounce_size=assert(p.host.bounce_size),sprite_size=function(o)return p.animation.sprite(o.vm)end})
        b.slot=slot;b.state_time,b.time_alive,b.timer_1420,b.timer_1434=T.new(),T.new(),T.new(),T.new();b.cancel_script=0;p.slots[slot]=b
    end
    Affix.spawn(b)
    for _,name in ipairs({'x','y','z','vx','vy','vz','speed','angle'})do b[name]=birth[name]or 0 end
    b.next,b.previous=p.first,nil;if p.first then p.first.previous=b end;p.first=b
    b.flags=bit.bor(b.flags,1);b.state=1;T.reset(b.state_time);T.reset(b.time_alive);b.invuln=0;b.scale,b.scale_i.duration=1,0
    local cutoff=assert(p.host.protect_range)()
    if cutoff>0 then local player=assert(p.host.player_position)();local dx,dy=f(b.x-player.x),f(b.y-player.y)
        if cutoff>f(f(dx*dx)+f(dy*dy))then B.release(p,b);return true end
    end
    b.flags=bit.bor(bit.band(b.flags,bit.bnot(4+8)),2);T.reset(b.timer_1420);T.reset(b.timer_1434)
    appearance(p,b,tonumber(r.type),tonumber(r.color),true)
    b.bounce_sound,b.offscreen_grace,b.ex_flags,b.loop_count,b.command_index=tonumber(r.shot_transform_sfx),5,0,0,tonumber(r.start_transform)
    b.record=ffi.new(G.Record);ffi.copy(b.record,r,ffi.sizeof(r));b.strings={};for key,value in pairs(assert(strings))do b.strings[key]=value end
    local first=b.record.ex[bounded(b.command_index,18)]
    if first.type==2 then
        local id=tonumber(ffi.cast('int16_t',first.a));if id~=1 then p.animation.signal(b.vm,id+7)end
        b.state=2;b.x,b.y,b.z=f(b.x-f(b.vx*4)),f(b.y-f(b.vy*4)),f(b.z-f(b.vz*4));b.command_index=b.command_index+1
    else p.animation.signal(b.vm,2)end
    B.commands(p,b,scale);p.animation.run(b.vm,scale);if b.overlay and p.animation.visible(b.overlay)then p.animation.run(b.overlay,scale)end
    p.emitted=p.emitted+1;event(p,'spawn',b);return true
end
function B.emit(p,r,strings,scale)
    scale=f(assert(scale));local reference=assert(p.host.aim)({x=tonumber(r.pos.x),y=tonumber(r.pos.y),z=tonumber(r.pos.z)})
    local full=false;for layer=0,r.layers-1 do for column=0,r.count-1 do
        if not spawn(p,r,strings,column,layer,reference,scale)then full=true;break end
    end;if full then break end end
    if bit.band(r.sfx_flags,0x20)~=0 then event(p,'sound',tonumber(r.shot_sfx),tonumber(r.pos.x))end
end
local function collision(p,b,scale,graze_only)
    local A=p.animation;A.reset_contact(b.vm)
    if not flag(b,2)or b.hitbox_diameter<=0 then return 0 end
    local result=assert(p.host.collision)(b,graze_only)
    if result==1 and b.invuln==0 then
        b.state=3;A.signal(b.vm,1);if b.overlay and A.visible(b.overlay)then A.signal(b.overlay,1)end
        if b.cancel_script>=0 then event(p,'cancel_effect',b,b.cancel_script,true,scale)end
    elseif result==2 and not flag(b,4)then event(p,'graze',b);b.flags=bit.bor(b.flags,4)end
    return result
end
local function step(p,b,scale)
    T.tick(b.time_alive,scale);if flag(b,8)then B.release(p,b);return end
    if has(b,0x400000)then
        b.scale=I.step(b.scale_i,scale)[1]
        if b.scale_i.duration==0 then b.ex_flags=bit.band(b.ex_flags,bit.bnot(0x400000));if b.scale==1 then b.flags=bit.band(b.flags,bit.bnot(64))end end
    end
    local entered=b.state;local active=b.state==1
    if b.state==2 then
        move(b,scale,.5)
        if not(b.state_time.current>=8 and collision(p,b,scale,false)==1)and p.animation.variable(b.vm,10000)~=0 then b.state=1;active=true end
    end
    if active then
        Affix.position(16,b)
        local settled=false
        for _=1,65536 do
            if not has(b,0x4000000)then B.commands(p,b,scale)end
            if b.ex_flags==0 then settled=true;break end
            local done=M.update(b,scale);if b.invuln~=0 then b.invuln=b.invuln-1 end
            if done==0 then settled=true;break end
        end
        assert(settled,'TH16子弹运动重入未收敛')
        if not flag(b,512)then move(b,scale,1);collision(p,b,scale,false)end
    elseif entered==3 then move(b,scale,.5)
    elseif entered==5 then
        if b.state_time.current>=3 then
            if b.state_time.current==3 then p.animation.signal(b.vm,1);if b.cancel_script>=0 then event(p,'cancel_effect',b,b.cancel_script,true,scale)end end
            move(b,scale,.5)
        end
    end
    local w,h=p.animation.sprite(b.vm)
    if w then
        if has(b,4096)then M.component(b,4096,scale)end
        if not has(b,256)and b.offscreen_grace<1 then
            w,h=f(w*b.scale),f(h*b.scale)
            if f(b.x+f(w*.5))<=-192 or f(b.x-f(w*.5))>=192 or f(b.y+f(h*.5))<=-64 or f(b.y-f(h*.5))>=448 then B.release(p,b);return end
        end
    end
    if b.invuln~=0 then b.invuln=b.invuln-1 end;if b.offscreen_grace>0 then b.offscreen_grace=b.offscreen_grace-1 end
    if not flag(b,512)and p.animation.run(b.vm,scale)then B.release(p,b);return end
    if b.overlay and p.animation.visible(b.overlay)then p.animation.run(b.overlay,scale)end
end
function B.update(p,scale,paused)
    scale=f(assert(scale));p.count=0;p.layers={};p.frame=p.frame+1
    local b=p.first
    while b do
        local next=b.next
        if not paused then
            if flag(b,256)and(b.state==2 and b.state_time.current>=8 or b.state==1)then collision(p,b,scale,true)
            else step(p,b,scale)end
        end
        if b.state~=0 then
            if not flag(b,512)then local layer=bounded(b.layer,6);p.layers[layer]=p.layers[layer]or{};p.layers[layer][#p.layers[layer]+1]=b end
            p.count=p.count+1;T.tick(b.state_time,scale);event(p,'update',b)
        end
        b=next
    end
end
function B.clear(p,center,radius,mode,scale,bomb)
    local b=p.first;while b do local next=b.next
        if(b.state==1 or b.state==2)and(not bomb or b.invuln==0)then
            local reach=f(f(b.hitbox_diameter*.5)+radius);local dx,dy=f(b.x-center[1]),f(b.y-center[2])
            if f(f(dy*dy)+f(dx*dx))<=f(reach*reach)then B.cancel(p,b,mode,scale)end
        end;b=next
    end
end
function B.clear_all(p,scale)
    for i=1,2000 do local b=p.slots[i];if b and b.state~=0 and b.state~=3 then B.cancel(p,b,0,scale)end end
end
function B.clear_rectangle(p,pos,size,angle,mode,scale)
    -- 原416E20按槽号扫描，使用scale*完整hitbox_diameter，并另裁剪到原街机区。
    for index=1,2000 do
        local b=p.slots[index]
        if b and(b.state==1 or b.state==2)and b.invuln==0 then
            local radius=f(b.scale*b.hitbox_diameter)
            if Collision.circle_rect(pos.x,pos.y,size.x,size.y,angle,b.x,b.y,radius)==1
                and Collision.circle_rect(0,224,384,448,0,b.x,b.y,radius)==1 then B.cancel(p,b,mode,scale)end
        end
    end
    return 0
end
function B.draw(p)
    local target=Affix.beginDraw(16)
    for layer=0,5 do for _,b in ipairs(p.layers[layer]or{})do
        if not Affix.giant(16,b,b.vm.color_1 and b.vm.color_1[4],p.animation.visible(b.vm)or b.overlay and p.animation.visible(b.overlay))then
            if b.overlay and p.animation.visible(b.overlay)then p.animation.draw(b.overlay,b,true)end
            p.animation.draw(b.vm,b,false)
        end
    end end
    Affix.endDraw(target)
end
return B
