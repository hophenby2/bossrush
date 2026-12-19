-- 第一管。函数名旁为 Xbox 360 reco_normal.xex 中初始化与逐帧回调的地址低位。
return function(M,fire)
local U,dx,dy=M.unit,M.dx,M.dy
local floor,min,max=math.floor,math.min,math.max
local function emitPair(s,x,y,a)
    fire(s,19,x,y,s.fanSpeed,a,7,26)
    fire(s,18,x,y,s.fanSpeed-10,a,6,26)
end
local G={}

-- 20cde0 / 20c438。两翼的连射、交错狙击和中央弹扇各有自己的时钟。
G[1]=function(s)
    local wing,side,step,limit=96,M.random(s,2),0,5
    local burst,remaining,ways,cycle=0,0,7,1
    local delay,pair,base,lock=16,1,256,256
    return function()
        local lx,ly=s:port(0x274c)
        local rx,ry=s:port(0x2754)
        wing=wing-1
        if wing<0 then
            wing=76
            local index=step%4
            local left=index%2~=side
            local x,y=rx,ry
            if left then x,y=lx,ly end
            if index<2 then x,y=x+(left and 24 or -24)*U,y-14*U end
            local a=s:aim(x,y)
            fire(s,61,x,y,-34,a,7,12,0,4,2)
            fire(s,61,x,y,-42,a,6,18,0,4,2)
            step=step+1
            if step>limit then
                step,limit,wing,side=0,limit+2,128,M.random(s,2)
                burst,remaining=32,9
                s:raise()
            end
        end
        if burst>0 then
            burst=burst-1
            if burst==0 then
                local x,y=s.x,s.y+52*U
                if remaining==9 then lock=s:aim(x,y) end
                fire(s,58,x,y,-5-remaining,lock,ways,14)
                ways,remaining=min(ways+1,21),remaining-1
                if remaining<0 then
                    cycle=cycle-1
                    if cycle<0 then return true end
                    ways=8
                    s.lowerAt=s.t+31
                else burst=6 end
            end
        end
        delay=delay-1
        if delay<0 then
            for j=-1,1 do
                fire(s,15,rx+j*24*U,ry+j*14*U,-33,base-32-8*j,7,36)
                fire(s,15,lx-j*24*U,ly+j*14*U,-33,base+32+8*j,7,36)
            end
            pair=pair-1
            delay=3
            if pair<0 then
                base=M.turn(s:aim(s.x,s.y),base,2)
                pair,delay=1,16
            end
        end
    end
end

-- 20cc98 / 20bed0
G[2]=function(s)
    local length=120+M.random(s,5)
    local a=M.random(s,512)
    local direction=M.random(s,2)==0 and -5 or 5
    local delay,v,remaining=64,-23,length
    local chasing,fanDelay,span,round=false,96,72,0
    local ticks,la,ra=span
    s.fanSpeed=-5
    return function()
        local lx,ly=s:port(0x275c)
        local rx,ry=s:port(0x2764)
        delay=delay-1
        if delay<0 then
            delay=chasing and 3 or 1
            if remaining%2==1 then
                fire(s,20,lx,ly,v,-a,12,42)
                fire(s,20,rx,ry,v,a,12,42)
            else
                fire(s,45,lx,ly,v-9,-a-21,12,42,1)
                fire(s,45,rx,ry,v-9,a+21,12,42,1)
            end
            remaining=remaining-1
            if chasing then
                a=a+(direction>0 and 1 or -1)
            else
                a=a+direction
                if remaining<0 then
                    length=min(240,length+30)
                    v,chasing,delay=v+1,true,1
                    direction=-direction
                end
            end
        end
        if not chasing then return end
        fanDelay=fanDelay-1
        if fanDelay<0 then
            fanDelay=1
            local l,r=s:aim(lx,ly),s:aim(rx,ry)
            if ticks==span then la,ra=l,r
            else la,ra=M.turn(l,la,1),M.turn(r,ra,1) end
            emitPair(s,lx,ly,la)
            emitPair(s,rx,ry,ra)
            s.fanSpeed=min(20,s.fanSpeed+2)
            ticks=ticks-1
            if ticks<0 then
                if round==1 then return true end
                round,chasing,fanDelay=1,false,80
                span,ticks,remaining=span+8,span+8,length
                s.fanSpeed=5
            end
        end
    end
