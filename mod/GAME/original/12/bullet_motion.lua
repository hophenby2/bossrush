local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH12 1.00b：40AA60变换初始化、40B670..40C47E运动虚函数。
-- 13个独立状态；完成返回值要求调用者同帧重新解释命令，不能沿用TH11的帧循环。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/11/tween.lua')
local f=V.f32
local M={}
local function timer()return{previous=0,current=0,fraction=0,flags=0}end
local function set(t,n,method)t.previous=method and n or n-1;t.current=method and 0 or n;t.fraction=f(t.current);t.flags=bit.bor(t.flags,1)end
local function tick(t,scale)
    t.previous=t.current
    if scale>f(.99)and scale<f(1.01)then t.current=t.current+1;t.fraction=f(t.fraction+1)
    else t.fraction=f(t.fraction+scale);t.current=t.fraction<0 and math.ceil(t.fraction)or math.floor(t.fraction)end
end
local function decrease(t,scale)
    t.previous=t.current;t.fraction=f(t.fraction-(scale>f(.99)and scale<f(1.01)and 1 or scale));t.current=t.fraction<0 and math.ceil(t.fraction)or math.floor(t.fraction)
end
local function flag(b,n)return bit.band(b.flags,n)~=0 end
local function clear(b,n)b.flags=bit.band(b.flags,bit.bnot(n))end
local function polar(p)p.x,p.y=f(math.cos(p.angle)*p.speed),f(math.sin(p.angle)*p.speed)end
local function velocity(b,speed)b.vx,b.vy=f(math.cos(b.angle)*speed),f(math.sin(b.angle)*speed)end
local function aim(b)return assert(b.host.aim,'TH12子弹自机方向未接入')(b)end
local function angle(b,n)return n<=-990 and b.angle or n>=990 and aim(b)or n end
local function sound(b)if b.sound>=0 then assert(b.host.sound)(b.sound,b)end end
function M.new(p,host)
    local b={x=f(p.x),y=f(p.y),z=f(p.z),vx=f(p.vx),vy=f(p.vy),vz=f(p.vz or 0),speed=f(p.speed),angle=f(p.angle),flags=0,
        sound=assert(p.sound),patterns={},host=assert(host),command_index=0}
    for i=0,12 do b.patterns[i]={timer=timer(),speed=0,angle=0,x=0,y=0,z=0,duration=0,limit=0,count=0}end
    return b
end
function M.apply(b,c)
    local op=tonumber(c.type);local values=c.values
    local x,y=tonumber(values[0].real),tonumber(values[1].real)
    local a,d=tonumber(values[2].integer),tonumber(values[3].integer)
    if op==1 then b.flags=bit.bor(b.flags,op);set(b.patterns[0].timer,0);b.patterns[0].z=0
    elseif op==4 or op==0x20000000 then
        local p=b.patterns[op==4 and 1 or 11];b.flags=bit.bor(b.flags,op)
        p.speed=op==4 and x or f((x-b.speed)/a);p.angle=angle(b,y);p.duration=a;set(p.timer,0);polar(p)
        if b.command_index~=0 then sound(b)end
    elseif op==8 then local p=b.patterns[2];b.flags=bit.bor(b.flags,op);p.speed,p.angle,p.duration=x,y,a;set(p.timer,0);if b.command_index~=0 then sound(b)end
    elseif op==0x10 or op==0x20 or op==0x40 then
        local p=b.patterns[3];b.flags=bit.bor(b.flags,op);p.angle,p.speed,p.duration,p.limit,p.count=angle(b,x),y> -999 and y or b.speed,a,d,0;set(p.timer,0)
    elseif op==0x100 then
        -- 原EXE写7F8=0、7FC=次数、800=墙掩码；上游C++此分支字段命名有偏移。
        local p=b.patterns[4];b.flags=bit.bor(b.flags,op);p.speed,p.z,p.duration,p.limit,p.count=x,0,0,a,d
    elseif op==0x400 then local p=b.patterns[12];b.flags=bit.bor(b.flags,op);set(p.timer,a);p.duration=d
    elseif op==0x1000 or op==0x20000 or op==0x40000 then
        b.flags=bit.bor(b.flags,op);set(b.patterns[op==0x1000 and 5 or op==0x20000 and 6 or 7].timer,a)
    elseif op==0x800000 then local p=b.patterns[8];b.flags=bit.bor(b.flags,op);p.speed,p.angle,p.duration=x,y,a;set(p.timer,0)
    elseif op==0x2000000 then
        local p=b.patterns[9];b.flags=bit.bor(b.flags,op);p.x,p.y=x,y
        if bit.band(d,0x100)~=0 then p.x,p.y=f(p.x+b.x),f(b.y+p.y)end
        p.z,p.speed,p.duration,p.limit=0,b.speed,a,bit.band(d,255);set(p.timer,0);p.tween=T.new({b.x,b.y,b.z},{p.x,p.y,0},a,p.limit)
    elseif op==0x8000000 then
        local p=b.patterns[10];b.flags=bit.bor(b.flags,op);p.angle,p.speed,p.z,p.duration=x,y,0,a;polar(p);set(p.timer,-1,true)
    else return false end
    return true
