local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH11 BulletMotionPatterns.cpp：共享第3槽的转向及独立加速状态；保持原作执行顺序。
-- 尚未接入的反弹、插值等状态拒绝推进，避免把轨迹简化成匀速。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/11/tween.lua')
local f=V.f32
local M={supported=bit.bor(1,4,8,0x10,0x20,0x40,0x100,0x1000,0x20000,0x40000,0x800000,0x2000000,0x8000000)}
local function advance(t,scale)
    t.previous=t.current
    if scale>V.f32(.99) and scale<V.f32(1.01) then t.current=t.current+1;t.fraction=f(t.fraction+1)
    else t.fraction=f(t.fraction+scale);t.current=t.fraction<0 and math.ceil(t.fraction) or math.floor(t.fraction) end
end
local function set(t,n,method)
    -- StageTimerView::SetFrame(value)只把value写入previous，当前值归零。
    t.previous=method and n or n-1;t.current=method and 0 or n;t.fraction=f(t.current)
end
local function velocity(b,speed)
    b.vx=f(math.cos(b.angle)*speed);b.vy=f(math.sin(b.angle)*speed)
end
local function flag(b,mask) return bit.band(b.flags,mask)~=0 end
local function clear(b,mask) b.flags=bit.band(b.flags,bit.bnot(mask)) end
local function angle(b,n)
    if n<=-990 then return b.angle end
    if n>=990 then return assert(b.host.aim,'TH11弹幕缺少自机方向接口')(b) end
    return n
end
local function sound(b)
    if b.sound>=0 then assert(b.host.sound,'TH11弹幕缺少原作音效接口')(b.sound,b) end
end
function M.new(p,host)
    local b={x=f(p.x),y=f(p.y),z=f(p.z),vx=f(p.vx),vy=f(p.vy),vz=f(p.vz or 0),
        speed=f(p.speed),angle=f(p.angle),flags=0,sound=assert(p.sound),patterns={},host=assert(host),command_index=0}
    for i=0,10 do b.patterns[i]={timer={previous=0,current=0,fraction=0},speed=0,angle=0,x=0,y=0,z=0,duration=0,limit=0,count=0} end
    return b
end
function M.apply(b,c)
    local op=tonumber(c.value4)
    if op==1 then
        b.flags=bit.bor(b.flags,1);set(b.patterns[0].timer,0);b.patterns[0].z=0
    elseif op==4 then
        local p=b.patterns[1];b.flags=bit.bor(b.flags,4)
        p.speed,p.angle=tonumber(c.real0),angle(b,tonumber(c.real1));set(p.timer,0);p.duration=tonumber(c.value2)
        p.x,p.y=f(math.cos(p.angle)*p.speed),f(math.sin(p.angle)*p.speed)
        if b.command_index~=0 then sound(b) end
    elseif op==8 then
        local p=b.patterns[2];b.flags=bit.bor(b.flags,8)
        p.speed,p.angle=tonumber(c.real0),tonumber(c.real1);set(p.timer,0);p.duration=tonumber(c.value2)
        if b.command_index~=0 then sound(b) end
    elseif op==0x10 or op==0x20 or op==0x40 then
        local p=b.patterns[3];b.flags=bit.bor(b.flags,op)
        p.angle=angle(b,tonumber(c.real0));p.speed=c.real1> -999 and tonumber(c.real1) or b.speed
        set(p.timer,0);p.duration,p.limit,p.count=tonumber(c.value2),tonumber(c.value3),0
    elseif op==0x1000 then b.flags=bit.bor(b.flags,op);set(b.patterns[5].timer,tonumber(c.value2))
    elseif op==0x100 then
        local p=b.patterns[4];b.flags=bit.bor(b.flags,op)
        p.speed,p.limit,p.count,p.sides=tonumber(c.real0),tonumber(c.value2),0,tonumber(c.value3)
    elseif op==0x20000 or op==0x40000 then
        b.flags=bit.bor(b.flags,op);set(b.patterns[op==0x20000 and 6 or 7].timer,tonumber(c.value2))
    elseif op==0x800000 then
        local p=b.patterns[8];b.flags=bit.bor(b.flags,op)
        p.speed,p.angle=tonumber(c.real0),tonumber(c.real1);set(p.timer,-1,true);p.duration=tonumber(c.value2)
    elseif op==0x2000000 then
        local p=b.patterns[9];b.flags=bit.bor(b.flags,op)
        p.x,p.y=tonumber(c.real0),tonumber(c.real1)
        if bit.band(c.value3,0x100)~=0 then p.x,p.y=f(p.x+b.x),f(b.y+p.y)end
        p.z,p.speed,p.duration,p.limit=0,b.speed,tonumber(c.value2),bit.band(c.value3,255);set(p.timer,0)
        p.tween=T.new({b.x,b.y,b.z},{p.x,p.y,0},p.duration,p.limit)
    elseif op==0x8000000 then
        local p=b.patterns[10];b.flags=bit.bor(b.flags,op)
        p.angle,p.speed=tonumber(c.real0),tonumber(c.real1)
        p.x,p.y,p.z=f(math.cos(p.angle)*p.speed),f(math.sin(p.angle)*p.speed),0
        p.duration=tonumber(c.value2);set(p.timer,-1,true)
    else return false end
    return true
