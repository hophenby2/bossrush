-- TH04 port64/effects.cpp：96槽擦弹火花及16槽聚集弹，随机消耗与延迟发射同步。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local Bullets=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F={spark={},gather={}}
local S,G=F.spark,F.gather
local function trunc(n)local v=n<0 and math.ceil(n)or math.floor(n);return v==0 and 0 or v end
local function copy(row)local out={};for k,v in pairs(row)do out[k]=v end;return out end
local function motion()return{x=0,y=0,px=0,py=0,vx=0,vy=0}end
local function move(e)e.px,e.py=e.x,e.y;e.x,e.y=V.wrap(e.x+e.vx),V.wrap(e.y+e.vy)end
local function inside(x,y)return x%65536<=6144 and y%65536<=5888 end
function F.generator(seed)
    local r={state=(seed or 1)%4294967296,draws=0}
    function r:next15()
        local lo,hi=self.state%65536,math.floor(self.state/65536)
        self.state=(lo*0x4e35+((hi*0x4e35+lo*0x15a)%65536)*65536+1)%4294967296
        self.draws=self.draws+1;return math.floor(self.state/65536)%32768
    end
    function r:next_byte()return self:next15()%256 end
    return r
end
function S.new()
    local m={entities={},ring_offset=0}
    for index=0,95 do local e=motion();e.flag,e.age,e.angle=0,0,0;m.entities[index]=e end
    return m
end
function S.initialize(m,next_byte)
    for index=0,95 do local e=m.entities[index];e.angle=math.floor(e.angle/256)*256+next_byte()end
    m.ring_offset=math.floor(m.ring_offset/256)*256
end
local function slot(m)
    assert(m.ring_offset>=0 and m.ring_offset<1536 and m.ring_offset%16==0,'TH04火花环指针无效')
    return m.entities[m.ring_offset/16]
end
local function advance(m)m.ring_offset=(m.ring_offset+16)%65536;if m.ring_offset>=1536 then m.ring_offset=0 end end
local function start(e,x,y)e.flag,e.age,e.x,e.y=1,0,x,y end
function S.add_random(m,x,y,radius,count,random)
    if not inside(x,y)then return end
    repeat
        local e=slot(m)
        if e.flag==0 then start(e,x,y);e.vx,e.vy=V.polar(e.angle%256,V.wrap(radius+random:next16()%32))end
        advance(m);count=(count-1)%65536
    until count==0
end
function S.add_circle(m,x,y,radius,count)
    if not inside(x,y)then return end
    assert(count~=0,'TH04环状火花除数为零')
    local numerator=(count*256)%65536
    repeat
        local e=slot(m)
        if e.flag==0 then start(e,x,y);e.vx,e.vy=V.polar(math.floor(numerator/count)%256,radius)end
        advance(m);numerator=(numerator-256)%65536
    until numerator==0
end
function S.update(m)
    for index=0,95 do local e=m.entities[index]
        if e.flag~=0 then
            if e.flag~=1 then e.flag=0
            else
                move(e)
                if(e.x+64)%65536>=6272 or(e.y+64)%65536>=6016 then e.flag=2
                else e.vy=V.wrap(e.vy+1);e.age=(e.age+1)%256;if e.age>40 then e.flag=2 end end
            end
        end
    end
end
function S.pixel(cel,x,y)
    assert(cel>=0 and cel<8 and x>=0 and x<8 and y>=0 and y<8)
    if cel==0 then return x==3 and y<=3 or y==3 and x>=3 or x==4 and y>=4 or y==4 and x<=4 end
    if cel==1 or cel==4 then return y<3 and x==y+1 or y>=1 and y<=3 and x+y==8 or y>=4 and y<=6 and x+y==6
        or y>=5 and x+1==y or x>=3 and x<=4 and y>=3 and y<=4 end
    if cel==7 then local dx,dy=2*x-7,2*y-7;local d=dx*dx+dy*dy;return d>=50 and d<=58 or d==2 end
    local margin=(cel==2 or cel==5)and 1 or 2;return y>=margin and y<8-margin and(x==y or x+y==7)
end
function G.template()return{x=0,y=0,vx=0,vy=0,radius=1024,ring_points=8,color=9,angle_delta=2}end
function G.new()
    local m={entities={},scratch=G.template()}
    for index=0,15 do local e=motion();e.flag,e.color,e.radius,e.ring_points,e.angle,e.angle_delta,e.previous_radius,e.radius_delta=0,0,0,0,0,0,0,0
        e.bullet=Bullets.template();m.entities[index]=e end
    return m
end
function G.add(m,shape,bullet,only)
    -- C++赋值保留scratch对象地址；Boss可在一次更新中持有该模板引用。
    for k,v in pairs(shape)do m.scratch[k]=v end
    for index=0,15 do local e=m.entities[index]
        if e.flag==0 then
            e.flag=1;if only then e.bullet.spawn_type=0 else e.bullet=copy(bullet)end
            e.x,e.y,e.vx,e.vy=shape.x,shape.y,shape.vx,shape.vy
            e.radius,e.previous_radius=shape.radius,shape.radius
            e.angle,e.angle_delta,e.color,e.ring_points=0,shape.angle_delta,shape.color,shape.ring_points
            e.radius_delta=trunc(shape.radius/32);return true
        end
    end
    return false
end
function G.request(m,kind,bullet)
    assert(kind=='gather','TH04聚集池收到非聚集事件')
    local shape=G.template();shape.x,shape.y=bullet.x,bullet.y;return G.add(m,shape,bullet,false)
end
function G.update(m,release)
    for index=0,15 do local e=m.entities[index]
        if e.flag>=2 then e.flag=0
        elseif e.flag~=0 then
            move(e);e.previous_radius=e.radius;e.radius=V.wrap(e.radius-e.radius_delta);e.angle=(e.angle+e.angle_delta)%256
            if e.radius<32 then
                e.flag=2
                if e.bullet.spawn_type~=0 and release then local saved=copy(e.bullet);saved.x,saved.y=e.x,e.y;release(saved)end
            end
        end
    end
end
function G.points(m)
    local result={}
    for index=0,15 do local e=m.entities[index]
        if e.flag==1 then for i=0,e.ring_points-1 do
            local angle=(trunc(V.wrap(i*256)/e.ring_points)+e.angle)%256
            local x,y=V.polar(angle,e.radius);x,y=V.wrap(e.x+x),V.wrap(e.y+y)
            if x> -64 and x<6208 and y> -64 and y<5952 then result[#result+1]={x=x,y=y,color=e.color}end
        end end
    end
    return result
end
function G.pixel(x,y)
    assert(x>=0 and x<8 and y>=0 and y<8);local dx,dy=2*x-7,2*y-7;return dx*dx+dy*dy<=64
end
return F
