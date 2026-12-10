local Affix=dofile('mod/GAME/original/rogue_affix_bridge.lua')
-- TH16 Bullet::run_ex及step_ex_00..21；本作位掩码、参数哨兵及变换状态独立。
local ffi,bit=require('ffi'),require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local I=dofile('mod/GAME/original/16/interpolation.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local f=V.f32
local pi=f(math.pi)
local State=ffi.typeof([[struct{
 struct{int32_t previous,current;float fraction;uint32_t speed_index,control;}timer;
 float floats[5];struct{float x,y,z;}vector;int32_t ints[5];
}]])
assert(ffi.sizeof(State)==0x48 and ffi.offsetof(State,'vector')==0x28)
local States=ffi.typeof('$[14]',State)
local M={State=State}
local function clear(b,op)b.ex_flags=bit.band(b.ex_flags,bit.bnot(op))end
local function polar(p,angle,speed)p.x,p.y=f(math.cos(angle)*speed),f(math.sin(angle)*speed)end
local function velocity(b,speed)b.vx,b.vy=f(math.cos(b.angle)*speed),f(math.sin(b.angle)*speed)end
local function aim(b,position)return assert(b.host.aim,'TH16子弹自机方向未提供')(position or b)end
local function sound(b)if b.bounce_sound>=0 then assert(b.host.sound)(b.bounce_sound,b)end end
local function angle(b,n,offset)
    if n<= -999990 then return b.angle end
    return V.normalize(n>=999990 and f(aim(b)+(offset or 0))or n)
end
function M.new(p,host)
    return{x=f(p.x),y=f(p.y),z=f(p.z),vx=f(p.vx),vy=f(p.vy),vz=f(p.vz or 0),speed=f(p.speed),angle=f(p.angle),
        ex_flags=0,patterns=ffi.new(States),ex_move_i=I.new(3),scale_i=I.new(1),scale=1,flags=0,
        bounce_sound=assert(p.sound),host=assert(host),command_index=0,invuln=0}
end
function M.apply(b,c)
    local op=tonumber(c.type);local r,s,m,n=tonumber(c.r),tonumber(c.s),tonumber(c.m),tonumber(c.n)
    local a,d,e,h=tonumber(c.a),tonumber(c.b),tonumber(c.c),tonumber(c.d)
    local states=b.patterns
    if op==1 then b.ex_flags=bit.bor(b.ex_flags,op);T.set(states[0].timer,0);states[0].vector.z=0
    elseif op==4 or op==0x200000 then
        local p=states[op==4 and 1 or 10];b.ex_flags=bit.bor(b.ex_flags,op)
        p.floats[0]=op==4 and r or f(f(r-b.speed)/a);p.floats[1]=angle(b,s,m);T.set(p.timer,0);p.ints[0]=a
        polar(p.vector,p.floats[1],p.floats[0]);if b.command_index~=0 then sound(b)end
    elseif op==8 then
        local p=states[2];b.ex_flags=bit.bor(b.ex_flags,op);p.floats[0],p.floats[1],p.ints[0]=r,s,a
        T.set(p.timer,0);if b.command_index~=0 then sound(b)end
    elseif op==16 then
        local p=states[3];b.ex_flags=bit.bor(b.ex_flags,op);p.floats[0]=s> -999990 and s or b.speed
        local resolved=r>=9999990 and V.normalize(states[12].floats[1])or angle(b,r,m)
        if e==0 or e==1 or e==4 then p.floats[1]=resolved
        elseif e==2 then p.floats[1]=V.normalize(f(aim(b,{x=states[12].floats[2],y=states[12].floats[3],z=states[12].floats[4]})+resolved))
        elseif e==3 then p.floats[1]=V.normalize(f(states[12].floats[1]+resolved))
        elseif e==5 or e==6 then p.floats[1]=f(R.signed(assert(b.host.random))*r)
        elseif e==7 then
            p.floats[1]=r<= -999990 and b.angle or V.normalize(r>=990 and aim(b)or r)
            p.floats[0]=f(b.speed+f(R.signed(assert(b.host.random))*s))
        end
        T.set(p.timer,0);p.ints[0],p.ints[1],p.ints[2],p.ints[3],p.ints[4]=a,d,0,e,h
    elseif op==64 then
        local p=states[4];b.ex_flags=bit.bor(b.ex_flags,op);p.floats[0]=r
        p.floats[2],p.floats[3]=bit.band(d,0x20)~=0 and s or 384,bit.band(d,0x20)~=0 and m or 448
        p.ints[1],p.ints[0],p.ints[3]=a,0,d
    elseif op==128 then b.invuln=a
    elseif op==256 then local p=states[11];b.ex_flags=bit.bor(b.ex_flags,op);T.set(p.timer,a);p.ints[0]=d
    elseif op==4096 then local p=states[6];b.ex_flags=bit.bor(b.ex_flags,op);p.ints[1],p.ints[0],p.ints[2]=a,0,d
    elseif op==0x80000 then
        local p=states[9];b.ex_flags=bit.bor(b.ex_flags,op);polar(p.vector,r,s);p.vector.z=0
        p.floats[1],p.floats[0],p.ints[0]=r,s,a;T.set(p.timer,0)
    elseif op==0x40000 then
        if r>=990 then b.angle=V.normalize(V.normalize(f(aim(b)+f(r-999))))elseif r>=-990 then b.angle=V.normalize(r)end
        if s>=-990 then b.speed=s end;velocity(b,b.speed)
    elseif op==0x20000 then
        local p=states[8];b.ex_flags=bit.bor(b.ex_flags,op);p.vector.x,p.vector.y=r,s
        if bit.band(d,0x100)~=0 then p.vector.x,p.vector.y,p.vector.z=f(p.vector.x+b.x),f(p.vector.y+b.y),f(p.vector.z+b.z)end
        p.floats[0],p.vector.z,p.ints[0],p.ints[1]=b.speed,0,a,bit.band(d,255);T.reset(p.timer)
        I.start(b.ex_move_i,a,bit.band(d,255),{b.x,b.y,b.z},{tonumber(p.vector.x),tonumber(p.vector.y),0})
    elseif op==0x400000 then
        b.ex_flags=bit.bor(b.ex_flags,op);I.start(b.scale_i,a,d,{r},{s});b.flags=bit.bor(b.flags,64)
    elseif op==0x800000 then
        local p=states[12];p.floats[2],p.floats[3],p.floats[4],p.floats[1],p.floats[0]=b.x,b.y,b.z,b.angle,b.speed
    elseif op==0x4000000 or op==0x80000000 then
        if a>0 then b.ex_flags=bit.bor(b.ex_flags,op);T.set(states[op==0x4000000 and 13 or 5].timer,a)end
    else return false end
    return true
end
local function outside(b,w,h)
    return f(b.x+f(w*.5))<=-192 or f(b.x-f(w*.5))>=192 or f(b.y+f(h*.5))<=0 or f(b.y-f(h*.5))>=448
end
function M.component(b,op,scale)
    scale=f(scale);local states=b.patterns
    if op==1 then
        local p=states[0];if p.timer.current>16 then b.ex_flags=bit.bxor(b.ex_flags,1);return 1 end
        velocity(b,f(f(5-f(f(p.timer.fraction*5)/16))+b.speed));T.tick(p.timer,scale)
    elseif op==4 or op==0x200000 then
        local p=states[op==4 and 1 or 10];if p.timer.current>=p.ints[0]then clear(b,op);return 1 end
        b.speed=f(b.speed+f(p.floats[0]*scale));b.vx,b.vy,b.vz=f(b.vx+f(p.vector.x*scale)),f(b.vy+f(p.vector.y*scale)),f(b.vz+f(p.vector.z*scale))
        if math.abs(b.vx)>f(.0001)or math.abs(b.vy)>f(.0001)then
            b.angle=V.normalize(f(math.atan2(b.vy,b.vx)))
            if op==4 then b.speed=f(math.sqrt(f(f(b.vx*b.vx)+f(b.vy*b.vy))))end
        end
        T.tick(p.timer,scale)
    elseif op==8 then
        local p=states[2];if p.timer.current>=p.ints[0]then clear(b,op);return 1 end
        b.angle=V.normalize(V.normalize(f(b.angle+f(p.floats[1]*scale))))
        b.speed=f(b.speed+f(p.floats[0]*scale));velocity(b,b.speed);T.tick(p.timer,scale)
    elseif op==16 then
        local p=states[3];local speed
        if p.timer.current>=p.ints[0]then
            sound(b);p.ints[2]=p.ints[2]+1;local method=p.ints[3]
            if method==0 or method==5 then b.angle=V.normalize(f(b.angle+p.floats[1]))
            elseif method==1 or method==6 then b.angle=V.normalize(f(aim(b)+p.floats[1]))
            elseif method==2 or method==3 or method==4 then b.angle=V.normalize(p.floats[1])end
            speed=tonumber(p.floats[0]);b.speed=speed;T.reset(p.timer)
            if p.ints[2]>=p.ints[1]then velocity(b,speed);clear(b,op);return 1 end
        else speed=f(b.speed-f(f(p.timer.fraction*b.speed)/p.ints[0]))end
        velocity(b,speed);T.tick(p.timer,scale)
    elseif op==64 then
        local p=states[4];local override=assert(b.host.bounce_size)();local w,h
        if override[1]>0 then w,h=override[1],override[2]else w,h=tonumber(p.floats[2]),tonumber(p.floats[3])end
        if f(b.x+0)<=f(w*-.5)or f(b.x-0)>=f(w*.5)or f(b.y+0)<=f(224-f(h*.5))or f(b.y-0)>=f(f(h*.5)+224)then
            local bounced=false;local mask=p.ints[3];local passive=bit.band(mask,16)~=0
            -- 各墙独立检查，宽高覆盖也各自判断；不能把它合成一次矩形反射。
            local bw=override[1]>0 and override[1]or tonumber(p.floats[2]);local bh=override[2]>0 and override[2]or tonumber(p.floats[3])
            if bit.band(mask,1)~=0 and b.y<f(224-f(bh*.5))then if not passive then b.angle=V.normalize(-b.angle);b.y=f(f(448-bh)-b.y)end;bounced=true end
            if bit.band(mask,2)~=0 and b.y>=f(f(bh*.5)+224)then if not passive then b.angle=V.normalize(-b.angle);b.y=f(f(bh+448)-b.y)end;bounced=true end
            if bit.band(mask,8)~=0 and b.x>=f(bw*.5)then if not passive then b.angle=V.normalize(V.normalize(V.normalize(f(-b.angle-pi))));b.x=f(bw-b.x)end;bounced=true end
            if bit.band(mask,4)~=0 and b.x<f(bw*-.5)then if not passive then b.angle=V.normalize(V.normalize(V.normalize(f(-b.angle-pi))));b.x=f(-bw-b.x)end;bounced=true end
            if p.floats[0]>-990 then b.speed=tonumber(p.floats[0])end;velocity(b,b.speed)
            if bounced then p.ints[0]=p.ints[0]+1;sound(b)end
            if p.ints[0]>=p.ints[1]then clear(b,op);return 1 end
        end
    elseif op==0x20000 then
        local p=states[8]
        if p.timer.current>=p.ints[0]then
            b.x,b.y,b.z,b.speed=tonumber(p.vector.x),tonumber(p.vector.y),tonumber(p.vector.z),tonumber(p.floats[0])
            clear(b,op);velocity(b,b.speed);b.vz=0;return 1
        end
        if p.timer.current==0 then b.ex_move_i.initial={b.x,b.y,b.z}end
        local value=I.step(b.ex_move_i,scale);b.vx,b.vy,b.vz=f(value[1]-b.x),f(value[2]-b.y),f(value[3]-b.z)
        if math.abs(b.vx)>f(.0001)or math.abs(b.vy)>f(.0001)then b.angle=V.normalize(f(math.atan2(b.vy,b.vx)))end
        b.vz=0;T.tick(p.timer,scale)
    elseif op==0x80000 then
        local p=states[9];if p.timer.current>=p.ints[0]then b.ex_flags=bit.band(b.ex_flags,bit.tobit(0xfffffff6));return 1 end
        local x,y=b.x,b.y;b.x,b.y,b.z=f(b.x+f(p.vector.x*scale)),f(b.y+f(p.vector.y*scale)),f(b.z+f(p.vector.z*scale));Affix.move(16,b,x,y,(b.hitbox_diameter or 0)*.5,false,true);T.reset(p.timer)
    elseif op==4096 then
        local p=states[6];local w,h=assert(b.host.sprite_size)(b)
        if outside(b,w,h)then
            local mask=p.ints[2]
            if bit.band(mask,1)~=0 and b.y<0 then b.y=f(f(h+448)+b.y)
            elseif bit.band(mask,2)~=0 and b.y>448 then b.y=f(b.y-f(h+448))
            elseif bit.band(mask,4)~=0 and b.x< -192 then b.x=f(f(w+384)+b.x)
            elseif bit.band(mask,8)~=0 and b.x>192 then b.x=f(b.x-f(w+384))else return 0 end
            p.ints[0]=p.ints[0]+1;sound(b);if p.ints[0]>=p.ints[1]then b.ex_flags=bit.bxor(b.ex_flags,op);return 1 end
        end
    elseif op==256 then
        local p=states[11];T.decrement(p.timer,scale)
        if p.ints[0]~=0 then
            local w,h=assert(b.host.sprite_size)(b)
            if outside(b,w,h)then
                local dx,dy=f(math.cos(b.angle)),f(math.sin(b.angle));local left,right=-999,-999
                local xs={f(f(f(-384-w)*.5)-b.x),f(f(f(w+384)*.5)-b.x)}
                local ys={f(f(224-f(f(h+448)*.5))-b.y),f(f(f(f(h+448)*.5)+224)-b.y)}
                for _,x in ipairs(xs)do for _,y in ipairs(ys)do
                    local length=f(math.sqrt(f(f(x*x)+f(y*y))));local nx,ny=0,0
                    if length~=0 then nx,ny=f(x/length),f(y/length)end
                    local cross=f(f(dx*ny)-f(dy*nx));local dot=f(f(dy*ny)+f(dx*nx))
                    if cross<=0 and dot>left and dot>=0 then left=dot end
                    if cross>=0 and dot>right and dot>=0 then right=dot end
                end end
                if left< -998 or right< -998 then b.ex_flags=bit.bxor(b.ex_flags,op);return 1 end
            end
        end
        if p.timer.current<=0 then b.ex_flags=bit.bxor(b.ex_flags,op);return 1 end
    elseif op==0x80000000 or op==0x4000000 then
        local p=states[op==0x80000000 and 5 or 13]
        if p.timer.current<=0 then
            if op==0x4000000 then b.flags=bit.band(b.flags,bit.bnot(512))end
            b.ex_flags=bit.bxor(b.ex_flags,op);return 1
        end
        if op==0x4000000 then b.flags=bit.bor(b.flags,512)end;T.decrement(p.timer,scale)
    else error('TH16子弹运动分支未接入：'..op)end
    return 0
end
local order={1,4,0x200000,8,16,64,0x20000,0x80000,256,0x80000000,0x4000000}
function M.update(b,scale)
    local done=0;for _,op in ipairs(order)do if bit.band(b.ex_flags,op)~=0 then done=done+M.component(b,op,scale)end end
    return done
end
return M
