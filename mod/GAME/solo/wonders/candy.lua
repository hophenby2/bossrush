-- 蜜露。顺序取七种糖衣，配色只依赖发射时钟。
return function(E)
local shot,aimed,fan,ring=E.shot,E.aimed,E.fan,E.ring
local bend,suspend,side,cs,sn=E.bend,E.suspend,E.side,E.cs,E.sn
local A={}
local function sugar(i) return 2+2*(i%7) end

function A.sprinkles(s,t)
    local p=t%168
    if p<112 and p%7==0 then
        for i=-5,5 do
            local a=-90+16*i+9*side(p/7)
            local b=shot(s,'grain_b',sugar(i+p/7),s.x,s.y,2.12+.35*cs(i*41+p*4),a)
            bend(b,side(p/7)*.52,42)
        end
    end
    if p==83 or p==136 then aimed(s,'ball_mid',4,9,13,2.68) end
end

-- 糖盘和木棒在同一时刻成形。两个色带从圆心向外卷，最外圈先松脱。
local function swirl(_,b,n)
    local a=b.theta+b.sign*1.43*n
    local r=b.radius*sn(90*math.min(n,36)/36)
    b.x,b.y=b.cx+r*cs(a),128+r*sn(a)
    if n==b.open then
        b.track,b.v,b.a,b.gravity=nil,1.71,a+b.sign*66,.019
    end
end
local function pop(s,x,d)
    for j=0,23 do
        for q=0,1 do
            local b=shot(s,'ball_mid_c',q==1 and 16 or (d==1 and 4 or 8),x,128,0,0)
            b.cx,b.sign,b.theta,b.radius=x,d,180*q+21*j,6+2.22*j
            b.track,b.open=swirl,116-2*j
        end
    end
    for j=1,8 do
        local b=shot(s,'grain_a',16,x,76-10*j,0,-90)
        suspend(b,1,130-4*j,2.36,-90+d*(22-4*j))
    end
end
function A.lollipop(s,t)
    local p=t%240
    if p%120==0 then
        local d=side(p/120)
        pop(s,98*d,d)
    end
    if p%48==33 then aimed(s,'star_small',12,9,14,2.47) end
end

-- 气泡从两侧浮起，升到水面才炸裂。清掉气泡也就清掉了爆点。
local function fizz(s,b,n)
    b.x=b.cx+23*sn(n*4)*b.sign
    b.y=-35+.81*n+.014*n*n
    if n==b.pop then
        for i=0,11 do
            local c=shot(s,'ball_small',b.color,b.x,b.y,1.91,30*i+b.sign*n)
            c.gravity=.013
        end
        b.dead=true
    end
end
local function bubbles(s,d)
    for i=0,2 do
        local x=d*(53+50*i)
        local b=shot(s,'ball_big',sugar(i+2),x,-35,0,90)
        b.cx,b.sign,b.pop,b.track=x,d,70+7*i,fizz
    end
end
function A.soda(s,t)
    local p=t%204
    if p==0 or p==76 then bubbles(s,p==0 and -1 or 1) end
    if p%51==24 then aimed(s,'grain_b',4,11,12,2.53) end
end

-- 在两条不同高度的糖层上各弹跳一次，第二次反弹较低，随后穿过底层。
local function hop(_,b)
    b.dy=b.dy-.064
    b.x,b.y=b.x+b.dx,b.y+b.dy
    if b.left>0 and b.dy<0 and b.y<=b.floor then
        b.y=2*b.floor-b.y
        b.dy=b.left==2 and 2.82 or 1.93
        b.left,b.floor=b.left-1,b.floor-86
    end
end
local function jelly(s,d)
    for i=-7,7 do
        local b=shot(s,'ball_mid',sugar(i+3),20*i,183-2*math.abs(i),0,-90)
        b.dx,b.dy=.21*d-.018*i,-.41-.09*math.abs(i)
        b.left,b.floor,b.track=2,57+23*cs(i*27),hop
    end
end
function A.jelly(s,t)
    local p=t%240
    if p%80==0 then jelly(s,side(math.floor(t/80))) end
    if p%60==26 then aimed(s,'star_small',4,11,12,2.54) end
end

function A.wafer(s,t)
    local p=t%216
    if p<=144 and p%36==0 then
        local x=96*sn(t*2)
        for j=-1,1 do
            for i=-5,5 do
                local b=shot(s,'grain_b',j==0 and 4 or 12,x+11*i,135+12*j,0,-90)
                suspend(b,1,44+14*math.abs(j),2.39,-90+8*i+26*j)
            end
        end
    end
    if p==47 or p==127 or p==189 then aimed(s,'ball_mid_c',8,9,12,2.78) end
