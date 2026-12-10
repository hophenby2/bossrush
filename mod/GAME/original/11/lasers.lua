local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH11 Laser.cpp / LaserLine{Initialization,Commands,Patterns,Update}.cpp / LaserInfiniteUpdate.cpp。
-- 直线激光的多数运动虚函数在原作就是空函数；不能套用子弹的同编号变换。
local ffi,bit=require('ffi'),require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local G=dofile('mod/GAME/original/11/emitters.lua')
local types=dofile('mod/GAME/original/11/bullet_types.lua').types
local f=V.f32
local L={}
local Commands=ffi.typeof('struct {float real0,real1;int32_t value2,value3,value4,value5;}*')
local Line=ffi.typeof([[struct {float position[3],angle,lengthCap,initialLength,endDistance,width,speed;int16_t type,color;uint32_t flags;uint8_t commands[432];int32_t sound,commandSound;}]])
local Infinite=ffi.typeof([[struct {float position[3],velocity[3],angle,angularVelocity,lengthCap,initialLength,width,speed;int32_t delay,grow,active,fade,sound,commandSound,id;int16_t type,color;uint32_t flags;uint8_t commands[432];}]])
assert(ffi.sizeof(Line)==0x1e4 and ffi.sizeof(Infinite)==0x204)
local function timer(n)return {current=n or 0,fraction=f(n or 0),previous=(n or 0)-1}end
local function tick(t,scale)
    t.previous=t.current
    if scale>f(.99)and scale<f(1.01)then t.current=t.current+1;t.fraction=f(t.fraction+1)
    else t.fraction=f(t.fraction+scale);t.current=t.fraction<0 and math.ceil(t.fraction)or math.floor(t.fraction)end
end
local function outside(x,y,w,h)return x+w<=-192 or x-w>=192 or y+h<=0 or y-h>=448 end
local function decrease(t,scale)
    t.previous=t.current;t.fraction=f(t.fraction-(scale>f(.99)and scale<f(1.01)and 1 or scale))
    t.current=t.fraction<0 and math.ceil(t.fraction)or math.floor(t.fraction)
end
local function polar(angle,speed)return f(math.cos(angle)*speed),f(math.sin(angle)*speed)end
local function event(p,name,...)return assert(p.host.event)(name,...)end
function L.new(host)return{host=host,next_id=0x10000,count=0,head=nil,tail=nil,emitted=0}end
local function anm(p,l)
    local definition=assert(types[l.type],'TH11激光弹型缺失')
    local vm=OriginalANM.new(11,'bullet',definition.script,nil,function(sprite)
        return definition.sprites[1]<0 and sprite or assert(definition.sprites[sprite+l.color*3+1])
    end,assert(p.host.random))
    OriginalANM.interrupt(vm,2);OriginalANM.step(vm)
    if bit.band(l.params.flags,l.kind==0 and 1 or 2)~=0 then vm.blend='mul+add'end
    l.vm=vm
    l.glow=OriginalANM.new(11,'bullet',l.color+47,nil,nil,p.host.random)
    OriginalANM.interrupt(l.glow,2);OriginalANM.step(l.glow);l.glow.blend='mul+add'
end
function L.spawn(p,packet,kind)
    if p.count>=256 then return 0 end
    p.next_id=bit.tobit(p.next_id+1);if p.next_id<0x10000 then p.next_id=0x10000 end
    local params=ffi.new(kind==0 and Line or Infinite);ffi.copy(params,packet,ffi.sizeof(params))
    local l={params=params,kind=kind,id=p.next_id,state=kind==0 and 2 or 3,clearing=0,timer=timer(),
        x=tonumber(params.position[0]),y=tonumber(params.position[1]),z=tonumber(params.position[2]),
        type=tonumber(params.type),color=tonumber(params.color),angle=tonumber(params.angle),speed=tonumber(params.speed),
        length=tonumber(params.initialLength),width=kind==0 and tonumber(params.width)or 2,travel=0,
        flags=0,command_index=0,patterns={},grace=timer(30),protection=0,previous=p.tail}
    l.vx,l.vy=polar(l.angle,l.speed);l.vz=0
    for i=0,8 do l.patterns[i]={timer=timer(),speed=0,angle=0,x=0,y=0,z=0,duration=0,count=0,limit=0}end
    if kind==0 then l.travel=l.length>0 and f(.01)or 0
    elseif bit.band(params.flags,4)~=0 then l.id=tonumber(params.id)end
    if p.tail then p.tail.next=l else p.head=l end;p.tail=l;p.count=p.count+1;p.emitted=p.emitted+1
    anm(p,l)
    if params.sound>=0 then event(p,'sound',tonumber(params.sound),0)end
    event(p,'spawn',l);return p.next_id
