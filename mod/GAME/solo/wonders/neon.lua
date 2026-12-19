-- 弧光。粉、青对应左右声道，短促的白弹标记重拍。
return function(E)
local shot,aimed,fan=E.shot,E.aimed,E.fan
local bend,suspend,side,cs,sn=E.bend,E.suspend,E.side,E.cs,E.sn
local A={}

function A.soundcheck(s,t)
    local p=t%180
    if p<120 and p%6==0 then
        for d=-1,1,2 do
            local a=-90+d*(44+34*sn(3*p))
            fan(s,'grain_a',d==1 and 4 or 8,s.x+24*d,s.y,2.14+.38*cs(6*p),a,4,11)
        end
    end
    if p==60 or p==120 or p==150 then aimed(s,'ball_mid_c',16,7,14,2.74) end
end

-- 十六个频段从同一基线升起。柱顶的亮点先报出高度，再逐列落下。
local function meter(_,b,n)
    local u=math.min(1,n/27)
    b.y=62+b.h*sn(90*u)
    if n==b.drop then
        b.track,b.a,b.v=nil,-90+7*b.sign,2.26
    end
end
local function spectrum(s,d)
    for i=0,15 do
        local h=3+math.floor(4*math.abs(sn(33*i+s.t*.53)))
        for j=0,h do
            local b=shot(s,j==h and 'ball_mid_c' or 'ball_small',j==h and 16 or (i%2==0 and 4 or 8),
                (i-7.5)*23,62,0,90)
            b.h,b.drop,b.sign,b.track=14*j,48+3*(d==1 and i or 15-i),d,meter
        end
    end
end
function A.spectrum(s,t)
    local p=t%156
    if p==0 then spectrum(s,side(math.floor(t/156))) end
    if p==58 or p==97 or p==136 then aimed(s,'grain_b',14,9,13,2.72) end
end

local function corner(_,b,n)
    b.x=b.x-3.8*b.sign
    if n==b.corner then b.track,b.v,b.a=nil,2.47,-90-12*b.sign end
end
function A.junction(s,t)
    local p=t%192
    if p<=112 and p%8==0 then
        local k=p/8
        for d=-1,1,2 do
            local x=181*d
            local stop=38+24*sn(23*k)
            for j=0,3 do
                local b=shot(s,'arrow_small',d>0 and 8 or 4,x,168-13*j,3.8,d>0 and 180 or 0)
                -- 每对灯带先向内走，后车逐个延迟转弯。
                b.corner,b.sign,b.track=math.floor(stop)+j*3,d,corner
            end
        end
    end
    if p==42 or p==123 or p==161 then aimed(s,'ball_mid',16,7,14,2.62) end
end

-- 按三维顶点与棱内插值旋转，再作透视投影。解体时棱上的点沿投影半径出射。
local function project(_,b,n)
    -- 旋到斜面后折返，避免正侧视时前后两层棱完全重叠。
    local a=b.sign*(43-21*cs(n*1.65))
    local h=23+8*sn(n*1.9)
    local u=b.u*cs(a)-b.w*sn(a)
    local z=b.u*sn(a)+b.w*cs(a)
    local v=b.v0*cs(h)-z*sn(h)
    local depth=z*cs(h)+b.v0*sn(h)
    local r=52*sn(math.min(n,42)*90/42)/(1+.16*depth)
    local roll=b.sign*12*sn(n*2.5)
    b.x=b.cx+r*(u*cs(roll)-v*sn(roll))
    b.y=b.cy+r*(u*sn(roll)+v*cs(roll))
    if n==108 then
        b.track,b.v,b.gravity=nil,1.92+.29*depth,.018
        b.a=math.deg(math.atan2(v,u))+roll+b.sign*25
    end
end
local function cube(s,d)
    local function point(u,v,w,color)
        local b=shot(s,color==16 and 'star_big' or 'ball_mid_c',color,s.x,s.y,0,0)
        b.u,b.v0,b.w,b.cx,b.cy=u,v,w,s.x,s.y
        b.sign,b.track=d,project
    end
    for i=-1,1,2 do
        for j=-1,1,2 do
            point(i,j,-1,16)
            point(i,j,1,16)
            for k=1,5 do
                local f=k/3-1
                point(f,i,j,4)
                point(i,f,j,8)
                point(i,j,f,6)
            end
        end
    end
end
function A.voxel(s,t)
    local p=t%210
    if p==0 then cube(s,side(math.floor(t/210))) end
    if p%42==24 then aimed(s,'grain_a',12,9,12,2.51) end
end

-- 失真区随弹列移过。短时间内横向错位，离开后保持新的列位置。
local function glitch(_,b,n)
    local f=math.max(0,math.min(1,(n-b.delay)/15))
    local g=math.max(0,math.min(1,(n-b.delay-48)/15))
    b.x=b.cx+b.shift*(sn(90*f)-.6*sn(90*g))
    b.y=199-2.34*n