end

-- 两端拉开一束糖丝，螺旋的腹部来回交叉。由两头向中间依次断开。
local function stretch(_,b,n)
    local f=sn(90*math.min(n,76)/76)
    b.x=(28+141*f)*b.u
    b.y=111+24*cs(180*b.u)+b.sign*(12+28*f)*sn(360*b.u+n*2)
    if n==b.snap then
        b.track,b.a,b.v=nil,-90+b.sign*27*cs(270*b.u),2.13
        bend(b,-b.sign*.36,60)
    end
end
local function braid(s)
    for j=-18,18 do
        for d=-1,1,2 do
            local u=j/18
            local b=shot(s,'ball_mid_c',d==1 and 4 or 8,28*u,111+24*cs(180*u)+d*12*sn(360*u),0,-90)
            b.u,b.sign,b.snap,b.track=u,d,143-3*math.abs(j),stretch
        end
    end
end
function A.taffy(s,t)
    local p=t%204
    if p==0 then braid(s) end
    if p%51==20 then aimed(s,'grain_a',12,11,13,2.64) end
end

function A.wrapper(s,t)
    local p=t%180
    if p<126 and p%6==0 then
        for d=-1,1,2 do
            local a=3*p
            local x,y=s.x+119*d*sn(a),s.y+42*d*sn(2*a)
            local axis=-90+38*d*cs(a)
            for j=-2,2 do
                local b=shot(s,'grain_a',d>0 and 4 or 8,x,y,2.19+.13*j,axis+15*j)
                bend(b,-d*.34,60)
            end
        end
    end
    if p==47 or p==146 then aimed(s,'ball_mid',16,7,16,2.77) end
end

-- 裱花嘴沿内滚线挤出五瓣花，糖珠到同一拍才开始离开各自的出生点。
local function pipe(s,b,n)
    local a=2.5*n
    b.x=b.cx+b.sign*(51*cs(a)+20*cs(4*a))
    b.y=111+51*sn(a)-20*sn(4*a)
    if n%3==0 then
        local c=shot(s,'ball_mid_c',b.color,b.x,b.y,0,-90)
        suspend(c,1,166-n,2.11,-90+b.sign*48*cs(a))
        bend(c,b.sign*.47,72)
    end
end
function A.icing(s,t)
    local p=t%264
    if p==0 then
        for d=-1,1,2 do
            local b=shot(s,'star_big',d>0 and 4 or 8,165*d,111,0,90)
            b.cx,b.sign,b.track,b.life=94*d,d,pipe,145
        end
    end
    if p==66 or p==138 then ring(s,s.x,s.y,'star_small',12,32,p,2.1) end
    if p==194 or p==226 then aimed(s,'grain_b',16,11,12,2.65) end
end

-- 三颗同色糖滑到一起时碎成星星。每颗只负责自己的碎片，可被分别消除。
local function match(s,b,n)
    local f=math.min(1,n/36)
    b.x=b.cx+b.index*(29-17*sn(90*f))
    b.y=b.cy-47*sn(90*f)
    if n==b.burst then
        for j=-1,1 do
            local c=shot(s,'star_small',b.color,b.x,b.y,2.25,-90+41*b.index+14*j)
            c.gravity=.007
        end
        b.dead=true
    end
end
function A.match(s,t)
    local p=t%288
    if p%72==0 then
        for k=0,4 do
            local x=72*(k-2)
            local y=181+18*cs(72*k+t)
            for j=-1,1 do
                local b=shot(s,'ball_mid',sugar(k+math.floor(t/72)),x+29*j,y,0,-90)
                b.cx,b.cy,b.index,b.burst,b.track=x,y,j,44+7*k,match
            end
        end
    end
    if p%72==28 then aimed(s,'grain_a',16,11,12,2.69) end
    if p==138 then jelly(s,side(math.floor(t/288))) end
end
function A.jar(s,t)
    local p=t%360
    local d=side(math.floor(t/360))
    if p%180==0 then
        local q=side(p/180)*d
        pop(s,92*q,q)
    end
    if p%60==33 then aimed(s,'star_small',12,11,13,2.54) end
    if t>=720 and p%180==49 then bubbles(s,-d*side(math.floor(p/180))) end
    if t>=1440 and p==128 then braid(s) end
end
return A,function(t,w) return w*sn(1.09*t),99+17*cs(2.18*t)+7*sn(3.27*t) end
end