end
function L.find(p,id)
    local l=p.head;while l do if l.id==id and l.state~=1 then return l end;l=l.next end
end
local function clear(p,l,drops,protect)
    if protect and (l.kind==0 and l.protection~=0 or l.kind==1 and bit.band(l.params.flags,8)~=0)then return 0 end
    local dx,dy=polar(l.angle,8);local x,y=f(l.x+dx),f(l.y+dy);dx,dy=f(dx+dx),f(dy+dy)
    local distance,count=8,0
    if l.length>16 then repeat
        count=count+1
        if l.kind==0 or not outside(x,y,16,16)then event(p,'clear_effect',l,x,y,drops and not outside(x,y,32,32))end
        x,y=f(x+dx),f(y+dy);distance=f(distance+16)
    until distance+8>=l.length end
    l.state=1;return count
end
function L.clear(p,drops,protect)
    local l=p.head;while l do local next=l.next;if l.state~=1 then clear(p,l,drops,protect)end;l=next end
end
function L.clear_radius(p,center,radius,effects,protect,rectangle)
    local l=p.head
    while l do
        local next=l.next
        if l.state~=1 and not(protect and(l.kind==0 and l.protection~=0 or l.kind==1 and bit.band(l.params.flags,8)~=0))then
            local ox,oy,oz=l.x,l.y,l.z;local dx,dy=polar(l.angle,8)
            local x,y=f(ox+dx),f(oy+dy);dx,dy=f(dx+dx),f(dy+dy)
            local removed,hits,samples,distance={},0,0,8
            local eligible=l.kind==0 and l.length>=16 or l.kind==1 and l.length>16
            if eligible then repeat
                local xx,yy=f(center[1]-x),f(center[2]-y)
                local hit
                if rectangle then hit=x>=f(center[1]-rectangle[1]*.5)and x<=f(center[1]+rectangle[1]*.5)and y>=f(center[2]-rectangle[2]*.5)and y<=f(center[2]+rectangle[2]*.5)
                else hit=not(f(xx*xx+yy*yy)>f(radius*radius))end
                if hit then
                    hits=hits+1;removed[samples]=true
                    if l.kind==0 or not outside(x,y,32,32)then event(p,'clear_effect',l,x,y,bit.band(effects,1)~=0 and not outside(x,y,32,32))end
                    if bit.band(effects,2)~=0 and not outside(x,y,32,32)then event(p,'retaliation',l,x,y)end
                end
                samples=samples+1;assert(samples<=256,'TH11激光原始分割缓冲区越界')
                x,y=f(x+dx),f(y+dy);distance=f(distance+16)
            until l.kind==0 and distance+8>l.length or l.kind==1 and distance+8>=l.length end
            if hits>0 then
                if l.kind==0 and hits>=samples then l.clearing=1
                else
                    local cursor=0;while cursor<samples and removed[cursor]do cursor=cursor+1 end
                    local keep=true
                    if cursor>0 then
                        if l.kind==1 then l.length=0
                        else
                            l.x,l.y,l.length=f(l.x+f(dx*cursor)),f(l.y+f(dy*cursor)),f(l.length-cursor*16)
                            if not(l.length>24)then l.clearing=1;keep=false
                            else l.params.lengthCap=l.length;l.travel=f(cursor*16)end
                        end
                    end
                    if keep then
                        if l.kind==0 or cursor==0 then
                            local retained=0;while cursor<samples and not removed[cursor]do cursor=cursor+1;retained=retained+1 end
                            if cursor>=samples then keep=false
                            else
                                if l.kind==0 then l.params.lengthCap=f(l.params.lengthCap-(l.length-retained*16))end
                                l.length=f(retained*16);if l.kind==0 and l.length<24 then l.clearing=1 end
                            end
                        end
                        while keep and cursor<samples do
                            while cursor<samples and removed[cursor]do cursor=cursor+1 end
                            if cursor>=samples then break end
                            local first,count=cursor,0
                            repeat cursor=cursor+1;count=count+1 until cursor>=samples or removed[cursor]
                            local sx,sy=f(ox+f(dx*first)),f(oy+f(dy*first));local length=f(count*16)
                            if l.kind==0 and length>24 or l.kind==1 and not outside(sx,sy,32,32)then
                                local q=ffi.new(Line)
                                if l.kind==0 then ffi.copy(q,l.params,ffi.sizeof(q))
                                else q.type,q.color,q.speed,q.angle,q.width,q.endDistance=l.type,l.color,8,l.angle,l.width,f(l.params.lengthCap-first*16)end
                                q.position[0],q.position[1],q.position[2]=sx,sy,oz;q.lengthCap,q.initialLength=length,length
                                L.spawn(p,q,0)
                            end
                        end
                    end
                end
            end
        end
        l=next
    end
