return function(E)
local shot,fan,aimed,ring=E.shot,E.fan,E.aimed,E.ring
local bend,suspend,aim,side,cs,sn=E.bend,E.suspend,E.aim,E.side,E.cs,E.sn
local A={}

-- 交叠的嫩芽从同一中心分出，花瓣间的缝每波移动半格。
function A.sprout(s,t)
    local p=t%180
    if p<=90 and p%15==0 then
        local k=p/15
        for j=-7,7 do
            local a=j*11+5.5*(k%2)
            bend(shot(s,'grain_a',k%2==0 and 4 or 10,s.x,s.y,2.12+.42*cs(a*5+k*26),a-90),side(k)*.27,62)
        end
    end
    if p==112 or p==130 then aimed(s,'ellipse',4,5,16,2.7) end
end

-- 花冠先长成五瓣，花心和花瓣一起随风向下漂移，随后逐瓣解开。
local function petal(_,b,n)
    local u=math.min(1,n/50)
    local r=b.radius*(1-(1-u)^2)
    local a=b.theta+n*b.turn
    b.x,b.y=b.cx+r*cs(a),b.cy-.7*n+r*sn(a)
    b.a=a
    if n==b.open then
        b.track=nil
        b.a,b.v,b.gravity=a+43*b.sign,1.36,.018
    end
end
local function bloom(s,x,y,d,size)
    for i=0,49 do
        local a=i*7.2
        local b=shot(s,'grain_a',i%10<5 and 4 or 16,x,y,0,a)
        b.cx,b.cy,b.theta,b.sign=x,y,a,d
        b.radius,b.turn,b.open=size*(.72+.28*cs(a*5)),.42*d,78+5*math.floor(i/10)
        b.track=petal
    end
end
function A.rosette(s,t)
    local p=t%258
    if p%86==0 then
        local k=p/86-1
        bloom(s,k*107*side(math.floor(t/258)),125,side(k),65)
    end
    if p%86==49 then aimed(s,'butterfly',4,7,15,2.45) end
end

function A.willow(s,t)
    local p=t%168
    if p<105 and p%7==0 then
        for j=-3,3 do
            local a=sn(j*47+p*1.7)
            bend(shot(s,'grain_b',j%2==0 and 10 or 12,53*j+18*a,218,2.34,-90+23*a),-.43*a,93)
        end
    end
    if p==100 or p==128 then aimed(s,'ball_mid',4,9,13,2.72) end
end

-- 两只燕子从对岸折返，过弯前后洒下的雨珠有不同的延迟。
local function dart(s,b,n)
    local a=1.6*n
    b.x,b.y=b.sign*172*cs(a),128-79*sn(a)-.36*n
    b.a=math.deg(math.atan2(-79*cs(a)-13,-172*b.sign*sn(a)))
    if n%5==0 then
        for d=-1,1,2 do
            suspend(shot(s,'grain_b',d==1 and 8 or 16,b.x,b.y,1.4,d*90),14,32+(n%10)*4,
                1.84,-90+24*cs(a)+d*15)
        end
    end
end
local function swallow(s,d)
    local b=shot(s,'butterfly',4,d*172,128,0,-90)
    b.track,b.sign,b.life=dart,d,174
end
function A.swallow(s,t)
    local p=t%266
    if p==0 or p==72 then swallow(s,p==0 and 1 or -1) end
    if p==82 or p==148 or p==214 then ring(s,s.x,s.y,'ball_mid',4,21,t*.51,2.14) end
end

local function seed(s,b,n)
    b.x,b.y=b.x+b.v*cs(b.a),b.y+b.v*sn(b.a)
    if n==44 then
        ring(s,b.x,b.y,'ball_small',12,11,b.a,1.6)
        b.dead=true
    end
end
function A.pollen(s,t)
    local p=t%160
    if p==0 or p==58 then
        for i=-2,2 do
            shot(s,'ball_mid',10,s.x,s.y,2.58,-90+32*i+side(p/58)*8).track=seed
        end
    end
    if p>=90 and p%12==6 then aimed(s,'grain_a',4,5,13,2.92) end
end

local function tendril(s,b,n)
    local a=n*2.7
    b.x,b.y=b.sign*137*sn(a),162-.94*n
    if n%4==0 then
        local v=shot(s,'grain_a',b.color,b.x,b.y,1.24,-90)
        suspend(v,16,60,1.98,-90+39*b.sign*cs(a))
        if n%20==0 then fan(s,'butterfly',4,b.x,b.y,2.19,-90-b.sign*30,3,25) end
    end
end
local function vines(s)
    for d=-1,1,2 do
        local b=shot(s,'ball_big',d==1 and 10 or 4,0,162,0,-90)
        b.sign,b.track,b.life=d,tendril,188
    end
end
function A.vine(s,t)
    local p=t%242
    if p==0 then vines(s) end
    if p%60==27 then ring(s,s.x,s.y,'ball_small',16,24,17*p,1.98) end
end

function A.shower(s,t)
    local p=t%150
    if p<96 and p%8==0 then
        local d=side(math.floor(t/150))
        for i=-5,5 do
            local x=i*36+15*sn(p*3+i*13)
            if math.abs(x-95*sn(t*1.4))>28 then
                local b=shot(s,'grain_b',i%3==0 and 4 or 8,x,213,2.2,-90+16*d)
                b.gravity=.014
            end
        end
    end
    if p==64 or p==108 then aimed(s,'butterfly',4,9,18,2.05) end
end

-- 以双翼的极坐标轮廓布下茧丝，停留时可预读两侧的开口。
local function wings(s,d)
    for i=0,71 do
        local a=i*5
        local v=1.8+2.35*math.abs(sn(2*a))+.78*sn(a)
        local b=shot(s,'grain_a',i%3==0 and 16 or 4,s.x,s.y,v,a)
        suspend(b,42,88,1.85,a+d*36)
        b.gravity=.012
    end
end
function A.silk(s,t)
    local p=t%232
    if p==0 or p==116 then wings(s,side(p/116)) end
    if p%58==31 then
        for i=-5,5 do
            bend(shot(s,'butterfly',i%2==0 and 4 or 10,s.x,s.y,2.23,-90+i*14),side(i)*.35,75)
        end
    end
end

function A.bouquet(s,t)
    local p=t%312
    if p==0 or p==78 or p==156 then bloom(s,(p/78-1)*104,118,side(math.floor(t/312)),58) end
    if p<225 and p%9==0 then
        for d=-1,1,2 do
            local a=-90+62*d*sn(1.72*p)
            fan(s,'grain_b',d==1 and 10 or 4,s.x,s.y,2.18,a,3,6)
        end
    end
    if p==236 or p==268 then aimed(s,'butterfly',16,9,12,2.6) end
end

function A.vernal(s,t)
    local p=t%360
    if p%120==0 then bloom(s,(p/120-1)*104,129,side(math.floor(t/360)),66) end
    if p%60==30 then aimed(s,'grain_a',10,11,13,2.62) end
    if t>=720 and p==46 then swallow(s,side(math.floor(t/360))) end
    if t>=1440 and p==176 then wings(s,side(math.floor(t/360))) end
end
return A,function(t,w) return w*sn(.97*t),107+9*cs(1.94*t)+7*sn(t*3) end
end
