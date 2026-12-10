-- TH11发射器记录；对应SecondaryActorInstructionCases.inc/Records.hpp及BulletSpawn.cpp。
-- 此层只负责原始指令和出生几何，子弹变换、动画、容量及碰撞由真实宿主处理。
local ffi=require('ffi')
local V=dofile('mod/GAME/original/modern_vm.lua')
local Record=ffi.typeof([[struct {
    int16_t type,subtype;
    struct {float x,y,z;} position;
    float angle,angle2,speed,speed2,value20;
    struct {float real0,real1;int32_t value2,value3,value4,value5;} patterns[18];
    uint8_t unknown1d4[36];
    int16_t count0,count1,kind,unknown1fe;
    uint32_t flags;
    int32_t value204,value208;
    float unknown20c,unknown210;
}]])
assert(ffi.sizeof(Record)==0x214 and ffi.offsetof(Record,'patterns')==0x24)
local Vector=ffi.typeof('struct {float x,y,z;}')
local Records,Vectors=ffi.typeof('$[8]',Record),ffi.typeof('$[8]',Vector)
local G={Record=Record}
function G.new(host)
    return {host=assert(host),records=ffi.new(Records),local_pos=ffi.new(Vectors),offset=ffi.new(Vectors)}
end
local function index(n,limit,what)
    assert(n>=0 and n<limit and n==math.floor(n),'TH11'..what..'索引越界：'..n);return n
end
function G.position(g,i)
    i=index(i,8,'发射器')
    local p,l,o=g.records[i].position,g.local_pos[i],g.offset[i]
    if o.z>.89999997615814209 then p.x,p.y,p.z=o.x+l.x,o.y+l.y,0
    else
        local world=assert(g.host.position,'TH11发射器缺少原作坐标接口')()
        p.x,p.y,p.z=l.x+world.x,l.y+world.y,l.z+world.z
    end
end
function G.command(g,v,row)
    local op,a=row.op,row.args
    local function I(n) return V.read(v,a[n],'i') end
    local function F(n)
        local value=V.read(v,a[n],'f')
        assert(value~=nil,'TH11发射器浮点参数缺失：'..v.name..' / opcode '..op..' 参数 '..n)
        return value
    end
    if op==355 or op==356 then
        local d=assert(g.host.difficulty_index,'TH11难度序号缺失')
        assert(d>=0 and d<=4,'TH11难度序号越界')
        V.write(v,a[1],V.read(v,a[math.min(d,3)+2],op==355 and 'i' or 'f'),op==355 and 'i' or 'f')
        return true
    end
    if not ((op>=400 and op<=409) or op==411 or (op>=435 and op<=439)) then return false end
    if op==411 then
        -- 原指令先读来源参数；只复制记录，不复制另行存储的局部/绝对偏移。
        local source=index(I(2),8,'发射器');local destination=index(I(1),8,'发射器')
        g.records[destination]=g.records[source];return true
    end
    local i=index(I(1),8,'发射器')
    local r,l,o=g.records[i],g.local_pos[i],g.offset[i]
    if op==400 then
        ffi.fill(r,ffi.sizeof(Record));r.count0,r.count1,r.speed=1,1,2
        r.value204,r.value208,r.flags=7,0x18,0x83
        l.x,l.y=0,0;o.x,o.y,o.z=0,0,0
    elseif op==401 then
        G.position(g,i);assert(g.host.emit,'TH11子弹出生宿主缺失')(r)
    elseif op==402 then r.type=I(2);r.subtype=I(3)
    elseif op==403 then l.x=F(2);l.y=F(3)
    elseif op==404 then r.angle=F(2);r.angle2=F(3)
    elseif op==405 then r.speed=F(2);r.speed2=F(3)
    elseif op==406 then r.count0=I(2);r.count1=I(3)
    elseif op==407 then r.kind=I(2)
    elseif op==408 then r.value204=I(2);r.value208=I(3)
    elseif op==409 then
        local p=r.patterns[index(I(2),18,'子弹变换')]
        p.value5=I(3);p.value4=I(4);p.value2=I(5);p.value3=I(6);p.real0=F(7);p.real1=F(8)
    elseif op==435 or op==436 then
        local d=assert(g.host.difficulty_index,'TH11难度序号缺失')
        assert(d>=0 and d<=4,'TH11难度序号越界');d=math.min(d,3)
        if op==435 then r.speed=F(2+d);r.speed2=F(6+d)
        else r.count0=I(2+d);r.count1=I(6+d) end
    elseif op==437 then
        local angle=F(2);local radius=F(3);l.x=math.cos(angle)*radius;l.y=math.sin(angle)*radius
    elseif op==438 then r.value20=F(2)
    elseif op==439 then o.x=F(2);o.y=F(3);o.z=o.x>=-990 and 1 or 0 end
    return true
end
-- 未分配宿主子弹前求出出生角和速度；随机必须使用原作共享的32位随机源。
function G.geometry(r,column,row,aim,random32)
    local f=V.f32
    local speed=tonumber(r.speed)
    if r.count1>1 then speed=f(speed-(speed-r.speed2)*row/r.count1) end
    local angle,kind=0,tonumber(ffi.cast('uint16_t',r.kind))
    local function between(high,low)
        local unit=f(assert(random32,'TH11随机发射缺少原作随机源')()*2.3283064365386962890625e-10)
        return f(low+f(unit*f(high-low)))
    end
    if kind==0 or kind==1 then
        if r.count0%2==1 then angle=f(math.floor((column+1)/2)*r.angle2)
        else angle=f(r.angle2*.5+math.floor(column/2)*r.angle2) end
        if column%2==1 then angle=-angle end
        if kind==0 then angle=f(angle+aim) end
        angle=f(r.angle+angle)
    elseif kind>=2 and kind<=5 then
        angle=(kind==2 or kind==4) and aim or 0
        if kind==4 or kind==5 then angle=f(V.f32(math.pi)/r.count0+angle) end
        local ring=f(column*6.283185482025146484375/r.count0+angle)
        angle=f(r.angle2*row+r.angle+ring)
    elseif kind==6 then angle=between(r.angle,r.angle2)
    elseif kind==7 then
        speed=between(r.speed,r.speed2)
        angle=f(r.angle2*row+r.angle+f(column*6.283185482025146484375/r.count0))
    elseif kind==8 then angle=between(r.angle,r.angle2);speed=between(r.speed,r.speed2) end
    local normalized=V.normalize(angle)
    local x,y=tonumber(r.position.x),tonumber(r.position.y)
    if r.value20~=0 then x=f(x+f(math.cos(normalized)*r.value20));y=f(f(math.sin(normalized)*r.value20)+y) end
    -- 原生速度向量使用归一化前的angle；不可从已归一化角重新推算。
    return {angle=normalized,speed=speed,x=x,y=y,z=V.f32(.1),vx=f(math.cos(angle)*speed),vy=f(math.sin(angle)*speed)}
end
return G