end
function L.clear_rectangle(p,center,width,height,effects,protect)
    return L.clear_radius(p,center,0,effects,protect,{width,height})
end
function L.mark(p)
    local l=p.head;while l do if l.state~=1 and l.clearing==0 then l.clearing=1 end;l=l.next end
end
-- LaserAimAdjustment.cpp，step取自对象unknown124+0x10，即第一个浮点全局。
function L.adjust_aim(p,step)
    local l=p.head
    while l do
        if l.kind==1 and l.state==3 then
            local dx,dy=polar(l.angle,f(l.length/10))
            l.params.angle=V.normalize(f(l.params.angle-step))
            local overlap=assert(p.host.probe,'TH11蓄力激光探测接口缺失')(l,f(l.x+dx),f(l.y+dy),5,l.length)
            if overlap==1 or l.timer.current>=l.params.delay-60 then
                l.vm.secondary=true;l.vm.color2={255,64,64};l.vm.alpha2={255}
            else
                l.vm.secondary=false
                local target,current=tonumber(l.params.angle),l.angle
                local difference
                if target-current>f(math.pi)then difference=f(target-(current+f(2*math.pi)))
                elseif current-target>f(math.pi)then difference=f(target-(current-f(2*math.pi)))else difference=f(target-current)end
                l.angle=V.normalize(f(l.angle+(math.abs(difference)<f(.049087387)and difference or difference*f(.1))))
            end
        end
        l=l.next
    end
    return 0