end
local function turn(b,mask,scale)
    if not flag(b,mask) then return end
    local p=b.patterns[3]
    local speed
    if p.timer.current>=p.duration then
        sound(b);p.count=p.count+1;if p.count>=p.limit then clear(b,mask) end
        if mask==0x10 then b.angle=f(b.angle+p.angle)
        elseif mask==0x40 then b.angle=p.angle
        else b.angle=V.normalize(f(assert(b.host.aim)(b)+p.angle)) end
        b.speed=p.speed;speed=b.speed;set(p.timer,-1,true)
    else speed=f(b.speed-p.timer.fraction*b.speed/p.duration) end
    velocity(b,speed);advance(p.timer,scale)
end
function M.update(b,scale)
    scale=f(scale or 1)
    assert(bit.band(b.flags,bit.bnot(M.supported))==0,'TH11子弹运动状态尚未接入')
    if flag(b,1) then
        local p=b.patterns[0]
        if p.timer.current<=16 then velocity(b,f(f(5-p.timer.fraction*5*.0625)+b.speed))
        else clear(b,1) end
        advance(p.timer,scale)
    end
    if flag(b,4) then
        local p=b.patterns[1]
        if p.timer.current>=p.duration then clear(b,4)
        else
            b.speed=f(b.speed+f(p.speed*scale));b.vx=f(b.vx+f(p.x*scale));b.vy=f(b.vy+f(p.y*scale));b.vz=f(b.vz+f(p.z*scale))
            if math.abs(b.vx)>V.f32(.0001) or math.abs(b.vy)>V.f32(.0001) then b.angle=f(math.atan2(b.vy,b.vx)) end
        end
        advance(p.timer,scale)
    end
    if flag(b,8) then
        local p=b.patterns[2]
        if p.timer.current>=p.duration then clear(b,8)
        else b.angle=V.normalize(f(b.angle+f(p.angle*scale)));b.speed=f(b.speed+f(p.speed*scale));velocity(b,b.speed) end
        advance(p.timer,scale)
    end
    turn(b,0x10,scale);turn(b,0x40,scale);turn(b,0x20,scale)
    if flag(b,0x100)and(b.x<=-192 or b.x>=192 or b.y<=0 or b.y>=448)then
        local p=b.patterns[4];local reflected=false
        if bit.band(p.sides,1)~=0 and b.y<0 then b.angle=-b.angle;b.y=-b.y;reflected=true end
        if bit.band(p.sides,2)~=0 and b.y>=448 then b.angle=-b.angle;b.y=f((448-b.y)+448);reflected=true end
        if bit.band(p.sides,8)~=0 and b.x>=192 then b.angle=V.normalize(f(-b.angle-f(math.pi)));b.x=f(384-b.x);reflected=true end
        if bit.band(p.sides,4)~=0 and b.x< -192 then b.angle=V.normalize(f(-b.angle-f(math.pi)));b.x=f(-384-b.x);reflected=true end
        if p.speed> -990 then b.speed=p.speed end;velocity(b,b.speed)
        if reflected then p.count=p.count+1;sound(b)end
        if p.count>=p.limit then clear(b,0x100)end
    end
    if flag(b,0x800000) then
        local p=b.patterns[8]
        if p.timer.current>=p.duration then clear(b,0x800000)
        else
            local target=V.normalize(f(p.angle+assert(b.host.aim)(b)))
            local d=target-b.angle
            local pi,tau=V.f32(math.pi),V.f32(2*math.pi)
            if d>pi then d=target-(b.angle+tau) elseif -d>pi then d=target-(b.angle-tau) end
            b.angle=V.normalize(f(b.angle+f(f(f(d)*p.speed)*scale)));velocity(b,b.speed)
        end
        advance(p.timer,scale)
    end
    if flag(b,0x2000000)then
        local p=b.patterns[9]
        if p.timer.current>=p.duration then clear(b,0x2000000);b.speed=p.speed;b.x,b.y,b.z=p.x,p.y,p.z;velocity(b,b.speed)
        else
            local position=T.step(p.tween,scale)
            b.vx,b.vy,b.vz=f(position[1]-b.x),f(position[2]-b.y),f(position[3]-b.z)
            if math.abs(b.vx)>f(.0001)or math.abs(b.vy)>f(.0001)then b.angle=f(math.atan2(b.vy,b.vx))end
        end
        b.vz=0;advance(p.timer,scale)
    end
    if flag(b,0x8000000)then
        local p=b.patterns[10]
        if p.timer.current>=p.duration then clear(b,0xa)
        else local x,y=b.x,b.y;b.x=f(b.x+f(p.x*scale));b.y=f(b.y+f(p.y*scale));b.z=f(b.z+f(p.z*scale));Affix.move(11,b,x,y,Affix.radius11(b),false,true)end
        set(p.timer,-1,true)
    end
    if flag(b,0x1000) then
        local t=b.patterns[5].timer
        if t.current<=0 then clear(b,0x1000)
        else
            t.previous=t.current
            local step=scale>V.f32(.99) and scale<V.f32(1.01) and 1 or scale
            t.fraction=f(t.fraction-step);t.current=t.fraction<0 and math.ceil(t.fraction) or math.floor(t.fraction)
        end
    end
end
function M.wrap(b,scale,width,height)
    scale=f(scale or 1)
    local function outside()return b.x+width*.5<=-192 or b.x-width*.5>=192 or b.y+height*.5<=0 or b.y-height*.5>=448 end
    local function reduce(t)
        t.previous=t.current
        t.fraction=f(t.fraction-(scale>f(.99)and scale<f(1.01)and 1 or scale))
        t.current=t.fraction<0 and math.ceil(t.fraction)or math.floor(t.fraction)
    end
    if flag(b,0x20000)and outside()then
        local t=b.patterns[6].timer
        if b.x< -192 then b.x=f(width+384+b.x);reduce(t);sound(b)
        elseif b.x>192 then b.x=f(b.x-(width+384));reduce(t);sound(b)end
        if t.current<=0 then clear(b,0x20000)end
    end
    if flag(b,0x40000)and outside()then
        local t=b.patterns[7].timer
        if b.y<0 then b.y=f(height+448+b.y);reduce(t);sound(b)
        elseif b.y>448 then b.y=f(b.y-(height+448));reduce(t);sound(b)end
        if t.current<=0 then clear(b,0x40000)end
    end
end
return M
