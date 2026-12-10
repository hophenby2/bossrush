-- TH12 g_SecondaryInstructionUpdateHooks；参数为4个整数和8个float的原始共享字。
local ffi,bit=require('ffi'),require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local B=dofile('mod/GAME/original/12/bullets.lua')
local L=dofile('mod/GAME/original/12/lasers.lua')
local P=dofile('mod/GAME/original/12/laser_packets.lua')
local f=V.f32
local H={}
local scores={100,100,100,50,150,100,100,50,50,100,150,100,100,50,300}
local function event(s,name,...)return assert(s.host.event,'TH12对象回调事件未接入')(name,...)end
local function polar(a,r)return f(math.cos(a)*r),f(math.sin(a)*r)end
local function pair(r,n,op,concurrent,a,b,x,y)
    local c=r.controls[n];c.type,c.concurrent,c.values[2].integer,c.values[3].integer=op,concurrent,a,b
    if x then c.values[0].real=x end;if y then c.values[1].real=y end
end
function H.update(s,a,id)
    local world=a.world.position
    if id==1 then
        for i=1,2000 do local b=s.bullets.slots[i]
            if b and b.state==1 then
                local dx,dy=world[1]-b.x,world[2]-b.y;local distance=math.sqrt(f(dx*dx+dy*dy))
                if distance<128 then
                    dx,dy=f(dx),f(dy);local norm=math.sqrt(f(dx*dx+dy*dy));local strength=f((128-distance)/4800)
                    if norm~=0 then dx,dy=f(dx/norm),f(dy/norm)else dx,dy=0,0 end
                    b.vx,b.vy=f(b.vx+f(strength*dx)),f(b.vy+f(dy*strength));b.angle=f(math.atan2(b.vy,b.vx))
                end
            end
        end
    elseif id==2 then
        if a.integers[0]==1 then
            local boss=assert(s.boss_slots[0]);a.integers[1]=boss.integers[3];boss.integers[3]=bit.tobit(boss.integers[3]+1);if boss.integers[3]>=15 then boss.integers[3]=0 end
            event(s,'score',a,assert(scores[tonumber(a.integers[1])+1]),false)
        end
        event(s,'hook_score_text',a,assert(scores[tonumber(a.integers[1])+1]),world)
    elseif id==3 then
        local r=a.guns.records[0];ffi.fill(r,ffi.sizeof(r));r.descriptor,r.unknown1fe,r.columns,r.rows,r.sound,r.followupSound,r.flags=23,1,1,1,22,40,0x83
        local node=s.lasers.head
        local theta=f(.5890486240386963);local c,left,right=f(math.cos(theta)),f(math.sin(theta)),f(math.sin(-theta))
        while node do
            local next=node.next;local q=node.params;local ox,oy=tonumber(q.position[0]),tonumber(q.position[1]);local dx,dy=f(node.x-ox),f(node.y-oy)
            local first=V.normalize(f(node.angle+.39269909262657166+.19634954631328583));local second=V.normalize(f((node.angle-.39269909262657166)-.19634954631328583))
            local lx,ly=f(ox+f(dx*c-left*dy)),f(oy+f(dx*left+dy*c));local rx,ry=f(f(dx*c-right*dy)+ox),f(oy+f(dx*right+dy*c))
            local ldx,ldy=polar(first,14);local rdx,rdy=polar(second,14);local sx,sy=polar(node.angle,14)
            pair(r,3,0x2000,0,0,0);pair(r,1,0x400,1,180,0);pair(r,0,0x200,0,1200,0)
            r.controls[9].values[0].real,r.controls[9].values[2].integer,r.controls[9].values[1].real=first,1,node.speed
            r.controls[10].values[0].real,r.controls[10].values[1].real=ox,oy
            local x,y,z,distance,count=node.x,node.y,node.z,0,0
            while distance<node.length do
                pair(r,2,0x2000000,1,180,9,count%2==0 and lx or rx,count%2==0 and ly or ry)
                r.position.x,r.position.y,r.position.z=x,y,z;x,y=f(x+sx),f(y+sy);lx,ly,rx,ry=f(lx+ldx),f(ly+ldy),f(rx+rdx),f(ry+rdy)
                B.emit(s.bullets,r);r.controls[9].values[2].integer=0;distance=f(distance+14);count=bit.tobit(count+1)
            end
            s.lasers.host.transition(node,false,false);node=next
        end
    elseif id==4 then
        local q=ffi.new(P.Line)
        for i=1,2000 do local b=s.bullets.slots[i]
            if b and b.state==1 and b.record.controls[9].values[2].integer==1 then
                q.angle=b.record.controls[9].values[0].real;q.position[0],q.position[1],q.position[2]=b.x,b.y,b.z
                q.speed,q.flags,q.limit,q.length,q.end_distance,q.width,q.descriptor,q.variant,q.sound,q.followup_sound=b.record.controls[9].values[1].real,1,128,128,0,14,7,6,19,-1
                local rows=ffi.cast('int32_t*',q.controls);rows[2],rows[4]=1200,0x200
                local l=assert(L.find(s.lasers,L.spawn(s.lasers,q,0)),'TH12派生激光达到原始容量')
                l.params.position[0],l.params.position[1]=b.record.controls[10].values[0].real,b.record.controls[10].values[1].real
            end
        end
    elseif id==5 then
        local r=a.guns.records[7];ffi.fill(r,ffi.sizeof(r));r.descriptor,r.pattern,r.columns,r.rows,r.sound,r.followupSound,r.flags=7,1,1,1,22,40,0x83
        local l=s.lasers.head
        while l do
            local next=l.next
            if a.integers[0]<=l.third_timer.current then
                local x,y,z,distance=l.x,l.y,l.z,0;local sx,sy=polar(l.angle,tonumber(a.reals[0]))
                assert(a.reals[0]>0,'TH12原始散射采样步长必须为正')
                while distance<l.length do
                    r.position.x,r.position.y,r.position.z=x,y,z
                    local unit=f(s.text_random:U32()/2147483648-1);r.angle=f(f(unit*f(math.pi))/56+l.angle)
                    r.speed=f(a.reals[1]+f(s.text_random:U32()/4294967296));x,y=f(x+sx),f(y+sy);B.emit(s.bullets,r);distance=f(distance+a.reals[0])
                end
                s.lasers.host.transition(l,false,false)
            end
            l=next
        end
    elseif id==6 then
        for i=1,2000 do local b=s.bullets.slots[i]
            if b and b.state==1 and a.integers[2]==b.group then
                local dx,dy=world[1]-b.x,world[2]-b.y;local distance=math.sqrt(f(dx*dx+dy*dy))
                local vm=assert(a.animations[0]);vm.sprite_width=f(distance);return 0
            end
        end
        return a.frame>=20 and 1 or 0
    else return end
    return 0
end
return H
