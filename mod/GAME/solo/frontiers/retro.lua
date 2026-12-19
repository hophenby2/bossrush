-- 比特。像素块沿用中玉的圆判定，所有拼块、编队和目标砖都可以单独消除。
return function(E)
local shot,aimed,fan=E.shot,E.aimed,E.fan
local bend,suspend,side,cs,sn=E.bend,E.suspend,E.side,E.cs,E.sn
local A={}
local function tile(s,x,y,color)
    local b=shot(s,'ball_mid_c',color,x,y,0,-90)
    b.tile=true
    return b
end

function A.dpad(s,t)
    local p=t%180
    if p<140 and p%7==0 then
        local k=math.floor(p/35)
        for i=0,7 do
            local a=45*i+side(k)*(p%35)*.8
            local b=shot(s,'arrow_small',i%2==0 and 8 or 12,s.x,s.y,2.03+.27*(i%3),a)
            bend(b,side(k)*.37,54)
        end
    end
    if p%45==27 then aimed(s,'star_small',4,9,13,2.72) end
end

-- 球每 56 帧撞一次挡板，挡板高度与球使用同一正弦相位。
local function volley(s,b,n)
    local u=n%112
    b.x=b.sign*(156-312*math.abs(56-u)/56)
    b.y=112+55*sn(2.73*n+b.phase)
    if n%4==0 then
        local c=tile(s,b.x,b.y,b.color)
        suspend(c,1,43,2.23,-90+b.sign*35*cs(2.73*n+b.phase))
    end
    if n%56==0 then
        fan(s,'grain_b',14,b.x,b.y,2.68,E.aim(s,b.x,b.y),13,10)
    end
end
local function rally(s,d)
    local b=shot(s,'ball_big',d>0 and 8 or 4,-156*d,112,0,0)
    b.track,b.sign,b.phase,b.life=volley,d,d>0 and 0 or 180,225
    s.rally=b
end
function A.paddles(s,t)
    if t%264==0 then rally(s,side(math.floor(t/264))) end
    if t%44==23 then aimed(s,'star_small',12,11,13,2.45) end
end

-- 头部沿折线路径爬行，每走一个格子留下一块尾节。
local function crawl(s,b,n)
    local p=n%84
    local d=b.sign*side(math.floor(n/84))
    if p>0 and p<=72 then b.x=b.x+d*4 else b.y=b.y-4 end
    if n%4==0 then
        local c=tile(s,b.x,b.y,b.color)
        suspend(c,1,52,2.23,-90+d*34*sn(2.5*n))
    end
    if n%84==72 then fan(s,'arrow_small',14,b.x,b.y,2.9,E.aim(s,b.x,b.y),9,12) end
end
function A.tailbyte(s,t)
    local p=t%216
    if p==0 or p==108 then
        local d=side(p/108)
        local b=shot(s,'ball_big',d>0 and 10 or 4,-144*d,188,0,0)
        b.sign,b.track,b.life=d,crawl,241
    end
    if p%72==36 then aimed(s,'grain_a',8,9,15,2.75) end
end

-- 缺口上方三格下落补齐横行。填满后由缺口向两侧逐格化成星弹。
local function clearRow(s,b,n)
    if b.fill then b.y=b.floor+64*(1-math.min(n/48,1)^2) end
    if n==b.erase then
        for q=-1,1,2 do
            local c=shot(s,'star_small',b.color,b.x,b.y,2.22,-90+q*21+b.sign*13)
            bend(c,-q*.29,56)
        end
        b.dead=true
    end
end
local function row(s,k,d)
    local gap=4*d
    local y=121-23*k
    for j=-9,9 do
        local missing=math.abs(j-gap)<2
        local b=tile(s,18*j,y+(missing and 64 or 0),missing and 12 or (k==0 and 8 or 4))
        b.fill,b.floor,b.sign,b.erase,b.track=missing,y,d,61+3*math.abs(j-gap),clearRow
    end
end
function A.lineclear(s,t)
    local p=t%216
    if p==0 or p==36 or p==72 then row(s,p/36,side(math.floor(t/36))) end
    if p%54==30 then aimed(s,'ball_mid',14,9,12,2.66) end
end

-- 道路从消失点向场底展开。左右路标和赛道内的车共享同一条弯道。
local function curve(_,b,n)
    local f=n/195
    b.x=(49+85*f)*b.lane+61*sn(b.phase+154*f)*f
    b.y=176-142*f-285*f*f
end
function A.raceway(s,t)
    local p=t%180
    if p%5==0 then
        for j=-2,2 do
            if math.abs(j)==2 or (j+p/5)%4==0 then
                local b=tile(s,j*24.5,176,math.abs(j)==2 and (p%10==0 and 2 or 16) or 12)
                b.phase,b.lane,b.track=t*.92,j*.5,curve
            end
        end
    end
    if p%60==33 then aimed(s,'arrow_small',8,11,12,2.79) end
end