end
function L.command(p,a,v,row)
    local op,args=row.op,row.args
    local function I(i)return V.read(v,args[i],'i')end
    local function F(i)return V.read(v,args[i],'f')end
    if op==412 or op==431 or op==428 or op==433 then
        local packet=ffi.new(Line);G.position(a.guns,0);local r=a.guns.records[0]
        packet.position[0],packet.position[1],packet.position[2]=r.position.x,r.position.y,r.position.z
        packet.type,packet.color,packet.angle=I(1),I(2),F(3)
        if op==412 or op==431 then packet.angle=V.normalize(packet.angle);packet.flags=1 end
        packet.speed,packet.initialLength,packet.lengthCap,packet.endDistance,packet.width=F(4),F(5),F(6),F(7),F(8)
        packet.sound,packet.commandSound=r.value204,r.value208
        if op==431 or op==433 then ffi.copy(packet.commands,r.patterns,432)end
        L.spawn(p,packet,0)
    elseif op==413 or op==432 or op==429 or op==434 then
        local packet=ffi.new(Infinite);packet.speed=8;G.position(a.guns,0);local r=a.guns.records[0]
        packet.position[0],packet.position[1],packet.position[2]=r.position.x,r.position.y,r.position.z
        packet.type,packet.color,packet.angle=I(2),I(3),F(4)
        if op==413 or op==432 then packet.angle=V.normalize(packet.angle)end
        packet.initialLength,packet.lengthCap,packet.delay,packet.grow,packet.active,packet.fade,packet.width=F(5),F(6),I(7),I(8),I(9),I(10),F(11)
        packet.flags=I(12)
        if op==413 or op==432 then
            packet.flags=bit.bor(packet.flags,2);packet.sound,packet.commandSound=r.value204,r.value208
            if bit.band(packet.flags,4)~=0 then packet.id=I(1)end
        else packet.flags=bit.band(packet.flags,bit.bnot(2));packet.commandSound,packet.id=r.value204,r.value208 end
        if op==432 or op==434 then ffi.copy(packet.commands,r.patterns,432)end
        local id=L.spawn(p,packet,1)
        if args[1].var~=nil and(op==429 or op==434 or bit.band(packet.flags,4)==0)then V.write(v,args[1],id,'i')end
    elseif op==448 then local id=I(1);local l=L.find(p,id);while l do clear(p,l,true,false);l.id=0;l=L.find(p,id)end
    elseif op>=414 and op<=419 then
        local l=L.find(p,I(1));if l then
            if op==414 then l.x,l.y,l.z=F(2),F(3),0
            elseif op==415 then
                -- 原EXE 0x416556调用0x4108A0，原样写对象+0x44c的三浮点数。
                -- 持续激光对应velocity，直线激光则别名到params的angle/lengthCap/initialLength。
                local fields=ffi.cast('float*',l.params);fields[3],fields[4],fields[5]=F(2),F(3),0
            elseif op==416 then l.speed=F(2)
            elseif op==417 then l.width=F(2)
            elseif op==418 then l.angle=F(2)
            elseif op==419 then
                -- +0x45c：持续激光angularVelocity；直线激光params.width。
                ffi.cast('float*',l.params)[7]=F(2)
            end
        end
    else return false end
    return true
end
local function lineCommands(p,l)
    local rows=ffi.cast(Commands,l.params.commands)
    for budget=1,65536 do
        if l.command_index>=18 then return end
        local c=rows[l.command_index];local op=tonumber(ffi.cast('uint32_t',c.value4))
        if op==0 or c.value5==0 and l.flags~=0 then return end
        local t
        if op==1 then l.flags=bit.bor(l.flags,1);l.patterns[0].timer=timer()
        elseif op==4 then
            t=l.patterns[1];t.speed=tonumber(c.real0);t.angle=c.real1<=-990 and l.angle or c.real1>=990 and assert(p.host.aim)(l)or tonumber(c.real1)
            t.x,t.y=polar(t.angle,t.speed);t.timer,t.duration=timer(),tonumber(c.value2);l.flags=bit.bor(l.flags,4)
            if l.command_index~=0 and l.params.commandSound>=0 then event(p,'sound',tonumber(l.params.commandSound),l.x)end
        elseif op==8 then
            t=l.patterns[2];t.speed,t.angle,t.duration,t.timer=tonumber(c.real0),tonumber(c.real1),tonumber(c.value2),timer();l.flags=bit.bor(l.flags,8)
            if l.command_index~=0 and l.params.commandSound>=0 then event(p,'sound',tonumber(l.params.commandSound),l.x)end
        elseif op==0x10 or op==0x20 or op==0x40 then
            t=l.patterns[3];t.angle,t.speed,t.duration,t.limit,t.count,t.timer=tonumber(c.real0),c.real1> -999 and tonumber(c.real1)or l.speed,tonumber(c.value2),tonumber(c.value3),0,timer()
            l.flags=bit.bor(l.flags,op)
        elseif op==0x100 and c.value2>0 then
            t=l.patterns[4];t.speed=c.real0>=0 and tonumber(c.real0)or l.speed;c.value2=c.value2-1;t.limit,t.count,t.sides=tonumber(c.value2),0,tonumber(c.value3);l.flags=bit.bor(l.flags,op)
        elseif op==0x200 then l.protection=tonumber(c.value2)
        elseif op==0x800 then l.vm=OriginalANM.new(11,'bullet',assert(types[tonumber(c.value2)]).script+tonumber(c.value3),nil,nil,p.host.random)
        elseif op==0x1000 then l.flags=bit.bor(l.flags,op);l.patterns[5].timer=timer(tonumber(c.value2))
        elseif op==0x2000 then l.state=3
        elseif op==0x4000 then event(p,'sound',tonumber(c.value2),l.x)
        elseif op==0x20000 or op==0x40000 then l.flags=bit.bor(l.flags,op);l.patterns[6].timer=timer(tonumber(c.value2))
        elseif op==0x200000 then l.id=tonumber(c.value2)
        elseif op==0x400000 then l.command_index=tonumber(c.value2)-1
        elseif op==0x800000 then t=l.patterns[8];t.speed,t.angle,t.duration,t.timer=tonumber(c.real0),tonumber(c.real1),tonumber(c.value2),timer();l.flags=bit.bor(l.flags,op)
        end -- 其余值由原作default分支跳过。
        l.command_index=l.command_index+1
    end
    error('TH11直线激光同帧命令未收敛')
