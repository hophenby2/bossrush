local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH16 LaserCurveInf：节点链、分段回溯、EX时序、碰撞与消除；绘制由本作宿主提交。
local ffi,bit=require('ffi'),require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local L=dofile('mod/GAME/original/16/laser_line.lua')
local P=dofile('mod/GAME/original/16/laser_packets.lua')
local G=dofile('mod/GAME/original/16/emitters.lua')
local N=dofile('mod/GAME/original/16/laser_curve_node.lua')
local f=V.f32
local C={point=L.point,touches_circle=L.touches_circle}
local function vec(x,y,z)return{x=x or 0,y=y or 0,z=z or 0}end
local function polar(a,r)return vec(f(math.cos(a)*r),f(math.sin(a)*r),0)end
local function add(a,b)return vec(f(a.x+b.x),f(a.y+b.y),f(a.z+b.z))end
local function copy(v)if type(v)~='table'then return v end;local out={};for k,x in pairs(v)do out[k]=copy(x)end;return out end
local function has(l,n)return bit.band(l.ex_flags,n)~=0 end
function C.new(host)local l=L.new(host);l.kind=2;l.segments_frozen=false;return l end
function C.append(l,time)
    local prev=l.nodes[#l.nodes];local node={start_time=f(time),end_time=0,mode=0,velocity=vec(),start_pos=vec(),angle=0,speed=0,speed_delta=0,angle_delta=0}
    prev.end_time=f(time);l.nodes[#l.nodes+1]=node;return node,prev
end
local function node_start(node,prev)
    node.start_pos,node.speed,node.angle=N.state(prev,prev.end_time);node.start_pos.z=0;node.velocity=polar(node.angle,1)
end
function C.initialize(l,packet,strings)
    l.inner=ffi.new(P.types[2]);ffi.copy(l.inner,packet,ffi.sizeof(l.inner));local p=l.inner
    l.strings={};for k,v in pairs(assert(strings))do if type(k)=='number'then l.strings[k]=v end end
    l.bullet_type,l.bullet_color,l.state,l.kind=tonumber(p.type),tonumber(p.color),2,2;assert(l.host.visuals).initialize(l)
    l.position=vec(tonumber(p.start_pos.x),tonumber(p.start_pos.y),tonumber(p.start_pos.z))
    if p.distance~=0 then
        local off=polar(tonumber(p.ang_aim),tonumber(p.distance));l.position.x,l.position.y=f(l.position.x+off.x),f(l.position.y+off.y);p.distance=0
        p.start_pos.x,p.start_pos.y,p.start_pos.z=l.position.x,l.position.y,l.position.z
    end
    l.width,l.angle,l.length=tonumber(p.laser_new_arg_4),tonumber(p.ang_aim),tonumber(p.speed);l.tip_offset=polar(l.angle,l.length)
    local count=tonumber(p.segment_count);assert(count>0 and count<=1048576,'TH16曲线激光段数异常');l.segments={}
    for i=0,count-1 do l.segments[i]={pos=copy(l.position),offset=vec(),angle=tonumber(p.ang_aim),length=tonumber(p.speed)}end
    T.set_f(l.segment_timer,tonumber(p.source_time))
    if p.source_nodes~=0 then l.nodes=copy(assert(strings.source_nodes,'TH16曲线分段缺少原始节点'));p.source_nodes=0;l.ex_index=99
    else l.nodes={{start_time=0,end_time=999999,mode=0,start_pos=copy(l.position),velocity=polar(l.angle,1),angle=V.normalize(l.angle),speed=l.length,speed_delta=0,angle_delta=0}};l.ex_index=tonumber(p.initial_ex_index)end
    l.segments[0].offset=copy(l.tip_offset)
    for i=0,count-1 do
        local time=f(l.segment_timer.fraction-f(i));local segment=l.segments[i]
        for _,node in ipairs(l.nodes)do if time>=node.start_time and node.end_time>time then
            if i==0 then segment.pos,segment.length,segment.angle=N.state(node,time)
            else local prev=l.segments[i-1];segment.pos,segment.length,segment.angle=N.back(node,prev.pos,prev.length,prev.angle,time)end;break
        end end
    end
    for i=0,count-1 do Affix.path(16,l.segments[i],l.segments[i].pos)end
    T.set(l.offscreen_grace,30);if p.shot_sfx>=0 then assert(l.host.sound)(tonumber(p.shot_sfx),0)end;T.reset(l.graze_timer);return 0
end
function C.commands(l)
    for _=1,65536 do
        local index=l.ex_index;if index>=18 then return end;assert(index>=0 and index==math.floor(index),'TH16曲线EX索引越界')
        local c=l.inner.ex[index];local op=tonumber(c.type)
        if op==0 or c.slot==0 and l.ex_flags~=0 or bit.band(op,l.ex_flags)~=0 then return end
        if op==4 or op==8 then
            local node,prev=C.append(l,tonumber(c.b));node.mode=op==4 and 1 or 2;node_start(node,prev);node.speed_delta,node.angle_delta=tonumber(c.r),tonumber(c.s)
            if c.a>=0 then node.end_time=f(f(c.b)+f(c.a));node,prev=C.append(l,node.end_time);node.mode=0;node_start(node,prev)end;node.end_time=999999
        elseif op==1 then l.ex_flags=bit.bor(l.ex_flags,op);T.set(l.states[0].timer,0);l.states[0].vector.z=0
        elseif op==16 then
            local s=l.states[3];l.ex_flags=bit.bor(l.ex_flags,op);s.floats[2],s.floats[1]=tonumber(c.r),c.s>-999 and tonumber(c.s)or l.length
            T.set(s.timer,0);s.ints={tonumber(c.a),tonumber(c.b),0,tonumber(c.c),s.ints[5]}
        elseif op==64 then
            if c.a>0 then local s=l.states[4];l.ex_flags=bit.bor(l.ex_flags,op);s.floats[1]=c.r>=0 and tonumber(c.r)or l.length;c.a=c.a-1;s.ints[2],s.ints[1],s.ints[3]=tonumber(c.a),0,tonumber(c.b)end
        elseif op==128 then l.invuln=tonumber(c.a)
        elseif op==256 then l.ex_flags=bit.bor(l.ex_flags,op);T.set(l.states[11].timer,tonumber(c.a));l.states[11].ints[1]=tonumber(c.b)
        elseif op==512 then assert(l.host.visuals).replace(l,tonumber(c.a),tonumber(c.b))
        elseif op==1024 then l.state=3
        elseif op==2048 then assert(l.host.sound)(tonumber(c.a),l.position.x)
        elseif op==4096 then l.ex_flags=bit.bor(l.ex_flags,op);T.set(l.states[6].timer,tonumber(c.a))
        elseif op==8192 then
            assert(index+1<18,'TH16曲线派生弹缺少第二记录');local r=ffi.new(G.Record);local p=C.point(l,l.hit_length);r.pos.x,r.pos.y,r.pos.z=p.x,p.y,0
            local packed=tonumber(c.a);r.aim_type=bit.band(bit.rshift(packed,24),127);r.type=bit.band(bit.rshift(packed,16),255);r.color=bit.band(bit.rshift(packed,8),255)
            r.spd1,r.spd2,r.start_transform,r.count=c.r,c.s,bit.band(packed,255),c.b
            local next=l.inner.ex[index+1];r.layers,r.ang_aim,r.sfx_flags,r.ang_bullet_dist=next.a,next.r,next.b,next.s;ffi.copy(r.ex,l.inner.ex,18*0x2c)
            l.ex_index=index+2;assert(l.host.emit)(r,l.strings);if packed<0 then C.cancel(l,0,0);return end
        elseif op==32768 then l.id=tonumber(c.a)
        elseif op==65536 then l.ex_index=tonumber(c.a)
        elseif op==1048576 then assert(l.host.visuals).blend(l,c.a~=0 and 1 or 0)
        elseif op==0x10000000 then l.segments_frozen=bit.band(c.a,1)~=0
        elseif op==0x80000000 then if c.a>0 then l.ex_flags=bit.bor(l.ex_flags,op);T.set(l.states[5].timer,tonumber(c.a))end
        end -- 原438CB0其余分支只推进。
        if op~=65536 and op~=8192 then l.ex_index=l.ex_index+1 end
    end;error('TH16曲线EX同帧未收敛')
end
function C.tick(l,scale)
    scale=f(scale);local converged=false
    for _=1,65536 do
        C.commands(l);if l.ex_flags==0 then converged=true;break end
        local again=0
        if has(l,4)then again=again+L.accelerate(l,scale)end
        if has(l,8)then
            local s=l.states[2]
            if s.timer.current>=s.ints[1]then l.ex_flags=bit.band(l.ex_flags,bit.bnot(8));again=again+1
            else l.angle=V.normalize(f(f(s.floats[2]*scale)+l.angle));l.length=f(l.length+f(s.floats[1]*scale));l.tip_offset=polar(l.angle,l.length);T.tick(s.timer,scale)end
        end
        if has(l,16)and l.states[3].ints[4]==0 then again=again+L.turn(l,scale)end
        if has(l,256)then local s=l.states[11];T.decrement(s.timer,scale);if s.timer.current<=0 then l.ex_flags=bit.bxor(l.ex_flags,256);again=again+1 end end
        if has(l,0x80000000)then local s=l.states[5];if s.timer.current<=0 then l.ex_flags=bit.bxor(l.ex_flags,0x80000000);again=again+1 else T.decrement(s.timer,scale)end end
        if l.invuln~=0 then l.invuln=l.invuln-1 end
        if again==0 then converged=true;break end
    end;assert(converged,'TH16曲线变换未收敛')
    if not l.segments_frozen then
        local placed=false
        for i=0,tonumber(l.inner.segment_count)-1 do
            local segment=l.segments[i];local time=f(l.segment_timer.fraction-f(i))
            if time>=0 then
                for _,node in ipairs(l.nodes)do if time>=node.start_time and node.end_time>time then
                    if not placed then segment.pos,segment.length,segment.angle=N.state(node,time)
                    else local prev=l.segments[i-1];segment.pos,segment.length,segment.angle=N.back(node,prev.pos,prev.length,prev.angle,time)end;break
                end end;placed=true
            else segment.pos=vec(tonumber(l.inner.start_pos.x),tonumber(l.inner.start_pos.y),tonumber(l.inner.start_pos.z));segment.offset=vec();segment.angle,segment.length=tonumber(l.inner.ang_aim),tonumber(l.inner.speed)end
        end
    end
    if l.offscreen_grace.current>0 or has(l,256)then T.decrement(l.offscreen_grace,scale)
    else
        local visible=false
        for i=0,tonumber(l.inner.segment_count)-1 do local p=l.segments[i].pos;local w=l.width
            if not(f(p.x+w)<=-192 or f(p.x-w)>=192 or f(p.y+w)<=0 or f(p.y-w)>=448)then visible=true;break end
        end;if not visible then return 1 end
    end
    if not l.segments_frozen then for i=0,tonumber(l.inner.segment_count)-1 do Affix.path(16,l.segments[i],l.segments[i].pos)end end
    C.contact(l,0,scale);assert(l.host.visuals).tick(l,scale);T.tick(l.segment_timer,scale);return 0
end
function C.contact(l,graze_only,scale)
    local grazed,where=false,nil;local distance,i=0,0
    while i<tonumber(l.inner.segment_count)-1 do
        local segment=l.segments[i];local mid=add(segment.pos,polar(segment.angle,f(segment.length*.5)));distance=f(distance+segment.length)
        if distance>=16 then
            local result=assert(l.host.contact)(mid,segment.angle,f(l.width*.5),segment.length,graze_only)
            if result==1 then C.cancel_rectangle(l,assert(l.host.player_position)(),vec(32,32,0),0,0,1)
            elseif result==2 and not grazed and l.graze_timer.current%3==0 then grazed,where=true,mid end
        end;i=i+1
    end
    if grazed then assert(l.host.graze)(where)end;T.tick(l.graze_timer,scale or assert(l.host.scale)());return 0
end
function C.cancel(l,mode,skip)
    if skip~=0 and l.invuln~=0 then return 0 end
    for i=0,tonumber(l.inner.segment_count)-1 do if i%3==0 then assert(l.host.cancel_effect)(tonumber(l.inner.color*2+0xd1),l.segments[i].pos,false)end end;l.state=1;return 0
end
function C.cancel_circle(l,pos,radius,mode,skip)
    if skip~=0 and l.invuln~=0 then return 0 end
    local count,n,hit=0,tonumber(l.inner.segment_count),{};assert(n<=256,'TH16曲线圆形取消超过原作缓冲');local r=f(radius*radius)
    for i=0,n-1 do local p=l.segments[i].pos;local x,y=f(pos.x-p.x),f(pos.y-p.y)
        if not(f(f(x*x)+f(y*y))>r)then count=count+1;hit[i]=true;if i%10==0 then assert(l.host.cancel_items)(p,mode);assert(l.host.cancel_effect)(tonumber(l.inner.color*2+0xd1),p,false)end end
    end
    if count~=0 then
        if count>=n then l.pending_delete=1;return count end
        local j=0;while j<n and hit[j]do j=j+1 end
        if j~=0 then
            for k=0,n-j-1 do l.segments[k]=copy(l.segments[k+j])end;T.add(l.segment_timer,-j,assert(l.host.scale)());l.inner.segment_count=n-j;return count
        end
        local head=0;while j<n and not hit[j]do j=j+1;head=head+1 end
        if j<n and head~=0 then
            while j<n and hit[j]do j=j+1 end
            if j>=n then l.inner.segment_count=head
            else for k=0,n-j-1 do l.segments[k]=copy(l.segments[k+j])end;l.inner.segment_count=n-j end
        end
    end;return count
end
function C.cancel_rectangle(l,center,size,angle,mode,skip)
    if skip~=0 and l.invuln~=0 then return 0 end
    local count,n,hit=0,tonumber(l.inner.segment_count),{}
    for i=0,n-1 do local p=l.segments[i].pos;local x,y=f(p.x-center.x),f(p.y-center.y)
        if angle~=0 then local s,c=f(math.sin(-angle)),f(math.cos(-angle));x,y=f(f(x*c)-f(y*s)),f(f(y*c)+f(x*s))end
        if f(size.x*.5)>=math.abs(x)and f(size.y*.5)>=math.abs(y)then
            count=count+1;hit[i]=true;if i%10==0 then assert(l.host.cancel_items)(p,mode);assert(l.host.cancel_effect)(tonumber(l.inner.color*2+0xd1),p,true)end
        end
    end
    if count~=0 then
        if count>=n then l.pending_delete=1;return count end
        local j=0;while j<n and hit[j]do j=j+1 end
        if j~=0 then
            for k=0,n-j-1 do hit[k]=hit[k+j]end;T.add(l.segment_timer,-j,assert(l.host.scale)());n=n-j;l.inner.segment_count=n
            if n<4 then l.pending_delete=1;return count end;j=0
        end
        while j<n and not hit[j]do j=j+1 end;local head=j
        while j<n do
            while j<n and hit[j]do j=j+1 end;if j>=n then break end
            local start,run=j,0;while j<n and not hit[j]do j=j+1;run=run+1 end
            if run>=4 then
                local p=ffi.new(P.types[2]);ffi.copy(p,l.inner,ffi.sizeof(p));p.segment_count,p.shot_sfx,p.source_nodes,p.source_time=run,-1,1,f(l.segment_timer.fraction-f(start))
                local refs={source_nodes=l.nodes};for k,v in pairs(l.strings)do refs[k]=v end;assert(l.host.spawn)(2,p,refs)
            end
        end
        if head<4 then l.pending_delete=1 else l.inner.segment_count=head end
    end;return count
end
function C.draw(l)return assert(l.host.visuals).curve_draw(l)end
function C.destroy(l)l.nodes,l.segments,l.vertices=nil,nil,nil;return 0 end
return C