end
function M.component(b,op,scale)
    scale=f(scale or 1)
    if op==1 then
        local p=b.patterns[0];if p.timer.current>16 then clear(b,op);return 1 end
        velocity(b,f(f(5-p.timer.fraction*5*.0625)+b.speed));tick(p.timer,scale)
    elseif op==4 or op==0x20000000 then
        local p=b.patterns[op==4 and 1 or 11];if p.timer.current>=p.duration then clear(b,op);return 1 end
        b.speed=f(b.speed+p.speed*scale);b.vx=f(b.vx+f(p.x*scale));b.vy=f(b.vy+f(p.y*scale));b.vz=f(b.vz+f(p.z*scale))
        if math.abs(b.vx)>f(.0001)or math.abs(b.vy)>f(.0001)then b.angle=f(math.atan2(b.vy,b.vx))end;tick(p.timer,scale)
    elseif op==8 then
        local p=b.patterns[2];if p.timer.current>=p.duration then clear(b,op);return 1 end
        b.angle=V.normalize(f(b.angle+f(p.angle*scale)));b.speed=f(b.speed+p.speed*scale);velocity(b,b.speed);tick(p.timer,scale)
    elseif op==0x10 or op==0x40 or op==0x20 then
        local p=b.patterns[3];local speed
        if p.timer.current>=p.duration then
            sound(b);p.count=p.count+1
            b.angle=op==0x10 and f(b.angle+p.angle)or op==0x40 and p.angle or V.normalize(f(aim(b)+p.angle))
            b.speed=p.speed;speed=b.speed;set(p.timer,-1,true)
            if p.count>=p.limit then velocity(b,speed);clear(b,op);return 1 end
        else speed=f(b.speed-p.timer.fraction*b.speed/p.duration)end
        velocity(b,speed);tick(p.timer,scale)
    elseif op==0x100 then
        if b.x<=-192 or b.x>=192 or b.y<=0 or b.y>=448 then
            local p=b.patterns[4];local reflected=false;local passive=bit.band(p.count,0x10)~=0
            if bit.band(p.count,1)~=0 and b.y<0 then if not passive then b.angle,b.y=-b.angle,-b.y end;reflected=true end
            if bit.band(p.count,2)~=0 and b.y>=448 then if not passive then b.angle,b.y=-b.angle,f(448+(448-b.y))end;reflected=true end
            if bit.band(p.count,8)~=0 and b.x>=192 then if not passive then b.angle,b.x=V.normalize(f(-b.angle-f(math.pi))),f(384-b.x)end;reflected=true end
            if bit.band(p.count,4)~=0 and b.x< -192 then if not passive then b.angle,b.x=V.normalize(f(-b.angle-f(math.pi))),f(-384-b.x)end;reflected=true end
            if p.speed> -990 then b.speed=p.speed end;velocity(b,b.speed)
            if reflected then p.duration=p.duration+1;sound(b)end
            if p.duration>=p.limit then clear(b,op);return 1 end
        end
    elseif op==0x800000 then
        local p=b.patterns[8];if p.timer.current>=p.duration then clear(b,op);return 1 end
        local target=V.normalize(f(aim(b)+p.angle));local d=target-b.angle;local pi,tau=f(math.pi),f(2*math.pi)
        if d>pi then d=target-(b.angle+tau)elseif -d>pi then d=target-(b.angle-tau)end
        b.angle=V.normalize(f(b.angle+f(f(d)*p.speed*scale)));velocity(b,b.speed);tick(p.timer,scale)
    elseif op==0x2000000 then
        local p=b.patterns[9]
        if p.timer.current>=p.duration then clear(b,op);b.speed,b.x,b.y,b.z=p.speed,p.x,p.y,p.z;velocity(b,b.speed);b.vz=0;return 1 end
        local q=T.step(p.tween,scale);b.vx,b.vy=f(q[1]-b.x),f(q[2]-b.y)
        if math.abs(b.vx)>f(.0001)or math.abs(b.vy)>f(.0001)then b.angle=f(math.atan2(b.vy,b.vx))end;b.vz=0;tick(p.timer,scale)
    elseif op==0x8000000 then
        local p=b.patterns[10];if p.timer.current>=p.duration then clear(b,0xa);return 1 end
        local x,y=b.x,b.y;b.x,b.y,b.z=f(b.x+f(p.x*scale)),f(b.y+f(p.y*scale)),f(b.z+f(p.z*scale));Affix.move(12,b,x,y,(b.collision_size or 0)*(b.collision_round and 1 or .5),false,true);set(p.timer,-1,true)
    elseif op==0x400 then
        local p=b.patterns[12];decrease(p.timer,scale)
        if p.duration~=0 then
            local width,height=assert(b.host.sprite_size,'TH12出屏轨迹控制缺少原始精灵尺寸')(b)
            if b.x+width*.5<=-192 or b.x-width*.5>=192 or b.y+height*.5<=0 or b.y-height*.5>=448 then
                -- 40C4D1以单位方向和扩展矩形四角的夹角判断是否仍会进入场内。
                local dx,dy=math.cos(b.angle),math.sin(b.angle);local near,far=0,math.huge
                for _,axis in ipairs({{b.x,dx,-192-width*.5,192+width*.5},{b.y,dy,-height*.5,448+height*.5}})do
                    if axis[2]==0 then if axis[1]<axis[3]or axis[1]>axis[4]then near,far=1,0 end
                    else local a,d=(axis[3]-axis[1])/axis[2],(axis[4]-axis[1])/axis[2];if a>d then a,d=d,a end;near,far=math.max(near,a),math.min(far,d)end
                end
                if far<=near then clear(b,op);return 1 end
            end
        end
        if p.timer.current<=0 then clear(b,op);return 1 end
    elseif op==0x1000 then local p=b.patterns[5];if p.timer.current<=0 then clear(b,op);return 1 end;decrease(p.timer,scale)
    else error('TH12子弹运动分支未接入：'..op)end
    return 0
end
local order={1,4,0x20000000,8,0x10,0x40,0x20,0x100,0x800000,0x2000000,0x8000000,0x400,0x1000}
function M.update(b,scale)
    local complete=0
    for _,op in ipairs(order)do if flag(b,op)then complete=complete+M.component(b,op,scale)end end
    return complete
end
function M.wrap(b,scale,width,height)
    local function outside()return b.x+width*.5<=-192 or b.x-width*.5>=192 or b.y+height*.5<=0 or b.y-height*.5>=448 end
    for _,op in ipairs({0x20000,0x40000})do if flag(b,op)and outside()then
        local t=b.patterns[op==0x20000 and 6 or 7].timer
        if op==0x20000 then
            if b.x< -192 then b.x=f(width+384+b.x);decrease(t,scale);sound(b)elseif b.x>192 then b.x=f(b.x-(width+384));decrease(t,scale);sound(b)end
        else
            if b.y<0 then b.y=f(height+448+b.y);decrease(t,scale);sound(b)elseif b.y>448 then b.y=f(b.y-(height+448));decrease(t,scale);sound(b)end
        end
        if t.current<=0 then clear(b,op)end
    end end
end
return M