local function sortie(_,b,n)
    local a=math.min(1,n/115)*360
    b.x=b.cx+b.u+b.sign*(31*sn(a)+16*sn(2*a))
    b.y=161+b.h-47*(1-cs(a))
    if n==b.dive then
        b.track,b.a,b.v=nil,-90+b.u*1.44+b.sign*12,2.23
        bend(b,-b.sign*.31,68)
    end
end
local function fleet(s,d)
    for i=-2,2 do
        for j=-2,2 do
            local b=tile(s,61*i+10*j,161+10*math.abs(j),j==0 and 14 or (i%2==0 and 8 or 4))
            b.cx,b.u,b.h=61*i,10*j,10*math.abs(j)
            b.sign,b.track,b.dive=side(i)*d,sortie,118+10*(i*d+2)
        end
    end
end
function A.squadron(s,t)
    local p=t%228
    if p==0 then fleet(s,side(math.floor(t/228))) end
    if p<=90 and p%15==0 then
        for d=-1,1,2 do
            local x=d*(144-1.3*p)
            fan(s,'grain_b',d==1 and 8 or 4,x,158,2.43,E.aim(s,x,158),7,14)
        end
    end
    if p==121 or p==181 then aimed(s,'star_small',12,11,12,2.78) end
end

-- 沿高低平台连续跳三次。第三次落地时头部化为一排金币。
local function leap(s,b,n)
    local k=n%42
    b.x=b.sign*(-168+2.54*n)
    b.y=155-36*n/42+54*sn(180*k/42)
    if k==0 then
        fan(s,'ball_mid_c',14,b.x,b.y,2.13,-90,11,14)
        if n==126 then b.dead=true end
    elseif k%5==0 then
        local c=tile(s,b.x,b.y,b.color)
        suspend(c,1,42-k+17,2.18,-90+b.sign*28*cs(180*k/42))
    end
end
function A.platforms(s,t)
    if t%108==0 then
        local d=side(math.floor(t/108))
        local b=shot(s,'star_big',d>0 and 8 or 4,-168*d,155,0,0)
        b.track,b.sign=leap,d
    end
    if t%54==26 then aimed(s,'arrow_small',16,9,13,2.85) end
end

-- 入门弹被消除就没有出口弹。出门时新建弹体，保留出生预告和无判定时间。
local function portal(s,b,n)
    local f=n/48
    b.x=b.ox+(b.sign*153-b.ox)*f
    b.y=b.oy+(37-b.oy)*f+52*sn(180*f)
    if n==48 then
        fan(s,'grain_a',b.color,-153*b.sign,148,2.45,-90+b.sign*b.exit,4,12)
        b.dead=true
    end
end
function A.warp(s,t)
    local p=t%216
    if p<=144 and p%9==0 then
        for d=-1,1,2 do
            local b=tile(s,s.x,s.y,d==1 and 8 or 4)
            b.ox,b.oy,b.sign,b.exit,b.track=b.x,b.y,d,34+24*sn(p*2.5),portal
        end
    end
    if p==72 or p==132 or p==192 then aimed(s,'ball_mid',12,9,12,2.58) end
end

-- 先放球再摆砖，球碰到一列时就地标记清除，碎星只来自碰撞时仍在场的砖。
local function ricochet(s,b,n)
    b.x=b.sign*(175.5-1.5*n)
    b.y=39+112*(1-math.abs(n%36-18)/18)
    if n%36==18 then
        for i=1,#s.live do
            local brick=s.live[i]
            if brick.brick and not brick.dead and brick.age<brick.release and brick.x==b.x then
                brick.dead=true
                fan(s,'star_small',brick.color,brick.x,brick.y,2.26+brick.tier*.21,-90+15*(brick.tier-1),3,15)
            end
        end
    elseif n%36==0 then
        fan(s,'grain_b',16,b.x,b.y,2.48,E.aim(s,b.x,b.y),7,14)
    end
end
function A.breakwall(s,t)
    local p=t%300
    if p==0 then
        for d=-1,1,2 do
            local b=shot(s,'ball_big',d==1 and 8 or 4,175.5*d,39,0,0)
            b.sign,b.track,b.life=d,ricochet,217
        end
        for i=0,11 do
            for j=0,2 do
                local b=tile(s,27*(i-5.5),162+j*16,({14,8,4})[j+1])
                b.tier,b.brick=j,true
                suspend(b,1,235,2.54,-90+12*side(i))
            end
        end
    end
    if p%60==39 then aimed(s,'arrow_small',12,9,14,2.81) end
end
function A.continueGame(s,t)
    local p=t%360
    local d=side(math.floor(t/360))
    if p==0 then fleet(s,d) end
    if p%60==23 then aimed(s,'arrow_small',14,11,12,2.64) end
    if p%90==46 then E.ring(s,s.x,s.y,'star_small',8,24,p,2.05) end
    if t>=720 and p==74 then rally(s,d) end
    if t>=1440 and (p==152 or p==224) then row(s,p==152 and 0 or 1,p==152 and d or -d) end
end
return A,function(t,w) return w*sn(1.16*t),102+14*cs(2.32*t)+6*sn(t*3.48) end
end
