-- 第二管，两个控制器内部的支路并行推进。
return function(M,fire)
local floor,min=math.floor,math.min
local U=M.unit
local function sign(s) return M.random(s,2)==0 and 1 or -1 end

-- 209440 / 208b90
local function first(s)
    s:raise()
    local delay,gap,remaining,round,v,mode=64,32,7,6,-25,M.random(s,2)
    local wing,speed,spread,base=16,-40,160,232
    local sweep,turn,opening,delta,hold,wasDown=false,0,false,1,0,false
    local direction
    return function()
        wing=wing-1
        if wing<0 then
            wing=1
            for side=0,1 do
                local x,y=s:port(0x27a4+8*side)
                for j=0,7 do
                    local d=spread+8+(floor(spread/2)+16)*j
                    fire(s,35,x,y,speed+20,base+side*48,2,d)
                end
            end
            speed=min(6,speed+2)
            if not opening then
                if spread~=0 then
                    spread=spread-2
                    if spread<=10 then
                        sweep,turn,direction,opening,hold,delta=true,48,sign(s),true,0,1
                    end
                end
            else
                hold=hold-1
                if hold<0 then
                    hold=1
                    spread=spread+delta
                    if spread>=28 or spread<=0 then hold,delta=2,-delta end
                end
            end
            if sweep then
                turn=turn-1
                if turn<0 then
                    turn,base=3,base-direction
                    if (direction>0 and base<=176) or (direction<0 and base>=288) then turn,direction=32,-direction end
                end
            end
            if wasDown and not s.down then opening,base,spread=false,232,160 end
            wasDown=s.down
        end
        delay=delay-1
        if delay<0 then
            delay,mode=gap,(mode+1)%4
            local x,y=s.x,s.y+52*U
            local a=s:aim(x,y)
            if mode>=2 then
                fire(s,46,x,y,v-8,a+(mode==3 and -8 or 8),11,10,1)
            else
                local b=mode==1 and 246 or 266
                fire(s,51,x,y,v-10,b,11,7,1)
                fire(s,51,x,y,v-11,b,12,7,1)
            end
            if mode~=0 then
                local b=a+M.random(s,16)-8
                fire(s,18,x,y,-21,b,1,0,2)
                fire(s,18,x,y,-17,b,2,8,2)
                fire(s,18,x,y,-13,b,1,0,2)
            end
            remaining=remaining-1
            if remaining<0 then
                round=round-1
                if round<0 then return true end
                gap,v,remaining=gap-2,v+1,7
            end
        end
    end
end

-- 2092e0 / 2084b0
local function second(s)
    local function initial() return M.random(s,64)+256,M.random(s,64)+192 end
    local a,b=initial()
    local left,step=M.random(s,2)==1,sign(s)*-5
    local fan,count,cycle=64,9,9
    local delay,gap,ticks,round,pass=192,1,12,9,0
    local ways,v,aim,la,ra=11,0
    return function()
        fan=fan-1
        if fan<0 then
            fan=2
            local x,y=s:port(left and 0x27cc or 0x27d4)
            if left then a=a+step else b=b-step end
            local phi=left and a or b
            for j=1,10 do
                fire(s,51,x,y,-29,phi,1,0,1)
                fire(s,48,x,y,-29,phi,1,0,4)
                phi=phi+(left and -51 or 51)
            end
            count=count-1
            if count<0 then
                count,cycle=9,cycle-1
                if cycle<0 then
                    fan,cycle,left=80,9,not left
                    a,b=initial()
                else fan,step=4,-step end
            end
        end
        delay=delay-1
        if delay>=0 then return end
        delay=gap
        if ticks==12 then
            la=s:aim(s:port(0x2784))
            ra=s:aim(s:port(0x278c))
        end
        if round==0 then
            local x,y=s.x,s.y+52*U
            local target=s:aim(x,y)
            aim=ticks==7 and target or M.turn(target,aim,2)
            fire(s,18,x,y,v-6,aim,ways,14,3)
            fire(s,19,x,y,v,aim,ways,16,5)
            v,ways=min(v+1,80),min(15,ways+2)
        elseif ticks%3~=0 then
            local side=round%2==1 and 1 or -1
            local x,y=s:port(side==1 and 0x2784 or 0x278c)
            local dir=side==1 and la or ra
            if ticks%3==1 then
                fire(s,19,x-5*U*side,y-8*U,6*pass-25,dir,3,16,2,3,52)
            else
                fire(s,18,x+6*U*side,y-22*U,6*pass-30,dir,3,16,0,3,52)
            end
        end
        ticks=ticks-1
        if ticks<0 then
            round=round-1
            if round<0 then
                if pass==1 then return true end
                s:lower()
                pass,round,delay,gap,ticks,ways=1,19,1,1,12,13
            elseif round==0 then
                s:raise()
                gap,delay,ticks=5,88-12*pass,7
            else gap,delay,ticks=1,1-round,12 end
        end
    end
end
return {first,second}
end
