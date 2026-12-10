-- TH16 437EE0/438370：曲线节点的状态和反向步进，保留逐步单精度舍入。
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local N={}
local function vec(x,y,z)return{x=x,y=y,z=z}end
local function polar(a,r)return vec(f(math.cos(a)*r),f(math.sin(a)*r),0)end
local function add(a,b,s)return vec(f(a.x+f(b.x*s)),f(a.y+f(b.y*s)),f(a.z+f(b.z*s)))end
local function resultant(a,b)
    local x,y,z=f(a.x+b.x),f(a.y+b.y),f(a.z+b.z)
    return vec(x,y,z),f(math.sqrt(f(f(x*x)+f(y*y)))),f(math.atan2(y,x))
end
function N.state(n,time)
    local elapsed=f(time-n.start_time)
    if n.mode==0 then
        local d=vec(f(f(n.velocity.x*elapsed)*n.speed),f(f(n.velocity.y*elapsed)*n.speed),f(f(n.velocity.z*elapsed)*n.speed))
        return add(n.start_pos,d,1),n.speed,n.angle
    elseif n.mode==1 then
        if n.angle_delta< -990 then
            local k=f(f(n.speed+n.speed)+f(n.speed_delta*elapsed));local t=f(elapsed+1)
            local d=vec(f(f(f(n.velocity.x*k)*t)*.5),f(f(f(n.velocity.y*k)*t)*.5),f(f(f(n.velocity.z*k)*t)*.5))
            return add(n.start_pos,d,1),f(f(n.speed_delta*elapsed)+n.speed),n.angle
        end
        local d,speed,angle=resultant(polar(n.angle,n.speed),polar(n.angle_delta,n.speed_delta))
        return add(n.start_pos,d,elapsed),speed,angle
    elseif n.mode==2 then
        local pos=vec(n.start_pos.x,n.start_pos.y,n.start_pos.z);local angle,speed=n.angle,n.speed
        local count=elapsed<0 and math.ceil(elapsed)or math.floor(elapsed)
        assert(count<=1048576,'TH16曲线节点时间异常')
        for _=1,count do local d=polar(angle,speed);angle=V.normalize(f(angle+n.angle_delta));speed=f(speed+n.speed_delta);pos=add(pos,d,1)end
        return add(pos,polar(angle,speed),f(elapsed-f(math.floor(elapsed)))),speed,angle
    end
    error('TH16曲线节点模式未知：'..tostring(n.mode))
end
function N.back(n,pos,speed,angle,time)
    if n.mode==0 then return add(pos,vec(f(n.velocity.x*n.speed),f(n.velocity.y*n.speed),f(n.velocity.z*n.speed)),-1),n.speed,n.angle
    elseif n.mode==1 then
        if n.angle_delta< -990 then return add(pos,n.velocity,f(-f(speed-n.speed_delta))),f(n.speed-n.speed_delta),angle end
        local d,s,a=resultant(polar(angle,-speed),polar(n.angle_delta,-n.speed_delta));return add(pos,d,1),s,a
    elseif n.mode==2 then
        local whole=f(math.floor(time));local out=add(pos,polar(angle,speed),f(-f(time-whole)))
        local s=f(speed-n.speed_delta);local a=V.normalize(f(angle-n.angle_delta))
        out=add(out,polar(a,s),f(-f(f(1-time)+whole)));return out,s,a
    end
    error('TH16曲线节点模式未知：'..tostring(n.mode))
end
return N
