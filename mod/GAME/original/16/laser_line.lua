local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH16 LaserLineInf：原作直线激光、18条EX、按16单位切分和三个嵌入动画。
local ffi,bit=require('ffi'),require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local P=dofile('mod/GAME/original/16/laser_packets.lua')
local G=dofile('mod/GAME/original/16/emitters.lua')
local f=V.f32
local L={}
local function vec(x,y,z)return{x=x or 0,y=y or 0,z=z or 0}end
local function polar(a,r)return vec(f(math.cos(a)*r),f(math.sin(a)*r),0)end
local function add(a,b,s)s=s or 1;return vec(f(a.x+f(b.x*s)),f(a.y+f(b.y*s)),f(a.z+f(b.z*s)))end
local function has(l,b)return bit.band(l.ex_flags,b)~=0 end
local function sound(l,id,x)assert(l.host.sound,'TH16激光音效服务缺失')(id,x)end
local function transform_sound(l)if l.inner.shot_transform_sfx>=0 then sound(l,tonumber(l.inner.shot_transform_sfx),0)end end
function L.new(host)
    local l={host=assert(host),state=0,kind=0,pending_delete=0,frozen=false,ticked=false,position=vec(),tip_offset=vec(),
        angle=0,hit_length=0,width=0,length=0,start_offset=0,ex_index=0,ex_flags=0,invuln=0,states={},
        timer=T.new(),graze_timer=T.new(),segment_timer=T.new(),offscreen_grace=T.new(),timer_5b4=T.new()}
    T.reset(l.timer)
    for i=0,17 do l.states[i]={timer=T.new(),floats={0,0,0,0,0},vector=vec(),ints={0,0,0,0,0}}end
    return l
end
function L.point(l,d)return add(l.position,polar(l.angle,d))end
function L.initialize(l,packet,strings)
    l.inner=ffi.new(P.types[0]);ffi.copy(l.inner,packet,ffi.sizeof(l.inner));l.strings={};for k,v in pairs(assert(strings))do l.strings[k]=v end
    local p=l.inner;l.bullet_type,l.bullet_color,l.state,l.kind=tonumber(p.bullet_type),tonumber(p.bullet_color),2,0
    assert(l.host.visuals).initialize(l)
    T.set(l.offscreen_grace,30);T.set(l.timer_5b4,3)
    if p.shot_sfx>=0 then sound(l,tonumber(p.shot_sfx),0)end
    T.reset(l.graze_timer);T.reset(l.segment_timer)
    l.position=vec(tonumber(p.start_pos.x),tonumber(p.start_pos.y),tonumber(p.start_pos.z))
    if p.distance~=0 then local off=polar(tonumber(p.ang_aim),tonumber(p.distance));l.position.x,l.position.y=f(l.position.x+off.x),f(l.position.y+off.y)end
    l.width,l.hit_length,l.length,l.angle=tonumber(p.laser_new_arg_4),tonumber(p.laser_new_arg_1),tonumber(p.speed),tonumber(p.ang_aim)
    l.start_offset=p.laser_new_arg_1>p.laser_new_arg_2 and f(.01)or 0;l.tip_offset=polar(l.angle,l.length);l.ex_index=tonumber(p.start_transform)
    return 0