end
function A.glitch(s,t)
    local p=t%192
    if p<144 and p%16==0 then
        for i=-8,8 do
            local d=side(math.floor(i/3)+p/16)
            if (i+p/16)%5~=0 then
                local b=shot(s,'ball_mid_c',d==1 and 4 or 8,20*i,199,0,-90)
                b.cx,b.delay,b.shift,b.track=b.x,42+2*i,39*d,glitch
            end
        end
    end
    if p==55 or p==136 then aimed(s,'ellipse',16,9,15,2.8) end
end

local function travel(s,b,n)
    local a=2.25*n
    b.x,b.y=b.sign*(2.4*n-192),112+57*sn(2*a)
    if n%4==0 then
        for j=-1,1,2 do
            local c=shot(s,'grain_b',b.color,b.x,b.y,1.6,90*j)
            suspend(c,14,46+9*j,2.13,-90+b.sign*(32*cs(2*a)+14*j))
        end
    end
    if n==40 or n==120 then
        fan(s,'arrow_small',16,b.x,b.y,2.82,E.aim(s,b.x,b.y),9,12)
    end
end
local function train(s,d)
    local b=shot(s,'ball_big',d==1 and 4 or 8,-192*d,112,0,0)
    b.life,b.sign,b.track=161,d,travel
end
function A.metro(s,t)
    local p=t%252
    if p==0 or p==84 then train(s,p==0 and 1 or -1) end
    if p%84==42 then E.ring(s,s.x,s.y,'ball_small',12,24,.51*t,2.04) end
end

local function bounce(_,b)
    b.x,b.y=b.x+b.dx,b.y-b.dy
    if math.abs(b.x)>=180 then
        local d=b.dx>0 and 1 or -1
        b.x=360*d-b.x
        b.track,b.v,b.a=nil,2.57,-90-d*b.tilt
    end
end
function A.spotlight(s,t)
    local p=t%216
    if p<120 and p%6==0 then
        for d=-1,1,2 do
            for i=0,3 do
                local a=16+i*11+11*sn(3*p)
                local b=shot(s,'grain_a',d==1 and 4 or 8,s.x,s.y,0,d==1 and -a or 180+a)
                b.dx,b.dy,b.tilt,b.track=d*4.2*cs(a),4.2*sn(a),57-a*.76,bounce
            end
        end
    end
    if p%72==28 then aimed(s,'ball_mid',16,9,12,2.66) end
end

local pixels={'01100110','11111111','11111111','01111110','00111100','00011000'}
local function heart(s,x,d)
    for j,row in ipairs(pixels) do
        for i=1,#row do
            if row:sub(i,i)=='1' then
                local b=shot(s,'ball_mid_c',d==1 and 4 or 8,x+11*(i-4.5),174-11*j,0,-90)
                suspend(b,1,83-6*j,2.06,-90+(i-4.5)*10+d*16)
                bend(b,-d*.41,65)
            end
        end
    end
end
function A.arcade(s,t)
    local p=t%252
    if p%63==0 then
        local d=side(p/63)
        heart(s,d*(104-39*sn(t*1.4)),d)
    end
    if p%42==21 then aimed(s,'star_small',12,11,12,2.59) end
end

-- 把心电图折线采样成一串灯珠。重拍后按扫描方向逐点解锁。
local trace={0,0,0,0,1,2,1,0,0,-2,3,8,-4,-1,0,0,1,2,2,1,0,0,0,0}
local function pulse(s,d)
    for i,h in ipairs(trace) do
        local b=shot(s,'grain_b',h==0 and 8 or 4,d*15*(i-12.5),103+h*10,0,-90)
        suspend(b,1,24+2*i,2.23,-90+d*21*sn(i*26))
        bend(b,-d*.27,65)
    end
end
function A.pulse(s,t)
    local p=t%300
    if p%75==0 then pulse(s,side(p/75)) end
    if p==32 then train(s,side(math.floor(t/300))) end
    if p==133 or p==187 then heart(s,p==133 and -89 or 89,p==133 and 1 or -1) end
    if p%60==49 then aimed(s,'ball_mid',16,9,11,2.76) end
end
function A.blackout(s,t)
    local p=t%360
    local d=side(math.floor(t/360))
    if p%180==0 then heart(s,d*98*side(p/180),d*side(p/180)) end
    if p%90==45 then pulse(s,side(math.floor(p/90))) end
    if p%60==20 then aimed(s,'star_small',12,9,12,2.52) end
    if t>=720 and p==78 then train(s,d) end
    if t>=1440 and p==174 then cube(s,d) end
end
return A,function(t,w) return w*sn(.91*t),105+11*cs(t*1.82)+5*sn(t*3.64) end
end
