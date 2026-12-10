-- TH16 EnemyBulletShooter / BulletManager::shoot_one(412CB0)；出生几何保留每步SSE单精度舍入。
local ffi=require('ffi')
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local f=V.f32
local pi,tau=f(math.pi),f(2*math.pi)
local Record=ffi.typeof([[struct {
 int32_t type;uint32_t color;struct {float x,y,z;} pos;
 float ang_aim,ang_bullet_dist,spd1,spd2,distance;
 struct {float r,s,m,n;int32_t a,b,c,d;uint32_t type;int32_t slot;uint32_t string_id;} ex[18];
 float laser_new_arg_4;uint8_t unknown344[12];
 struct {int32_t start_time,expand_time,duration,shrink_time;} laser_timing;
 uint32_t flags;int16_t count,layers;uint16_t aim_type,aim_type_high;
 uint32_t sfx_flags;int32_t shot_sfx,shot_transform_sfx;uint32_t start_transform,unknown37c;
}]])
assert(ffi.sizeof(Record)==0x380 and ffi.offsetof(Record,'ex')==0x28 and ffi.offsetof(Record,'count')==0x364)
local G={Record=Record}
local Vector=ffi.typeof('struct {float x,y,z;}')
local Records,Vectors=ffi.typeof('$[16]',Record),ffi.typeof('$[16]',Vector)
local function index(n,limit)
    assert(n>=0 and n<limit and n==math.floor(n),'TH16发射记录索引越界')
    return n
end
function G.new(host)
    local g={host=assert(host),records=ffi.new(Records),offsets=ffi.new(Vectors),origins=ffi.new(Vectors),next_ex={},strings={}}
    for i=0,15 do g.records[i].shot_transform_sfx=-1;g.next_ex[i]=0;g.strings[i]={}end
    return g
end
function G.position(g,i)
    local p,o,origin=g.records[i].pos,g.offsets[i],g.origins[i]
    if origin.z>f(.9)then p.x,p.y,p.z=f(origin.x+o.x),f(origin.y+o.y),0
    else local world=assert(g.host.position)();p.x,p.y,p.z=f(o.x+world.x),f(o.y+world.y),f(o.z+world.z)end
end
function G.command(g,v,row)
    local op,args=row.op,row.args
    local function I(n)return V.argument(v,args[n],'i',n)end
    local function F(n)return V.argument(v,args[n],'f',n)end
    if not(op>=600 and op<=612 or op==614 or op>=617 and op<=622 or op>=624 and op<=628 or op==640 or op==641 or op==700 or op==701)then return false end
    local n=I(1)
    if op>=609 and op<=612 and(n<0 or n>=18)then n=0 end
    n=index(n,16)
    local r,o,origin=g.records[n],g.offsets[n],g.origins[n]
    if op==600 then
        ffi.fill(r,ffi.sizeof(Record));r.spd1,r.count,r.layers,r.shot_sfx,r.shot_transform_sfx,r.sfx_flags=2,1,1,21,38,0x23
        o.x,o.y,origin.x,origin.y,origin.z=0,0,0,0,0;g.next_ex[n]=0;g.strings[n]={}
    elseif op==601 then G.position(g,n);assert(g.host.emit)(r,g.strings[n])
    elseif op==602 then r.type,r.color=I(2),I(3)
    elseif op==603 then o.x,o.y=F(2),F(3)
    elseif op==604 then r.ang_aim,r.ang_bullet_dist=F(2),F(3)
    elseif op==605 then r.spd1,r.spd2=F(2),F(3)
    elseif op==606 then r.count,r.layers=I(2),I(3)
    elseif op==607 then r.aim_type=I(2)
    elseif op==608 then r.shot_sfx,r.shot_transform_sfx=I(2),I(3)
    elseif op>=609 and op<=612 then
        local next_slot=op==611 or op==612
        local ex_index=index(next_slot and g.next_ex[n]or I(2),18)
        local ex=r.ex[ex_index];local at=next_slot and 2 or 3
        ex.slot,ex.type,ex.a,ex.b=I(at),I(at+1),I(at+2),I(at+3);at=at+4
        if op==610 or op==612 then ex.c,ex.d=I(at),I(at+1);at=at+2 end
        ex.r,ex.s=F(at),F(at+1);at=at+2
        if op==610 or op==612 then ex.m,ex.n=F(at),F(at+1)end
        g.next_ex[n]=ex_index+1
    elseif op==614 then
        local source=index(I(2),16);g.records[n]=g.records[source];g.offsets[n]=g.offsets[source];g.origins[n]=g.origins[source]
        local strings=g.strings[source];g.strings[n]={};for k,value in pairs(strings)do g.strings[n][k]=value end
        -- 原作etCopy不复制下一变换槽游标。
    elseif op==624 or op==625 then
        local d=assert(g.host.difficulty);assert(d>=0 and d<=4);d=math.min(d,3)
        if op==624 then r.spd1,r.spd2=F(2+d),F(6+d)else r.count,r.layers=I(2+d),I(6+d)end
    elseif op==626 then local angle,radius=F(2),F(3);o.x,o.y=f(math.cos(angle)*radius),f(math.sin(angle)*radius)
    elseif op==627 then r.distance=F(2)
    elseif op==628 then origin.x,origin.y=F(2),F(3);origin.z=origin.x< -990 and 0 or 1
    elseif op==640 then
        local i=index(I(2),18);local value=assert(args[3].value);assert(type(value)=='string')
        g.strings[n][i]=value;r.ex[i].string_id=i+1
    elseif op==641 then g.next_ex[n]=math.max(0,g.next_ex[n]-1)
    elseif op==700 then r.pos.x,r.pos.y,r.pos.z,r.laser_new_arg_4=F(2),F(3),F(4),F(5)
    elseif op==701 then
        local t=r.laser_timing;t.start_time,t.expand_time,t.duration,t.shrink_time,r.flags=I(2),I(3),I(4),I(5),I(6)
    else
        local rank=assert(g.host.rank)()
        if op==619 then
            local low1,low2,high1,high2=F(2),F(3),F(4),F(5)
            local function mix(low,high)return f(f(f(f(high-low)*f(rank+1024))/2048)+low)end
            r.spd1,r.spd2=mix(low1,high1),mix(low2,high2)
        elseif op==622 then
            local function mix(low,high)
                local amount=bit.tobit(bit.tobit(high-low)*bit.tobit(rank+1024))/2048
                return bit.tobit((amount<0 and math.ceil(amount)or math.floor(amount))+low)
            end
            local low1,low2,high1,high2=I(2),I(3),I(4),I(5);r.count,r.layers=mix(low1,high1),mix(low2,high2)
        else
            local selected
            if op==617 or op==620 then selected=rank>=512 and 6 or rank>=-512 and 4 or 2
            else selected=rank>=600 and 10 or rank>=200 and 8 or rank>=-200 and 6 or rank>=-600 and 4 or 2 end
            if op==617 or op==618 then r.spd1,r.spd2=F(selected),F(selected+1)else r.count,r.layers=I(selected),I(selected+1)end
        end
    end
    return true