end
function L.commands(l)
    for _=1,65536 do
        local index=l.ex_index;if index>=18 then return end;assert(index>=0 and index==math.floor(index),'TH16激光EX索引越界')
        local c=l.inner.ex[index];local op=tonumber(c.type)
        if op==0 or c.slot==0 and l.ex_flags~=0 then return end
        if op==1 then l.ex_flags=bit.bor(l.ex_flags,1);T.set(l.states[0].timer,0);l.states[0].vector.z=0
        elseif op==4 or op==8 then
            local s=l.states[op==4 and 1 or 2];l.ex_flags=bit.bor(l.ex_flags,op);s.floats[1]=tonumber(c.r)
            s.floats[2]=op==4 and(c.s<=-990 and l.angle or c.s>=990 and assert(l.host.aim)(l.position)or tonumber(c.s))or tonumber(c.s)
            T.set(s.timer,0);s.ints[1]=tonumber(c.a);if op==4 then s.vector=polar(s.floats[2],s.floats[1])end
            if index~=0 then transform_sound(l)end
        elseif op==16 then
            local s=l.states[3];l.ex_flags=bit.bor(l.ex_flags,op);s.floats[2],s.floats[1]=tonumber(c.r),c.s>-999 and tonumber(c.s)or l.length
            T.set(s.timer,0);s.ints={tonumber(c.a),tonumber(c.b),0,tonumber(c.c),s.ints[5]}
        elseif op==64 then
            if c.a>0 then local s=l.states[4];l.ex_flags=bit.bor(l.ex_flags,op);s.floats[1]=c.r>=0 and tonumber(c.r)or l.length;c.a=c.a-1;s.ints[2],s.ints[1],s.ints[3]=tonumber(c.a),0,tonumber(c.b)end
        elseif op==128 then l.invuln=tonumber(c.a)
        elseif op==256 then T.set(l.timer_5b4,tonumber(c.a))
        elseif op==512 then assert(l.host.visuals).replace(l,tonumber(c.a),tonumber(c.b))
        elseif op==1024 then l.state=3
        elseif op==2048 then sound(l,tonumber(c.a),l.position.x)
        elseif op==4096 then l.ex_flags=bit.bor(l.ex_flags,op);T.set(l.states[6].timer,tonumber(c.a))
        elseif op==8192 then
            assert(index+1<18,'TH16激光派生弹缺少第二条记录');local r=ffi.new(G.Record);local p=L.point(l,l.hit_length);r.pos.x,r.pos.y,r.pos.z=p.x,p.y,0
            local packed=tonumber(c.a);r.aim_type=bit.band(bit.rshift(packed,24),127);r.type=bit.band(bit.rshift(packed,16),255);r.color=bit.band(bit.rshift(packed,8),255)
            r.spd1,r.spd2,r.start_transform,r.count=c.r,c.s,bit.band(packed,255),c.b
            local next=l.inner.ex[index+1];r.layers,r.ang_aim,r.sfx_flags,r.ang_bullet_dist=next.a,next.r,next.b,next.s
            ffi.copy(r.ex,l.inner.ex,18*0x2c);l.ex_index=index+2;assert(l.host.emit)(r,l.strings)
            if packed<0 then L.cancel(l,0,0);return end
        elseif op==32768 then l.id=tonumber(c.a)
        elseif op==65536 then l.ex_index=tonumber(c.a)
        elseif op==1048576 then assert(l.host.visuals).blend(l,c.a~=0 and 1 or 0)
        elseif op==0x80000000 then l.ex_flags=bit.bor(l.ex_flags,op);T.set(l.states[5].timer,tonumber(c.a))
        else -- 原431FE0分派的default只推进；普通子弹的派生激光等EX在本类不再执行。
        end
        if op~=65536 and op~=8192 then l.ex_index=l.ex_index+1 end
    end
    error('TH16直线激光EX同帧未收敛')
end
function L.accelerate(l,scale)
    local s=l.states[1];if s.timer.current>=s.ints[1]then l.ex_flags=bit.band(l.ex_flags,bit.bnot(4));return 1 end
    l.length=f(l.length+f(s.floats[1]*scale));l.tip_offset=add(l.tip_offset,s.vector,scale)
    if math.abs(l.tip_offset.x)>f(.0001)or math.abs(l.tip_offset.y)>f(.0001)then l.angle=f(math.atan2(l.tip_offset.y,l.tip_offset.x))end
    T.tick(s.timer,scale);return 0
end
function L.turn(l,scale)
    local s=l.states[3];local len
    if s.timer.current>=s.ints[1]then
        transform_sound(l);l.angle=f(s.floats[2]+l.angle);len=s.floats[1];s.ints[3]=s.ints[3]+1;l.length=len;T.reset(s.timer)
        if s.ints[3]>=s.ints[2]then l.tip_offset=polar(l.angle,len);l.ex_flags=bit.band(l.ex_flags,bit.bnot(16));return 1 end
    else len=f(l.length-f(f(s.timer.fraction*l.length)/s.ints[1]))end
    l.tip_offset=polar(l.angle,len);T.tick(s.timer,scale);return 0
