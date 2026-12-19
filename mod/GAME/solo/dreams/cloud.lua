return function(E)
local shot,aimed,ring=E.shot,E.aimed,E.ring
local bend,suspend,side,cs,sn=E.bend,E.suspend,E.side,E.cs,E.sn
local A={}

-- 高空卷云。相邻两道云丝的曲率相反，射线间的空隙横向移动。
function A.cirrus(s,t)
    local p=t%168
    if p<108 and p%9==0 then
        for i=-5,5 do
            local a=-90+i*15+11*sn(2*p+i*31)
            local b=shot(s,'grain_a',i%2==0 and 8 or 16,s.x,s.y,2.13+.36*cs(29*i+2*p),a)
            bend(b,side(i)*.45,57)
        end
    end
    if p==114 or p==136 then aimed(s,'ball_mid_c',6,7,15,2.61) end
end

-- 天鲸绕过波峰，身后的两排云泡在原地停顿，再沿鲸尾方向下坠。
local function swim(s,b,n)
    local u=n*2.15
    b.x,b.y=b.sign*(190-2.12*n),94+64*sn(u)
    if n%5==0 then
        for d=-1,1,2 do
            local drop=shot(s,'ball_small',d>0 and 8 or 16,b.x,b.y,1.86,90*d)
            suspend(drop,21,53,1.9,-90+29*cs(u)*b.sign+11*d)
        end
    end
    if n==40 or n==118 then
        for j=-7,7 do
            local b1=shot(s,'grain_b',8,b.x,b.y,2.4,90+j*13)
            b1.gravity=.034
        end
    end
end
local function whale(s,d)
    local b=shot(s,'ball_big',6,190*d,94,0,-90)
    b.sign,b.track,b.life=d,swim,180
end
function A.whale(s,t)
    if t%162==0 then whale(s,side(math.floor(t/162))) end
    if t%54==25 then aimed(s,'ellipse',16,7,13,2.33) end
end

-- 各道等压线整体下沉，波峰错开，缺口横移。
local function wave(_,b,n)
    b.x=b.cx+16*(sn(n*1.4+b.phase)-sn(b.phase))
    b.y=187-2.01*n+19*sn(2.7*n+1.3*b.cx+b.phase)
end
function A.isobar(s,t)
    local p=t%192
    if p<128 and p%32==0 then
        local a=t*.94
        for j=-12,12 do
            local x=j*15
            if math.abs(x-92*sn(a))>24 then
                local b=shot(s,'ball_mid_c',p%64==0 and 6 or 8,x,187+19*sn(1.3*x+a),0,-90)
                b.cx,b.phase,b.track=x,a,wave
            end
        end
    end
    if p%64==46 then aimed(s,'grain_b',16,9,14,2.8) end
end

local function rain(s,x,d)
    for i=-5,5 do
        local b=shot(s,'grain_b',i%2==0 and 6 or 8,x+i*8,191-3*math.abs(i),0,-90)
        suspend(b,1,24+4*math.abs(i),2.38,-90+17*d)
        b.gravity=.013
    end
end
function A.rainshaft(s,t)
    local p=t%240
    if p<176 and p%16==0 then
        local d=side(math.floor(t/240))
        rain(s,d*(p*1.75-140),-d)
    end
    if p==86 or p==146 or p==206 then ring(s,s.x,s.y,'ball_small',16,28,p*.62,2.18) end
end

-- 两股上升气流从场地两边向内拱起，交汇后按抛物线回落。
function A.updraft(s,t)
    local p=t%216
    if p<=96 and p%12==0 then
        for d=-1,1,2 do
            for i=0,6 do
                local b=shot(s,'grain_a',i%2==0 and 10 or 8,d*178,13,2.16+.43*sn(3*p),90+d*(13+i*8))
                b.gravity=.027
            end
        end
    end
    if p==61 or p==131 or p==172 then aimed(s,'ball_mid',16,9,14,2.54) end
end

-- 日晕。冰粒先进入同心圆轨道，两个亮弧之间留出随环移动的窗口。
local function refraction(_,b,n)
    local a=b.theta+b.sign*n*.93
    local r=b.radius*sn(math.min(60,n)*1.5)
    b.x,b.y=b.cx+r*cs(a),b.cy+r*sn(a)
    b.a=a+b.sign*90
    if n==105 then
        b.track,b.v,b.gravity=nil,1.87,.016
    end
end
local function halo(s,d,r)
    for j=0,47 do
        if j%24<20 then
            local b=shot(s,'grain_a',d>0 and 12 or 8,s.x,s.y,0,0)
            b.theta,b.radius,b.sign=7.5*j+s.t*.4,r,d
            b.cx,b.cy,b.track=s.x,s.y,refraction
        end
    end
end
function A.halo(s,t)
    local p=t%276
    if p%69==0 then halo(s,side(p/69),p%138==0 and 89 or 59) end
    if p%46==30 then aimed(s,'grain_b',16,11,12,2.73) end
end

local function gust(_,b,n)
    local vx=b.wind*math.max(-1,math.min(1,b.y/56))
    b.x,b.y=b.x+vx,b.y-b.v
    b.a=math.deg(math.atan2(-b.v,vx))
end
function A.crosswind(s,t)
    local p=t%170
    if p<130 and p%10==0 then
        for i=-5,5 do
            local d=side(i+math.floor(t/170))
            local b=shot(s,'grain_b',d>0 and 8 or 16,26*i-d*44,196,2.45,-90)
            b.track,b.wind=gust,1.24*d
        end
    end
    if p==82 or p==146 then aimed(s,'ellipse',6,9,12,2.7) end
end

-- 五簇云峰依次膨胀，弧顶先于两肩散开。
function A.cumulus(s,t)
    local p=t%252
    if p<=168 and p%42==0 then
        local k=p/42
        local x=115*cs(90*k+t-p)
        for j=-9,9 do
            local a=90+j*10
            for d=0,1 do
                local b=shot(s,'ball_small',d==0 and 8 or 16,x,58,3.5-d*.85,a)
                suspend(b,40,57+3*math.abs(j)+16*d,1.97,-90-j*7+10*d)
            end
        end
    end
    if p%84==28 then aimed(s,'grain_a',6,11,11,2.94) end
end

function A.cyclone(s,t)
    local p=t%300
    if p<192 and p%6==0 then
        for i=0,7 do
            local d=side(i)
            local a=45*i+d*(p*1.39+19*sn(p*2))
            bend(shot(s,'grain_a',d>0 and 6 or 8,s.x,s.y,1.94+d*.24,a),-d*.41,89)
        end
    end
    if p==75 or p==195 then halo(s,side(math.floor(t/300)),83) end
    if p==200 or p==232 or p==264 then aimed(s,'ball_mid',16,9,11,2.61) end
end

function A.skylight(s,t)
    local p=t%360
    if p%180==0 then whale(s,side(p/180)) end
    if p%60==38 then aimed(s,'grain_a',16,11,14,2.36) end
    if t>=720 and p%60==15 then rain(s,122*cs(1.5*p),side(math.floor(p/60))) end
    if t>=1440 and p%180==84 then halo(s,side(math.floor(p/180)),84) end
end
return A,function(t,w) return w*sn(.68*t),100+16*cs(1.36*t)+8*sn(.71*t) end
end
