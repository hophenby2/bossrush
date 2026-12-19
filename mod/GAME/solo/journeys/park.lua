-- 绮游。吊舱、车厢、气球都是可消除的母弹，轨道和支架只作提示。
return function(E)
local shot,aimed,fan,ring=E.shot,E.aimed,E.fan,E.ring
local bend,suspend,side,cs,sn=E.bend,E.suspend,E.side,E.cs,E.sn
local A={}
local palette={4,14,8,12,10}
local function color(i) return palette[i%5+1] end

function A.tickets(s,t)
    local p=t%168
    if p<=112 and p%8==0 then
        local a=-90+31*sn(p*3)
        for j=-6,6 do
            if (j+p/8)%5~=0 then
                local b=shot(s,'grain_b',color(p/8),s.x,s.y,2.15+.34*cs(29*j+p),a+13*j)
                bend(b,side(p/8)*.43,65)
            end
        end
    end
    if p==61 or p==129 then aimed(s,'star_small',12,9,12,2.66) end
end

-- 一圈 240 帧，十座吊舱依次经过最低点。上半圈撒彩屑，经过底部时抛出星扇。
local function wheel(s,b,n)
    local a=b.start+b.sign*1.5*n
    b.x,b.y=99*cs(a),96+99*sn(a)
    if n%15==0 and b.y>100 then
        local c=shot(s,'ball_small',b.color,b.x,b.y,1.42,a+b.sign*90)
        c.gravity=.022
    end
    if (a+90)%360==0 then
        fan(s,'star_small',b.color,b.x,b.y,2.15,-90+b.sign*19,9,14)
    end
end
local function ferris(s,d)
    s.gondolas={}
    for i=0,9 do
        local a=-90+36*i
        local b=shot(s,'ball_big',color(i),99*cs(a),96+99*sn(a),0,0)
        b.start,b.sign,b.track,b.life=a,d,wheel,241
        s.gondolas[i+1]=b
    end
end
function A.ferris(s,t)
    if t%288==0 then ferris(s,side(math.floor(t/288))) end
    if t%48==20 then aimed(s,'grain_a',16,11,12,2.48) end
end

-- 弹簧床受压十二帧后回弹，反弹顶点分成一簇彩纸。
local function spring(s,b,n)
    if n<=42 then
        b.y=186-130*(n/42)^2
    elseif n<=54 then
        b.y=56-19*sn((n-42)*15)
    else
        local u=n-54
        b.y=56+4.8*u-.063*u*u
    end
    if n==48 then fan(s,'ball_small',16,b.x,b.y,2.14,-90,7,13) end
    if n==92 then
        ring(s,b.x,b.y,'grain_b',b.color,16,n+b.x,2.32)
        b.dead=true
    end
end
function A.trampoline(s,t)
    local p=t%216
    if p<=144 and p%24==0 then
        local x=136*sn(t*2.5-90)
        local b=shot(s,'ball_big',color(p/24),x,186,0,-90)
        b.track,b.trampoline=spring,true
    end
    if p==94 or p==175 then aimed(s,'star_small',14,9,13,2.72) end
end

-- 木马绕椭圆公转并沿立柱升降，经过前排时交替留下两束飘带。
local function horse(s,b,n)
    local a=b.start+n*1.8*b.sign
    b.x,b.base=142*cs(a),104+42*sn(a)
    b.y=b.base+22*sn(5.4*n+3*b.start)
    if n%10==0 and b.base<102 then
        for q=-1,1,2 do
            local c=shot(s,'grain_a',b.color,b.x,b.y,2.18,-90+q*24+36*cs(a))
            bend(c,-q*.46,78)
        end
    end
end
function A.carousel(s,t)
    local p=t%252
    if p==0 then
        s.horses={}
        for j=0,7 do
            local a=45*j
            local b=shot(s,'star_big',color(j),142*cs(a),104+42*sn(a)+22*sn(3*a),0,0)
            b.track,b.base,b.life=horse,104+42*sn(a),201
            b.sign,b.start=side(math.floor(t/252)),a
            s.horses[j+1]=b
        end
    end
    if p%63==38 then aimed(s,'ball_mid',16,11,12,2.59) end
end

-- 套圈向前翻滚，落下时按所在半圈分两拍松脱。
local function tumble(_,b,n)
    local f=n/84
    local a=b.theta+b.sign*n*1.3
    b.x=b.sign*(139-96*f)+49*cs(a)
    b.y=88+69*sn(180*f)+49*sn(a)*cs(240*f)
    if n==b.open then
        b.track,b.v,b.a,b.gravity=nil,1.84,-90+66*cs(a),.009
    end
end
local function hoop(s,d,hue)
    for j=0,23 do
        local a=j*15
        local b=shot(s,'ball_mid_c',hue,139*d+49*cs(a),88+49*sn(a),0,0)
        b.theta,b.sign,b.open,b.track=a,d,j<12 and 78 or 96,tumble
    end
