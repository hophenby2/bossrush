local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH12 1.00b的429610/42ADA0/42C770；三种family的空虚函数同样属于原始行为。
-- 宿主负责动画、判定、派生和消除；运动模块不会用空实现吞掉这些调用。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local M=dofile('mod/GAME/original/12/bullet_motion.lua')
local C=dofile('mod/GAME/original/12/laser_commands.lua')
local f=V.f32
local L={}
local function has(l,op)return bit.band(l.flags,op)~=0 end
local function clear(l,op)l.flags=bit.band(l.flags,bit.bnot(op))end
local function timer(n)return{previous=(n or 0)-1,current=n or 0,fraction=f(n or 0),flags=1}end
local function tick(t,s)
    t.previous=t.current
    if s>f(.99)and s<f(1.01)then t.current=t.current+1;t.fraction=f(t.fraction+1)
    else t.fraction=f(t.fraction+s);t.current=t.fraction<0 and math.ceil(t.fraction)or math.floor(t.fraction)end
end
local function dec(t,s)t.previous=t.current;t.fraction=f(t.fraction-(s>f(.99)and s<f(1.01)and 1 or s));t.current=t.fraction<0 and math.ceil(t.fraction)or math.floor(t.fraction)end
local function reset(t)t.previous,t.current,t.fraction,t.flags=-1,0,0,bit.bor(t.flags,1)end
local function polar(a,s)return f(math.cos(a)*s),f(math.sin(a)*s)end
local function outside(x,y,w)return x+w<=-192 or x-w>=192 or y+w<=0 or y-w>=448 end
local function invoke(p,name,...)return assert(p.host[name],'TH12激光接口未接入：'..name)(...)end
L.tick=tick
function L.new(q,kind,host)
    local a,s=tonumber(q.angle),tonumber(q.speed);local vx,vy=polar(a,s)
    local x,y,z=tonumber(q.position[0]),tonumber(q.position[1]),tonumber(q.position[2])
    if q.offset_radius~=0 then local dx,dy=polar(a,tonumber(q.offset_radius));x,y=f(x+dx),f(y+dy)end
    local l=M.new({x=x,y=y,z=z,vx=kind==1 and 0 or vx,vy=kind==1 and 0 or vy,speed=s,angle=a,sound=tonumber(q.followup_sound)},host)
    l.params,l.kind,l.state,l.id,l.protection,l.clearing=q,kind,kind==1 and 3 or 2,0,0,0
    l.timer,l.second_timer,l.third_timer,l.grace=timer(),timer(),timer(),timer(kind==1 and 0 or 30)
    l.length,l.width,l.travel=kind==2 and 0 or tonumber(q.length),kind==1 and 2 or tonumber(q.width),0
    if kind==0 and l.length>0 then l.travel=f(.01)end
    if kind==1 then l.id=tonumber(q.id)end
    if kind==2 then
        assert(q.nodes>0 and q.nodes<=256,'TH12曲线激光节点数量越界')
        l.nodes={};for i=1,q.nodes do l.nodes[i]={x=x,y=y,z=z,angle=a,speed=s}end
    end
    return l
end
local function boundary(p,l)
    local dx,dy=polar(l.angle,l.length);local x,y=f(l.x+dx),f(l.y+dy)
    if x> -192 and x<192 and y>0 and y<448 then return 0 end
    local t=l.patterns[4];local mask=t.count;local crossed=false
    local function emit(px,py,a)
        crossed=true
        if bit.band(mask,0x10)==0 then
            local q=l.params;q.position[0],q.position[1],q.position[2],q.angle,q.speed=px,py,0,a,t.speed
            invoke(p,'spawn',q,0)
        end
    end
    if bit.band(mask,1)~=0 and y<0 then emit(x,-y,-l.angle)end
    if bit.band(mask,2)~=0 and y>448 then emit(x,f(896-y),-l.angle)end
    if bit.band(mask,4)~=0 and x< -192 then emit(f(-x-384),y,V.normalize(f(-l.angle-f(math.pi))))end
    if bit.band(mask,8)~=0 and x>192 then emit(f(384-x),y,V.normalize(f(-l.angle-f(math.pi))))end
    if crossed then clear(l,0x100);if l.sound>=0 then invoke(p,'event','sound',l.sound,l.x)end;return 1 end
    return 0
end
local function controls(p,l,s)
    for _=1,65536 do
        C.run(p,l);if l.flags==0 then return end
        local complete=0
        if l.kind~=1 then
            if has(l,4)then complete=complete+M.component(l,4,s)end
            if l.kind==2 and has(l,8)then complete=complete+M.component(l,8,s)end
            if has(l,0x10)then complete=complete+M.component(l,0x10,s)end
            if l.kind==0 and has(l,0x100)then complete=complete+boundary(p,l)end
            if l.kind==2 and has(l,0x400)then
                local t=l.patterns[12].timer;dec(t,s);if t.current<=0 then clear(l,0x400);complete=complete+1 end
            end
        end
        if has(l,0x1000)then
            local t=l.patterns[5].timer
            if t.current<=0 then clear(l,0x1000);if l.kind~=1 then complete=complete+1 end else dec(t,s)end
        end
        if l.protection~=0 then l.protection=l.protection-1 end
        if complete==0 then return end
    end
    error('TH12激光运动重入未收敛')
