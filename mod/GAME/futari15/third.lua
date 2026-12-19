-- 第三管的末段不主动结束，交由血量与关底计时控制。
return function(M,fire)
local U,dx,dy=M.unit,M.dx,M.dy
local min,max=math.min,math.max
local function sign(s) return M.random(s,2)==0 and 1 or -1 end

-- 205e50 / 205a10
local function first(s)
    s:raise()
    local delay,span,ticks,rest,series,round=48,34,34,9,1,1
    local ways,spread,step,base=14,15,7*sign(s)
    local counter,n,dir,w,d,a=48,11,sign(s),16,13
    return function()
        counter=counter-1
        if counter<0 then
            counter=4
            local x,y=s:port(0x27d4)
            y=y+24*U
            if n==11 then a=s:aim(x,y)
            elseif n>=7 then a=a+dir
            else a=a-dir end
            fire(s,15,x,y,(-8-n)*2,a,w,d,1)
            n=n-1
            if n<0 then
                w,d=min(21,w+1),max(8,d-1)
                if round<0 then return true end
                n,counter,dir=11,48,-dir
            end
        end
        if round<0 then return end
        delay=delay-1
        if delay<0 then
            delay=5
            local x,y=s:port(0x27cc)
            if ticks==span then base=s:aim(x,y)-M.trunc(ticks*step/2) end
            fire(s,45,x,y,-32,base+ticks*step,ways,spread)
            ticks=ticks-1
            if ticks<0 then
                step,delay,ticks,series=-step,rest,span,series-1
                if series<0 then
                    span,round,delay,rest=min(29,span+5),round-1,16,rest-1
                    ticks,series,ways,spread=span,1,min(19,ways+1),max(4,spread-2)
                end
            end
        end
    end
end

-- 2062e8 / 205fb0
local function second(s)
    local delay,remaining,a,step,phi,v,cycle=60,233,4,10*sign(s),0,-25,13
    s.eye=true
    return function()
        delay=delay-1
        if delay>=0 then return end
        local x,y=s:port(0x27c4)
        if remaining<0 then
            fire(s,138,x,y,10,s:aim(x,y),56,9)
            s:drift(270,8,16,4)
            s.eye=false
            return true
        end
        x,y=x+dx(phi)*128,y+dy(phi)*256
        phi=(phi+step)%512
        if remaining==0 then fire(s,35,x,y,v,256)
        else
            fire(s,35,x,y,v,a,16,32)
            fire(s,35,x,y,v,-a,16,32)
        end
        cycle=cycle-1
        if cycle<0 then cycle,v=13,min(45,v+1) end
        remaining,a=remaining-1,a+5
        delay=remaining<0 and 40 or 1
    end
end

-- 205d70 / 205758。137 号弹的分裂开关和颜色各自独立。
local function last(s)
    local delay,n,ways=176,4,5
    local counter,span,spread,v,cycle,color=69,119,128,-30,0,0
    return function()
        delay=delay-1
        if delay>=0 then return end
        local x,y=s:port(0x27bc)
        if n>=0 then
            fire(s,139,x,y,-1,s:aim(x,y),4,128,0,ways,8)
            delay,n,ways=168,n-1,min(11,ways+2)
            if n<0 then delay,s.glow,s.group=256,true,11 end
        else
            fire(s,137,x,y,v,256,8,spread,0,1,0,1,0,color,counter==0)
            delay,cycle=2,cycle-1
            if cycle<0 then cycle,color=2,(color+1)%7 end
            spread,v,counter=max(64,spread-1),min(0,v+1),counter-1
            if counter<0 then span=max(95,span-8);counter=span end
        end
    end
end
return {first,second,last}
end
