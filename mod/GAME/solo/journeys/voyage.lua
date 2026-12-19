-- 星舵。先教玩家辨认尾流和灯塔扫线，返航时用双锚、罗盘交替封路。
return function(E)
local shot,aimed,fan,ring=E.shot,E.aimed,E.fan,E.ring
local bend,suspend,side,cs,sn=E.bend,E.suspend,E.side,E.cs,E.sn
local A={}

local function wake(s,p)
    for d=-1,1,2 do
        local x=s.x+d*(10+p*.84)
        for i=0,4 do
            local b=shot(s,'grain_a',i==0 and 16 or 8,x,s.y-p*.45,2.44-.15*i,-90+d*(9*i+11+12*sn(3*p)))
            bend(b,-d*.61,79)
        end
    end
end
function A.wake(s,t)
    local p=t%174
    if p<=96 and p%6==0 then wake(s,p) end
    if p==48 or p==104 or p==128 then aimed(s,'ball_mid_c',14,7,13,2.68) end
end

-- 风玫瑰在发射时记住指向。针尖先越过目标再回摆，长短指针相隔十八帧脱离。
local function needle(_,b,n)
    local f=math.min(n,72)/72
    local r=b.r*sn(90*math.min(1,n/39))
    local a=b.theta+b.sign*(77*(1-f)*cs(235*f))
    b.x,b.y=r*cs(a),103+r*sn(a)
    b.a=a
    if n==b.leave then
        b.track,b.v,b.a=nil,1.74+b.r*.006,a+b.sign*19
        b.gravity=.012
    end
end
local function compass(s,d)
    local heading=E.aim(s,0,103)
    for i=0,7 do
        local major=i%2==0
        for j=0,4 do
            local r=24+j*(major and 19 or 11)
            local w=({15,12,8,4,0})[j+1]
            for q=-1,1,2 do
                if j<4 or q==1 then
                    local color=i==0 and 2 or (major and 14 or 8)
                    local b=shot(s,j==4 and 'star_small' or 'grain_a',color,0,103,0,0)
                    b.theta,b.sign,b.r=heading+45*i+q*w,d*side(i),r
                    b.leave,b.track=121-8*j+(major and 0 or 18),needle
                end
            end
        end
    end
end
function A.compass(s,t)
    local p=t%246
    if p==0 then compass(s,side(math.floor(t/246))) end
    if p%41==29 then aimed(s,'grain_b',16,9,14,2.61) end
end

local function fuse(s,b,n)
    b.x=b.x-b.sign*3.02
    b.y=b.cy+.87*n-.026*n*n
    if n==b.burst then
        fan(s,'grain_b',b.color,b.x,b.y,2.24,-90-18*b.sign,13,13)
        b.dead=true
    end
end
function A.broadside(s,t)
    local p=t%216
    if p%108<=60 and p%12==0 then
        local d=side(math.floor(t/108))
        local k=p%108/12
        local b=shot(s,'ball_mid',d==1 and 6 or 14,d*184,182-19*k,0,0)
        b.sign,b.cy,b.burst,b.track=d,b.y,39+6*k,fuse
    end
    if p%72==36 then aimed(s,'ellipse',8,7,14,2.79) end
end

-- 每枚锚以吊环为轴摆动。先脱开双爪，再由下向上放出锚杆与横梁。
local function lower(_,b,n)
    local a=19*sn(n*2.4)*b.sign
    local y=189-82*sn(90*math.min(n,74)/74)
    b.x=b.cx+b.u*cs(a)-b.h*sn(a)
    b.y=y+b.u*sn(a)+b.h*cs(a)
    if n==b.leave then
        b.track,b.v,b.a=nil,2.14,-90+b.u*1.09-19*b.sign
        bend(b,b.sign*.38,62)
    end
end
local function anchor(s,d)
    local function link(u,h,delay,color,style)
        local b=shot(s,style or 'ball_mid_c',color,d*101+u,189+h,0,-90)
        b.u,b.h,b.cx,b.leave,b.sign,b.track=u,h,d*101,delay,d,lower
        return b
    end
    s.anchors=s.anchors or {}
    s.anchors[d]=link(0,0,151,14,'ball_big')
    for j=1,8 do link(0,-12*j,148-4*j,16) end
    for q=-1,1,2 do
        for j=1,3 do link(12*j*q,-24,143-j*3,14) end
        for j=1,5 do
            local a=15*j
            link(q*50*sn(a),-46-50*cs(a),113-4*j,8,j==5 and 'star_big' or 'ball_mid_c')
        end
    end
end
function A.anchors(s,t)
    local p=t%264
    if p==0 or p==66 then anchor(s,p==0 and -1 or 1) end
    if p%66==42 then aimed(s,'arrow_small',6,11,12,2.56) end
    if p==138 or p==203 then ring(s,s.x,s.y,'ball_small',14,28,p,2.07) end
end

local function flutter(_,b,n)
    b.x=b.cx+b.u*b.sign
    b.y=b.cy+b.h+9*sn(5*n-3*b.u)
    if n==75-b.u/2 then
        b.track,b.a,b.v=nil,-90+b.sign*(32-b.u)+b.h,2.29
    end