end
local function contact(p,l,x,y,a,w,length,t,scale,advance,once)
    local result=invoke(p,'collision',l,x,y,a,w,length)
    if result==1 then invoke(p,'hit',l)
    elseif result==2 then
        if not once and t.current%3==0 then invoke(p,'graze',l);once=true end
        if advance then tick(t,scale)end
    end
    return once
end
function L.step(p,l,scale)
    local s=f(scale or 1);controls(p,l,s);local q=l.params
    if l.kind==0 then
        if l.length<q.limit then l.length=f(l.length+l.speed*s);if l.length>q.limit then l.length=tonumber(q.limit)end
        else
            local ox,oy=l.x,l.y;l.travel=f(l.travel+l.speed*s);l.x,l.y,l.z=f(l.x+f(l.vx*s)),f(l.y+f(l.vy*s)),f(l.z+f(l.vz*s));Affix.move(12,l,ox,oy,0,true)
            if q.end_distance>0 and l.length+l.travel>q.end_distance then
                l.length=f(q.end_distance-l.travel);q.limit=l.length;if l.length<=0 then return 1 end
            end
        end
        if l.grace.current>0 then dec(l.grace,s)
        else local dx,dy=polar(l.angle,l.length);if outside(l.x,l.y,l.width)and outside(f(l.x+dx),f(l.y+dy),l.width)then return 1 end end
        if l.length>16 and l.width>3 then
            local dx,dy=polar(l.angle,f(l.length/10));local width=l.width<32 and l.width*.5 or l.width-(16+l.width)*.5
            contact(p,l,f(l.x+dx),f(l.y+dy),l.angle,f(width),f(l.length*4/5),l.second_timer,s,true)
        end
        invoke(p,'animate',l,s);tick(l.third_timer,s)
    elseif l.kind==1 then
        if l.length<q.limit then l.length=f(l.length+l.speed*s);if l.length>q.limit then l.length=tonumber(q.limit)end end
        l.angle=V.normalize(f(l.angle+f(q.angular_velocity*s)))
        if bit.band(q.flags,1)~=0 then local boss=invoke(p,'boss');if boss then l.x,l.y,l.z=boss[1],boss[2],boss[3]end end
        local ox,oy=l.x,l.y;l.x,l.y,l.z=f(l.x+f(q.velocity[0]*s)),f(l.y+f(q.velocity[1]*s)),f(l.z+f(q.velocity[2]*s));Affix.move(12,l,ox,oy,0,true)
        if l.state==3 then if l.timer.current>=q.delay then reset(l.timer);l.state=4 end
        else
            if l.state==4 then
                if l.timer.current>=q.grow then reset(l.timer);l.state=2;l.width=tonumber(q.width)
                else l.width=f(q.width*l.timer.fraction/q.grow)end
            end
            if l.state==2 and l.timer.current>=q.active then reset(l.timer);l.state=5 end
            if l.state==5 then if l.timer.current>=q.fade then return 1 end;l.width=f(q.width-l.timer.fraction*q.width/q.fade)end
        end
        if(l.state==2 or l.state==4)and l.length>16 then
            local width=l.width<32 and l.width*.5 or l.width-(16+l.width)/3
            contact(p,l,l.x,l.y,l.angle,f(width),l.length,l.timer,s,false)
        end
        invoke(p,'animate',l,s)
    else
        local nodes=l.nodes
        for i=#nodes,2,-1 do local d,r=nodes[i],nodes[i-1];d.x,d.y,d.z,d.angle,d.speed=r.x,r.y,r.z,r.angle,r.speed end
        local n=nodes[1];local ox,oy=n.x,n.y;n.x,n.y,n.z=f(n.x+l.vx),f(n.y+l.vy),f(n.z+l.vz);Affix.move(12,n,ox,oy,0,true);n.angle,n.speed=l.angle,l.speed;l.x,l.y,l.z=n.x,n.y,n.z
        if l.grace.current>0 or has(l,0x400)then dec(l.grace,s)
        else local visible=false;for _,node in ipairs(nodes)do if not outside(node.x,node.y,l.width)then visible=true;break end end;if not visible then return 1 end end
        local distance,once=0,false
        -- 命中会在ApplyArea中原地裁剪节点；原42CC1D每段都重新读取nodeCount。
        local i=1
        while i<#nodes do
            local node=nodes[i];local dx,dy=polar(node.angle,f(node.speed*.5));distance=f(distance+node.speed)
            if distance>=16 then once=contact(p,l,f(node.x+dx),f(node.y+dy),node.angle,f(l.width*.5),node.speed,l.second_timer,s,false,once)end
            i=i+1
        end
        invoke(p,'animate',l,s);tick(l.second_timer,s)
    end
    return 0
end
return L