end
local function lineMotion(p,l,scale)
    if bit.band(l.flags,4)~=0 then
        local t=l.patterns[1]
        if t.timer.current>=t.duration then l.flags=bit.band(l.flags,bit.bnot(4))
        else
            l.speed=f(l.speed+f(t.speed*scale));l.vx,l.vy,l.vz=f(l.vx+f(t.x*scale)),f(l.vy+f(t.y*scale)),f(l.vz+f(t.z*scale))
            if math.abs(l.vx)>f(.0001)or math.abs(l.vy)>f(.0001)then l.angle=f(math.atan2(l.vy,l.vx))end
        end;tick(t.timer,scale)
    end
    if bit.band(l.flags,0x10)~=0 then
        local t=l.patterns[3];local magnitude
        if t.timer.current>=t.duration then
            if l.params.commandSound>=0 then event(p,'sound',tonumber(l.params.commandSound),l.x)end
            t.count=t.count+1;if t.count>=t.limit then l.flags=bit.band(l.flags,bit.bnot(0x10))end
            l.angle,l.speed=f(l.angle+t.angle),t.speed;magnitude=l.speed;t.timer=timer()
        else magnitude=f(l.speed-t.timer.fraction*l.speed/t.duration)end
        l.vx,l.vy=polar(l.angle,magnitude);tick(t.timer,scale)
    end
    if bit.band(l.flags,0x100)~=0 then
        local t=l.patterns[4];local dx,dy=polar(l.angle,l.length);local x,y=f(l.x+dx),f(l.y+dy)
        if outside(x,y,0,0)then
            local reflected=false
            for _,side in ipairs({1,2,4,8})do
                local hit=side==1 and y<0 or side==2 and y>448 or side==4 and x< -192 or side==8 and x>192
                if bit.band(t.sides,side)~=0 and hit then
                    local q=l.params;q.position[0],q.position[1],q.position[2]=side==4 and f(-x-384)or side==8 and f(384-x)or x,side==1 and -y or side==2 and f(896-y)or y,0
                    q.angle=side<4 and -l.angle or V.normalize(f(-l.angle-f(math.pi)));q.speed=t.speed
                    L.spawn(p,q,0);reflected=true
                end
            end
            if reflected then l.flags=bit.band(l.flags,bit.bnot(0x100));if l.params.commandSound>=0 then event(p,'sound',tonumber(l.params.commandSound),l.x)end end
        end
    end
    if bit.band(l.flags,0x1000)~=0 then
        local t=l.patterns[5].timer;if t.current<=0 then l.flags=bit.band(l.flags,bit.bnot(0x1000))else decrease(t,scale)end
    end
    if l.flags~=0 and l.protection~=0 then l.protection=l.protection-1 end