end
function A.pennants(s,t)
    local p=t%210
    if p<=140 and p%14==0 then
        local d=side(math.floor(t/210))
        local x=d*(p*1.88-138)
        local y=134+32*sn(2*p)
        for j=0,3 do
            for k=0,3-j do
                local u,h=j*12,6*(3-j)-12*k
                local b=shot(s,'ball_small',k%2==0 and 2 or 16,x+d*u,y+h+9*sn(-3*u),0,-90)
                b.cx,b.cy,b.u,b.h,b.sign,b.track=x,y,u,h,d,flutter
            end
        end
    end
    if p%70==47 then aimed(s,'ball_mid',8,9,12,2.57) end
end

-- 灯柱先照亮下一个角度，六帧后由对应的灯塔向该方向发射。
local function sweep(s,b,n)
    local a=-90-b.sign*(42+32*cs(2*n))
    -- 最后一束已经照过的方向仍会发弹，随后熄灯，不再预告空拍。
    b.light=n<=169 and a or nil
    if n%6==1 and n<=175 then
        local beam=b.nextAngle
        b.nextAngle=a
        if beam then
            for j=-1,1 do
                local c=shot(s,'grain_a',j==0 and 14 or 16,b.x,b.y,2.52+.23*j,beam+j*6)
                bend(c,b.sign*.24,78)
            end
        end
    end
end
local function lamps(s)
    s.lamps={}
    for d=-1,1,2 do
        local b=shot(s,'ball_big',14,d*164,112,0,-90)
        b.sign,b.track,b.life,b.light=d,sweep,188,-90-d*74
        s.lamps[d]=b
    end
end
function A.lighthouse(s,t)
    local p=t%240
    if p==0 then lamps(s) end
    if p%48==18 then aimed(s,'ball_mid_c',8,9,12,2.49) end
end

local function breaker(s,b,n)
    b.y=187-1.87*n
    if n==64 then
        fan(s,'grain_b',16,b.x,b.y,2.15,-90+16*b.sign,5,14)
        b.dead=true
    end
end
function A.reefs(s,t)
    local p=t%192
    if p%48==0 then
        local gap=103*sn(t*.93)
        for j=-4,4 do
            if math.abs(j*41-gap)>36 then
                local b=shot(s,'ball_mid',6,41*j,187,0,-90)
                b.sign,b.track=side(j+p/48),breaker
            end
        end
    end
    if p==70 or p==154 then aimed(s,'star_small',14,9,13,2.65) end
end

-- 六分仪的两条测线追踪左右两颗星。测线转过一度，星束转过两度。
local function navigate(s,b,n)
    local a=-90+b.sign*(38+27*sn(2*n))
    b.x,b.y=157*cs(a),206+157*sn(a)
    if n%9==0 then
        for i=-2,2 do
            local c=shot(s,'star_small',b.color,b.x,b.y,2.12,2*a+90+14*i)
            c.gravity=.014
        end
    end
end
function A.sextant(s,t)
    local p=t%252
    if p==0 then
        s.stars={}
        for d=-1,1,2 do
            local b=shot(s,'star_big',d>0 and 14 or 8,d*157*sn(38),206-157*cs(38),0,0)
            b.sign,b.track,b.life=d,navigate,181
            s.stars[d]=b
        end
    end
    if p==82 or p==129 or p==176 then
        for i=0,3 do
            local a=90*i+18+9*sn(t)
            for j=1,6 do
                local b=shot(s,'ball_small',16,s.x+13*j*cs(a),s.y+13*j*sn(a),0,a)
                suspend(b,1,55-j*5,2.21,a)
                b.gravity=.017
            end
        end
    end
    if p==205 then aimed(s,'ellipse',14,9,15,2.73) end
end

local function wind(s,b)
    local vx=b.dx+1.69*sn(s.t*1.5)*math.max(0,math.min(1,(84-b.y)/90))
    b.x,b.y=b.x+vx,b.y-b.dy
    b.a=math.deg(math.atan2(-b.dy,vx))
end
function A.monsoon(s,t)
    local p=t%240
    if p<=180 and p%12==0 then
        for i=-6,6 do
            local b=shot(s,'grain_a',p%24==0 and 8 or 16,s.x,s.y,0,-90)
            b.dx,b.dy,b.track=2.63*sn(i*10),2.63*cs(i*10),wind
        end
    end
    if p==7 or p==127 then anchor(s,p==7 and 1 or -1) end
    if p%60==45 then aimed(s,'ball_mid',14,9,14,2.76) end
end
function A.homeport(s,t)
    local p=t%360
    local d=side(math.floor(t/360))
    if p==0 then lamps(s) end
    if p>=222 and p<=318 and p%6==0 then wake(s,p-222) end
    if p%60==29 then aimed(s,'star_small',12,9,14,2.57) end
    if t>=720 and (p==44 or p==214) then anchor(s,p==44 and d or -d) end
    if t>=1440 and p==156 then compass(s,d) end
end
return A,function(t,w) return w*sn(t*.76),105+11*cs(t*1.52)+7*sn(t*2.11) end
end
