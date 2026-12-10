local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH16 LaserInfiniteInf：预警、展开、维持、收缩，截断后生成直线段。
local ffi,bit=require('ffi'),require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local L=dofile('mod/GAME/original/16/laser_line.lua')
local P=dofile('mod/GAME/original/16/laser_packets.lua')
local f=V.f32
local I={point=L.point,touches_circle=L.touches_circle,destroy=L.destroy,draw=L.draw}
local function vec(x,y,z)return{x=x or 0,y=y or 0,z=z or 0}end
local function polar(a,r)return vec(f(math.cos(a)*r),f(math.sin(a)*r),0)end
local function add(a,b,s)s=s or 1;return vec(f(a.x+f(b.x*s)),f(a.y+f(b.y*s)),f(a.z+f(b.z*s)))end
function I.new(host)local l=L.new(host);l.kind=1;return l end
function I.initialize(l,packet,strings)
    l.inner=ffi.new(P.types[1]);ffi.copy(l.inner,packet,ffi.sizeof(l.inner));l.strings={};for k,v in pairs(assert(strings))do l.strings[k]=v end
    local p=l.inner;l.bullet_type,l.bullet_color,l.state,l.kind=tonumber(p.type),tonumber(p.color),3,1
    assert(l.host.visuals).initialize(l)
    if p.shot_sfx>=0 then assert(l.host.sound)(tonumber(p.shot_sfx),0)end
    l.position=vec(tonumber(p.start_pos.x),tonumber(p.start_pos.y),tonumber(p.start_pos.z))
    if p.distance~=0 then local off=polar(tonumber(p.ang_aim),tonumber(p.distance));l.position.x,l.position.y=f(l.position.x+off.x),f(l.position.y+off.y)end
    l.hit_length,l.length,l.angle,l.ex_index=tonumber(p.laser_new_arg_1),tonumber(p.speed),tonumber(p.ang_aim),tonumber(p.initial_ex_index)
    l.width,l.id,l.unknown_94c=2,tonumber(p.laser_st_on_arg_1),0;T.reset(l.graze_timer);return 0
end
function I.commands(l)
    while l.ex_index<18 do
        assert(l.ex_index>=0 and l.ex_index==math.floor(l.ex_index),'TH16无限激光EX索引越界');local c=l.inner.ex[l.ex_index];local op=tonumber(c.type)
        if op==0 or c.slot==0 and l.ex_flags~=0 then return end
        if op==128 then l.invuln=tonumber(c.a)
        elseif op==1024 then l.state=3
        elseif op==1048576 then assert(l.host.visuals).blend(l,c.a~=0 and 1 or 0)
        end -- 原436FD0的其他分支只推进，包括WAIT。
        l.ex_index=l.ex_index+1
    end
end
function I.tick(l,scale)
    scale=f(scale);I.commands(l)
    if l.ex_flags~=0 then
        if l.ex_flags<0 then if l.states[5].timer.current<=0 then l.ex_flags=bit.bxor(l.ex_flags,0x80000000)else T.decrement(l.states[5].timer,scale)end end
        if l.invuln~=0 then l.invuln=l.invuln-1 end
    end
    local p=l.inner
    if l.hit_length<p.laser_new_arg_2 then l.hit_length=f(f(l.length*scale)+l.hit_length);if l.hit_length>p.laser_new_arg_2 then l.hit_length=tonumber(p.laser_new_arg_2)end end
    l.angle=V.normalize(f(f(p.laser_st_rotation*scale)+l.angle))
    if bit.band(p.flags,1)~=0 then local boss=assert(l.host.boss)(0);if boss then local v=boss.final_pos.pos;l.position=vec(v.x,v.y,v.z)end end
    local ox,oy=l.position.x,l.position.y;l.position=add(l.position,p.velocity,scale);Affix.move(16,l.position,ox,oy,0,true)
    if l.state==3 then
        if l.timer.current>=p.start_time then T.set(l.timer,0);l.state=4 end
    else
        local fall=l.state==2 or l.state==5
        if l.state==4 then
            if l.timer.current>=p.expand_time then T.set(l.timer,0);l.state=2;l.width=tonumber(p.laser_new_arg_4);fall=true
            else l.width=f(f(p.laser_new_arg_4*l.timer.fraction)/p.expand_time)end
        end
        if fall then
            if l.state==2 and l.timer.current>=p.duration then T.set(l.timer,0);l.state=5 end
            if l.state==5 then
                if l.timer.current>=p.shrink_time then return 1 end
                l.width=f(p.laser_new_arg_4-f(f(l.timer.fraction*p.laser_new_arg_4)/p.shrink_time))
            end
        end
    end
    I.contact(l,0,scale);assert(l.host.visuals).tick(l,scale);return 0