end
function L.bounce(l)
    local p=L.point(l,l.hit_length);local walls=l.states[4].ints[3];local bounced=false
    for _,wall in ipairs({{1,p.y<0,-256,0,256,0,false},{2,p.y>448,-256,448,256,448,false},
        {4,p.x<-192,-192,-192,-192,640,true},{8,p.x>192,192,-192,192,640,true}})do
        if bit.band(walls,wall[1])~=0 and wall[2]then
            if bit.band(walls,16)==0 then
                local pos=assert(l.host.segment_intersection,'TH16激光墙交点服务缺失')(wall[3],wall[4],wall[5],wall[6],p.x,p.y,l.position.x,l.position.y,l.inner.start_pos)
                l.inner.start_pos.x,l.inner.start_pos.y,l.inner.start_pos.z=pos.x,pos.y,0
                l.inner.ang_aim=wall[7]and V.normalize(f(-l.angle-f(math.pi)))or-l.angle
                l.inner.speed,l.inner.distance=l.states[4].floats[1],0;assert(l.host.spawn)(0,l.inner,l.strings)
            end;bounced=true
        end
    end
    if bounced then l.ex_flags=bit.band(l.ex_flags,bit.bnot(64));transform_sound(l);return 1 end;return 0
end
function L.tick(l,scale)
    scale=f(scale);local converged=false
    for _=1,65536 do
        L.commands(l);if l.ex_flags==0 then converged=true;break end
        local again=0
        -- 原EXE的直线类速度增加、角加速、转向1/4及环绕虚函数均为空。
        if has(l,4)then again=again+L.accelerate(l,scale)end
        if has(l,16)and l.states[3].ints[4]==0 then again=again+L.turn(l,scale)end
        if has(l,64)then again=again+L.bounce(l)end
        if has(l,0x80000000)then if l.states[5].timer.current<=0 then l.ex_flags=bit.bxor(l.ex_flags,0x80000000);again=again+1 else T.decrement(l.states[5].timer,scale)end end
        if l.invuln~=0 then l.invuln=l.invuln-1 end
        if again==0 then converged=true;break end
    end
    assert(converged,'TH16直线激光变换未收敛')
    local p=l.inner
    if l.hit_length<p.laser_new_arg_2 then l.hit_length=f(l.hit_length+f(l.length*scale));if l.hit_length>p.laser_new_arg_2 then l.hit_length=tonumber(p.laser_new_arg_2)end
    else
        l.start_offset=f(l.start_offset+f(l.length*scale));local ox,oy=l.position.x,l.position.y;l.position=add(l.position,l.tip_offset,scale);Affix.move(16,l.position,ox,oy,0,true)
        if p.laser_new_arg_3>0 and f(l.hit_length+l.start_offset)>p.laser_new_arg_3 then
            l.hit_length=f(p.laser_new_arg_3-l.start_offset);p.laser_new_arg_2=l.hit_length;if l.hit_length<=0 then return 1 end
        end
    end
    if l.offscreen_grace.current>0 or l.timer_5b4.current>0 then
        if l.offscreen_grace.current>0 then T.decrement(l.offscreen_grace,scale)end;if l.timer_5b4.current>0 then T.decrement(l.timer_5b4,scale)end
    else
        local function outside(v)return f(v.x+l.width)<=-192 or f(v.x-l.width)>=192 or f(v.y+l.width)<=0 or f(v.y-l.width)>=448 end
        if outside(l.position)and outside(L.point(l,l.hit_length))then return 1 end
    end
    L.contact(l,0,scale);assert(l.host.visuals).tick(l,scale);T.tick(l.segment_timer,scale);return 0
end
local function cancel_effect(l,pos,tracked,rectangle)
    local t=l.bullet_type;local script
    if t<=17 or t==34 or t==38 then script=l.inner.bullet_color*2+0xd1
    elseif t<=(rectangle and 30 or 31)then script=l.inner.bullet_color*2+0x101
    elseif t<=33 then script=l.inner.bullet_color*2+0x119 end
    if script then assert(l.host.cancel_effect)(tonumber(script),pos,tracked)end
end
function L.cancel(l,mode,skip)
    if skip~=0 and l.invuln~=0 then return 0 end
    local step=polar(l.angle,8);local pos=add(l.position,step);step=add(step,step);local dist,count=8,0
    while l.hit_length>f(dist+8)do count=count+1;cancel_effect(l,pos,false,false);assert(l.host.cancel_items)(pos,mode);pos=add(pos,step);dist=f(dist+16)end
    l.state=1;return count