end
function A.hoops(s,t)
    local p=t%192
    if p%48==0 then hoop(s,side(p/48),color(math.floor(t/48))) end
    if p%64==30 then aimed(s,'grain_b',12,11,13,2.59) end
end

-- 轨道与车厢共用坐标。直坡末端切线与竖直回环的底部相接。
local function track(n,d)
    if n<60 then return (n-60)*3.1*d,47+111*(1-n/60)^2 end
    if n<=180 then
        local a=(n-60)*3
        return 74*d*sn(a),121-74*cs(a)
    end
    return (n-180)*3.1*d,47+111*((n-180)/60)^2
end
local function ride(s,b,n)
    b.x,b.y=track(n,b.sign)
    if n%9==0 then
        local c=shot(s,'grain_b',b.color,b.x,b.y,0,-90)
        suspend(c,1,37+4*b.car,2.26,-90+38*sn(n*3)+b.sign*(b.car-2)*11)
    end
    if n==120 then fan(s,'star_small',b.color,b.x,b.y,2.43,-90,11,14) end
end
local function coaster(s,p,d)
    if p>=0 and p<=36 and p%9==0 then
        local i=p/9
        if i==0 then s.cars={};s.railPoint=track end
        local x,y=track(0,d)
        local b=shot(s,'ball_big',color(i),x,y,0,0)
        b.car,b.sign,b.track,b.life=i,d,ride,241
        s.cars[i+1]=b
    end
end
function A.coaster(s,t)
    local p=t%306
    coaster(s,p,side(math.floor(t/306)))
    if p%51==23 then aimed(s,'arrow_small',16,11,12,2.63) end
end

-- 两车先到中心相撞再分开；若对车提前消失，存活者直行穿过中线。
local function car(s,b,n)
    b.x=b.x-3.4*b.sign
    if n==48 then
        local other=s.bumper[-b.sign]
        if not other.dead then
            if b.sign==1 then ring(s,0,b.y,'star_small',12,28,b.y,2.3) end
            b.track,b.v,b.a=nil,2.61,-90+b.sign*51
        end
    end
    if n%6==0 then
        local c=shot(s,'ball_small',b.color,b.x,b.y,0,-90)
        suspend(c,1,31,2.19,-90+32*b.sign*sn(4*n))
    end
end
function A.bumper(s,t)
    local p=t%216
    if p%72==0 then
        s.bumper={}
        for d=-1,1,2 do
            local b=shot(s,'ball_big',d==1 and 4 or 8,d*163.2,66+42*cs(2.5*t),0,0)
            b.sign,b.track=d,car
            s.bumper[d]=b
        end
    end
    if p%54==33 then aimed(s,'grain_b',16,9,13,2.71) end
end

local function drop(_,b,n)
    if n<=64 then b.y=45+119*sn(90*n/64) end
    if n==b.start then
        b.track,b.v,b.a,b.gravity=nil,1.15,-90+b.tilt,.026
    end
end
function A.dropTower(s,t)
    local p=t%300
    if p==0 then
        local d=side(math.floor(t/300))
        s.towers={}
        for j=-3,3 do
            s.towers[j]={}
            for i=-2,2 do
                local b=shot(s,'ball_mid_c',color(j),j*51+i*9,45,0,-90)
                b.start,b.tilt,b.track=180+8*(3+j*d),i*17,drop
                s.towers[j][i+3]=b
            end
        end
    end
    if p<180 and p%60==0 then ring(s,s.x,s.y,'star_small',12,30,18*p/60,2.26) end
    if p%50==32 then aimed(s,'grain_a',16,9,13,2.76) end
end

-- 七颗抛球在两手间轮换。到最高点时抛出小星，接球后重新起抛。
local function toss(s,b,n)
    local k=n%112
    local d=b.sign*side(math.floor(n/112))
    local f=k/112
    b.x,b.y=d*(2*f-1)*119,48+560*f*(1-f)
    if k==56 then
        for j=-5,5 do
            local c=shot(s,'star_small',b.color,b.x,b.y,2.22,-90+j*14+12*d)
            bend(c,-d*.42,74)
        end
    elseif k==0 then
        ring(s,b.x,b.y,'ball_small',b.color,14,n,2.04)
    end
end
function A.juggle(s,t)
    local p=t%324
    if p<=96 and p%16==0 then
        local d=side(p/16)
        local b=shot(s,'ball_big',color(p/16),-119*d,48,0,0)
        b.sign,b.track,b.life=d,toss,224
    end
    if p==85 or p==194 then hoop(s,p==85 and 1 or -1,14) end
    if p%54==28 then aimed(s,'grain_a',16,9,12,2.59) end
end
function A.closing(s,t)
    local p=t%360
    local d=side(math.floor(t/360))
    if p==0 then ferris(s,d) end
    if p%60==25 then aimed(s,'grain_b',16,11,12,2.54) end
    if t>=720 then coaster(s,p-55,d) end
    if t>=1440 and (p==193 or p==269) then hoop(s,p==193 and d or -d,14) end
end
return A,function(t,w) return w*sn(1.05*t),102+14*cs(2.1*t)+7*sn(3.15*t) end
end