end

-- 20cb98 / 20b6d8。第三组的两种起点分别落在两个不同的椭圆上。
G[3]=function(s)
    local delay,gap,rest,series,round=64,32,24,2,14
    local v,count,spread,arc,spacing=47,7,21,13,16
    local parity,reverse,mode=M.random(s,2),1,1
    return function()
        delay=delay-1
        if delay>=0 then return end
        delay=gap
        local x,y=s:port(0x276c)
        y=y+24*U
        local a=s:aim(x,y)
        a=s:aim(x+dx(a)*768,y+dy(a)*576+24*U)
        parity=1-parity
        local n=count+parity
        local k=n%2==1 and 58 or 18
        if mode~=0 then
            a=a-floor((n-1)*spread/2)
            for i=1,n do
                fire(s,k,x+dx(a)*768,y+dy(a)*384,v-62,a,3,80,0,1,0,4,-3)
                a=a+spread
            end
        else
            local ratio=n%2==1 and 110 or 95
            local tx=x+M.trunc((s.px-x)*ratio/100)
            local ty=y+16*U+M.trunc((s.py-y-16*U)*ratio/100)
            local phi=256-reverse*floor((n-1)*arc/2)
            for i=1,n do
                local xx,yy=x+dx(phi)*1536,y+120*U+dy(phi)*2304
                local b=M.angle(tx,ty,xx,yy)
                for j=2,0,-1 do
                    fire(s,k,xx,yy,floor(v*95/100)-62-7*j,b+reverse*floor(spacing*4*j/10),9,spacing,1)
                end
                phi=phi+reverse*arc
            end
            reverse=-reverse
        end
        series=series-1
        if series<0 then
            series,gap,rest=2,max(14,gap-2),rest-1
            delay,v,spread,arc=rest,v+3,max(12,spread-1),max(6,arc-2)
            count,parity,spacing=min(15,count+1),1-parity,min(20,spacing+1)
            round=round-1
            if round<0 then return true end
        end
        if v>53 then
            local last=mode
            mode=M.random(s,3)
            if mode==0 then delay=last==0 and floor(gap*5/2) or gap
            else delay=last==0 and gap*3 or floor(gap*120/100) end
        end
    end
end

-- 20ca58 / 20b130
G[4]=function(s)
    local sweep=M.random(s,41)+20
    local speed=M.random(s,2)==0 and 3 or -3
    local target,phi=speed,M.random(s,512)
    local delay,ticks,burst,span,round=96,10,4,4,2
    local ways,step,offset,v,la,ra=2,1,0,-10
    local wheel=16
    local function spokes(x,y,a)
        for i=1,10 do
            if a>=128 and a<=384 then
                fire(s,17,x,y-3*U,-18,a)
                fire(s,15,x-4*U,y+10*U,-15,a)
                fire(s,18,x-10*U,y+23*U,-12,a)
                fire(s,19,x-16*U,y+36*U,-9,a)
            end
            a=(a+51)%512
        end
    end
    return function()
        local lx,ly=s:port(0x2774)
        local rx,ry=s:port(0x277c)
        local done=false
        delay=delay-1
        if delay<0 then
            delay=1
            if ticks==10 then ra,la=s:aim(rx,ry)-offset,s:aim(lx,ly)+offset end
            fire(s,61,rx,ry,v,ra,ways,32)
            fire(s,61,lx,ly,v,la,ways,32)
            ra,la,v,ticks=ra+step,la-step,v+2,ticks-1
            if ticks<0 then
                ticks,step,delay,v,burst=10,-step,32,-10,burst-1
                if burst<0 then
                    round=round-1
                    if round<0 then done=true
                    else
                        delay,ways,span,burst,offset=96,ways+1,span+2,span+2,offset+4
                    end
                end
            end
        end
        wheel=wheel-1
        if wheel<0 then
            wheel=8
            spokes(lx,ly,phi-8)
            spokes(rx,ry,phi+8)
            phi=(phi+speed)%512
            speed=M.turn(target,speed,1)
            if speed>256 then speed=speed-512 end
            sweep=sweep-1
            if sweep<0 then
                sweep=M.random(s,41)+20
                target=(target<0 and 1 or -1)*(M.random(s,11)+3)
            end
        end
        return done
    end
end
return G
end