end
local function update(p,l,scale)
    local q=l.params;local ox,oy=l.x,l.y
    if l.kind==0 then
        lineCommands(p,l);lineMotion(p,l,scale)
        if l.length<q.lengthCap then l.length=f(l.length+f(l.speed*scale));if q.lengthCap<l.length then l.length=tonumber(q.lengthCap)end
        else
            l.travel=f(l.travel+f(l.speed*scale));l.x,l.y,l.z=f(l.x+f(l.vx*scale)),f(l.y+f(l.vy*scale)),f(l.z+f(l.vz*scale))
            if q.endDistance>0 and l.length+l.travel>q.endDistance then l.length=f(q.endDistance-l.travel);q.lengthCap=l.length;if l.length<=0 then return false end end
        end
        if l.grace.current<=0 then local dx,dy=polar(l.angle,l.length);if outside(l.x,l.y,l.width,l.width)and outside(f(l.x+dx),f(l.y+dy),l.width,l.width)then return false end
        else decrease(l.grace,scale)end
    else
        if l.length<q.lengthCap then l.length=f(l.length+f(l.speed*scale));if q.lengthCap<l.length then l.length=tonumber(q.lengthCap)end end
        l.angle=V.normalize(f(l.angle+f(q.angularVelocity*scale)))
        if bit.band(q.flags,1)~=0 then local boss=assert(p.host.boss)();if boss then l.x,l.y,l.z=unpack(boss.world.position)end end
        ox,oy=l.x,l.y
        l.x,l.y,l.z=f(l.x+f(q.velocity[0]*scale)),f(l.y+f(q.velocity[1]*scale)),f(l.z+f(q.velocity[2]*scale))
        if l.state==3 then if l.timer.current>=q.delay then l.timer=timer();l.state=4 end
        else
            if l.state==4 then
                if l.timer.current>=q.grow then l.timer=timer();l.width=tonumber(q.width);l.state=2
                else l.width=f(q.width*l.timer.fraction/q.grow)end
            end
            if l.state==2 and l.timer.current>=q.active then l.timer=timer();l.state=5 end
            if l.state==5 then if l.timer.current>=q.fade then return false end;l.width=f(q.width-l.timer.fraction*q.width/q.fade)end
        end
    end
    Affix.move(11,l,ox,oy,0,true)
    if l.length>16 and (l.kind==0 and l.width>3 or l.kind==1 and (l.state==4 or l.state==2))then
        local dx,dy=polar(l.angle,f(l.length/10));local width=l.width<32 and l.width*.5 or l.width-(16+l.width)/(l.kind==0 and 2 or 3)
        local result=assert(p.host.collision,'TH11激光自机判定缺失')(l,f(l.x+dx),f(l.y+dy),f(width),f(l.length*4/5))
        if result~=0 then event(p,'collision',l,result)end
    end
    local sprite=l.vm.data.sprites[l.vm.sprite]
    if sprite then l.vm.scale[1],l.vm.scale[2]=f(l.width/sprite[4]),f(l.length/sprite[5])end
    OriginalANM.step(l.vm,scale);if l.travel==0 then OriginalANM.step(l.glow,scale)end
    return true
end
L.update_one=update
function L.update(p,scale)
    scale=f(scale or 1);local l=p.head
    while l do
        local next=l.next
        if l.clearing~=0 then l.clearing=l.clearing+1 end
        if l.state==1 or l.clearing>=2 or not update(p,l,scale)then
            if l.previous then l.previous.next=l.next else p.head=l.next end
            if l.next then l.next.previous=l.previous else p.tail=l.previous end
            p.count=p.count-1;event(p,'delete',l)
        else tick(l.timer,scale);event(p,'update',l)end
        l=next
    end
end
function L.draw(p)
    local l=p.head
    while l do
        if l.state~=1 then
            local dx,dy=polar(l.angle,l.length*.5)
            OriginalANM.draw(l.vm,l.x+dx,224-l.y-dy,nil,nil,nil,nil,nil,nil,-V.normalize(f(l.angle+f(math.pi/2)))*180/math.pi)
            if l.travel==0 then OriginalANM.draw(l.glow,l.x,224-l.y)end
        end
        l=l.next
    end
end
L.Line,L.Infinite=Line,Infinite
return L