end
local function onscreen(p,margin)return not(f(p.x+margin)<=-192 or f(p.x-margin)>=192 or f(p.y+margin)<=0 or f(p.y-margin)>=448)end
local function effect(l,p,tracked)
    local t=l.bullet_type;local script
    if t<=17 or t==34 or t==38 then script=l.inner.color*2+0xd1 elseif t<=31 then script=l.inner.color*2+0x101 elseif t<=33 then script=l.inner.color*2+0x119 end
    if script then assert(l.host.cancel_effect)(tonumber(script),p,tracked)end
end
function I.cancel(l,mode,skip)
    if skip~=0 and l.invuln~=0 then return 0 end
    local step=polar(l.angle,8);local pos=add(l.position,step);step=add(step,step);local dist,count=8,0
    while l.hit_length>f(dist+8)do
        count=count+1;if onscreen(pos,16)then effect(l,pos,false);assert(l.host.cancel_items)(pos,mode)end
        pos=add(pos,step);dist=f(dist+16)
    end;l.state=1;return count
end
local function area(l,inside,mode,skip,rectangle)
    if skip~=0 and l.invuln~=0 then return 0 end
    local origin=vec(l.position.x,l.position.y,l.position.z);local step=polar(l.angle,8);local pos=add(l.position,step);pos.z=0;step=add(step,step)
    local dist,hit,count,n=8,{},0,0
    while rectangle and l.hit_length>=f(dist+8)or not rectangle and l.hit_length>f(dist+8)do
        assert(n<256,'TH16无限激光取消超出原作缓冲')
        if inside(pos,n)then
            count=count+1;hit[n]=true;assert(l.host.cancel_items)(pos,mode)
            if rectangle or onscreen(pos,32)then effect(l,pos,rectangle)end
        end;pos=add(pos,step);dist=f(dist+16);n=n+1
    end
    if count~=0 then
        local j=0;while j<n and hit[j]do j=j+1 end
        if j~=0 then l.hit_length=0 else local run=0;while j<n and not hit[j]do j=j+1;run=run+1 end;if j<n then l.hit_length=f(f(run)*16)end end
        while j<n do
            if hit[j]then j=j+1 else
                local start=j;local run=0;while j<n and not hit[j]do j=j+1;run=run+1 end
                local at=add(origin,step,f(start))
                if rectangle or onscreen(at,32)then
                    local p=ffi.new(P.types[0]);p.speed=8;p.start_pos.x,p.start_pos.y,p.start_pos.z=at.x,at.y,at.z
                    p.bullet_type,p.bullet_color,p.laser_new_arg_1,p.laser_new_arg_2,p.ang_aim,p.laser_new_arg_4=l.inner.type,l.inner.color,f(f(run)*16),f(f(run)*16),l.angle,l.width
                    p.laser_new_arg_3=f(l.inner.laser_new_arg_2-f(f(start)*16))
                    if rectangle then p.shot_sfx,p.shot_transform_sfx=-1,-1;p.flags=bit.band(bit.rshift(l.inner.flags,1),1)end
                    assert(l.host.spawn)(0,p,{})
                end
            end
        end
    end;return count
end
function I.cancel_circle(l,center,radius,mode,skip)
    local r=f(radius*radius);return area(l,function(p)local x,y=f(center.x-p.x),f(center.y-p.y);return not(f(f(x*x)+f(y*y))>r)end,mode,skip,false)
end
function I.cancel_rectangle(l,center,size,angle,mode,skip)
    local s,c=f(math.sin(-angle)),f(math.cos(-angle));local dx,dy=f(l.position.x-center.x),f(l.position.y-center.y)
    local y,x=f(f(dy*c)+f(dx*s)),f(f(dx*c)-f(dy*s));local step=polar(V.normalize(f(l.angle-angle)),8)
    y,x=f(y+step.y),f(x+step.x);step=add(step,step);local hw,hh=f(size.x*.5),f(size.y*.5)
    return area(l,function()local yes=not(-hw>x or x>hw or-hh>y or y>hh);x,y=f(x+step.x),f(y+step.y);return yes end,mode,skip,true)
end
function I.contact(l,graze_only,scale)
    if(l.state==4 or l.state==2)and l.hit_length>16 then
        local width=l.width<32 and f(l.width*.5)or f(l.width-f(f(l.width+16)/3))
        local result=assert(l.host.contact)(l.position,l.angle,width,f(l.hit_length*f(.9)),graze_only)
        if result==1 then I.cancel_rectangle(l,assert(l.host.player_position)(),vec(32,32,0),0,0,1)
        elseif result==2 then
            if l.graze_timer.current%3==0 then local at=assert(l.host.line_intersection)(l.position.x,l.position.y,l.angle,assert(l.host.player_position)(),V.normalize(f(l.angle+f(math.pi/2))));at.z=l.position.z;assert(l.host.graze)(at)end
            T.tick(l.graze_timer,scale or assert(l.host.scale)())
        end
    end;return 0
end
return I