end
local function cut(l,hit,count,n,step,origin)
    if count==0 then return end
    if count>=n then l.pending_delete=1;return end
    local j=0;while j<n and hit[j]do j=j+1 end
    if j~=0 then
        l.position=add(l.position,step,f(j));l.hit_length=f(l.hit_length-f(f(j)*16))
        if not(l.hit_length>24)then l.pending_delete=1;return end
        l.inner.laser_new_arg_2=l.hit_length;l.start_offset=f(f(j)*16)
    end
    local run=0;while j<n and not hit[j]do j=j+1;run=run+1 end
    if j<n then
        local len=f(f(run)*16);l.inner.laser_new_arg_2=f(l.inner.laser_new_arg_2-f(l.hit_length-len));l.hit_length=len;if len<24 then l.pending_delete=1 end
        while j<n do
            if hit[j]then j=j+1 else
                local start=j;run=0;while j<n and not hit[j]do j=j+1;run=run+1 end
                local p=ffi.new(P.types[0]);ffi.copy(p,l.inner,ffi.sizeof(p));p.laser_new_arg_1,p.laser_new_arg_2=f(f(run)*16),f(f(run)*16)
                if p.laser_new_arg_1>24 then local at=add(origin,step,f(start));p.start_pos.x,p.start_pos.y,p.start_pos.z=at.x,at.y,at.z;assert(l.host.spawn)(0,p,l.strings)end
            end
        end
    end
end
local function area(l,inside,mode,skip,rectangle)
    if skip~=0 and l.invuln~=0 then return 0 end
    local origin=vec(l.position.x,l.position.y,l.position.z);local step=polar(l.angle,8);local pos=add(l.position,step);pos.z=0;step=add(step,step)
    local dist,hit,count,n=8,{},0,0
    while l.hit_length>=f(dist+8)do
        assert(n<256,'TH16激光取消超出原作256点缓冲')
        if inside(pos,n)then hit[n]=true;count=count+1;assert(l.host.cancel_items)(pos,mode);cancel_effect(l,pos,rectangle,rectangle)end
        pos=add(pos,step);dist=f(dist+16);n=n+1
    end
    cut(l,hit,count,n,step,origin);return count
end
function L.cancel_circle(l,center,radius,mode,skip)
    local r=f(radius*radius)
    return area(l,function(p)local x,y=f(center.x-p.x),f(center.y-p.y);return not(f(f(x*x)+f(y*y))>r)end,mode,skip,false)
end
function L.cancel_rectangle(l,center,size,angle,mode,skip)
    local s,c=f(math.sin(-angle)),f(math.cos(-angle));local dx,dy=f(l.position.x-center.x),f(l.position.y-center.y)
    local y,x=f(f(dy*c)+f(dx*s)),f(f(dx*c)-f(dy*s));local step=polar(V.normalize(f(l.angle-angle)),8)
    y,x=f(y+step.y),f(x+step.x);step=add(step,step);local hw,hh=f(size.x*.5),f(size.y*.5)
    return area(l,function()local yes=not(-hw>x or x>hw or-hh>y or y>hh);x,y=f(x+step.x),f(y+step.y);return yes end,mode,skip,true)
end
function L.contact(l,graze_only,scale)
    if l.hit_length>16 and l.width>3 then
        local start=bit.band(l.inner.flags,2)==0 and L.point(l,f(l.hit_length/10))or l.position
        local len=bit.band(l.inner.flags,2)==0 and f(f(l.hit_length*4)/5)or l.hit_length
        local width=l.width<32 and f(l.width*.5)or f(l.width-f(f(l.width+16)*.5))
        local result=assert(l.host.contact)(start,l.angle,width,len,graze_only)
        if result==1 then L.cancel_rectangle(l,assert(l.host.player_position)(),vec(32,32,0),0,0,1)
        elseif result==2 then
            if l.graze_timer.current%3==0 then
                local at=assert(l.host.line_intersection)(start.x,start.y,l.angle,assert(l.host.player_position)(),V.normalize(f(l.angle+f(math.pi/2))))
                at.z=start.z;assert(l.host.graze)(at)
            end;T.tick(l.graze_timer,scale or assert(l.host.scale)())
        end
    end;return 0
end
function L.touches_circle(l,pos,radius)
    local dx,dy=f(pos.x-l.position.x),f(pos.y-l.position.y);local s,c=f(math.sin(-l.angle)),f(math.cos(-l.angle))
    local y,x=f(f(dx*s)+f(dy*c)),f(f(dx*c)-f(dy*s));local half=f(l.width/2)
    if f(x-radius)>l.hit_length or f(y-radius)>half or f(x+radius)<0 or f(y+radius)<-half then return 0 end;return 2
end
function L.draw(l)return assert(l.host.visuals).draw(l)end
function L.destroy()return 0 end -- 原作433850为空；嵌入VM子节点仍由ANM链表回收。
return L