end
function G.geometry(p,i,layer,reference,random)
    local count,layers,pattern=tonumber(p.count),tonumber(p.layers),tonumber(p.aim_type)
    local spread,aim=tonumber(p.ang_bullet_dist),tonumber(p.ang_aim)
    local first,last=tonumber(p.spd1),tonumber(p.spd2)
    local speed=first
    if layers>1 then speed=f(first-f(f(f(first-last)*layer)/(layers-1)))end
    local angle=0
    local function ring()return f(f(i*tau)/count)end
    if pattern==0 or pattern==1 then
        if count%2==1 then angle=f(math.floor((i+1)/2)*spread)
        else angle=f(f(math.floor(i/2)*spread)+f(spread*.5))end
        if i%2==1 then angle=f(-angle)end
        if pattern==0 then angle=f(angle+reference)end
        angle=f(angle+aim)
    elseif pattern>=2 and pattern<=5 then
        if pattern==2 or pattern==4 then angle=f(angle+reference)end
        if pattern==4 or pattern==5 then angle=f(angle+f(pi/count))end
        angle=f(angle+ring());angle=f(angle+f(f(layer*spread)+aim))
    elseif pattern==6 then angle=f(aim+f(R.signed(assert(random))*spread))
    elseif pattern==7 then
        speed=f(f(R.float01(assert(random))*last)+first)
        angle=f(angle+ring());angle=f(angle+f(f(layer*spread)+aim))
    elseif pattern==8 then
        angle=f(aim+f(R.signed(assert(random))*spread))
        speed=f(f(R.float01(random)*last)+first)
    elseif pattern==9 or pattern==10 then
        if layers%2==1 then
            angle=f(f(math.floor((layer+1)/2)*spread)+ring())
            if layers>1 then speed=f(f(f(f(last-first)*((layer+1)-((layer+1)%2)))/(layers-1))+first)end
        else
            angle=f(f(f(math.floor(layer/2)*spread)+f(spread*.5))+ring())
            if layers>1 then speed=f(f(f(f(last-first)*(layer-layer%2))/(layers-1))+first)end
        end
        if layer%2==1 then angle=f(-angle)end
        if pattern==9 then angle=f(angle+reference)end
        angle=f(angle+aim)
    elseif pattern==11 or pattern==12 then
        local x=ring();if pattern==12 then x=f(x+f(pi/count))end
        angle=f(angle+f(aim+x))
        speed=f(speed*f(1-f(math.abs(f(math.sin(x)))*last)))
    end
    local normalized=V.normalize(V.normalize(f(angle+0)))
    local x,y=tonumber(p.pos.x),tonumber(p.pos.y)
    if p.distance~=0 then
        x=f(x+f(math.cos(normalized)*p.distance));y=f(y+f(math.sin(normalized)*p.distance))
    end
    -- 原作速度向量使用包裹前的角度，位置偏移使用已包裹角度。
    return{x=x,y=y,z=f(.1),angle=normalized,speed=speed,vx=f(math.cos(angle)*speed),vy=f(math.sin(angle)*speed),vz=0}
end
return G
