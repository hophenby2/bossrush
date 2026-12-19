return function(E)
local shot,fan,aimed,ring=E.shot,E.fan,E.aimed,E.ring
local bend,suspend,aim,side,cs,sn=E.bend,E.suspend,E.aim,E.side,E.cs,E.sn
local A={}

-- 近景先到，远景以相反旋向穿过先前空隙。
function A.parallax(s,t)
    local p=t%192
    if p<=120 and p%12==0 then
        for d=-1,1,2 do
            local x=s.x+49*d*cs(t*1.3)
            for i=-3,3 do
                local b=shot(s,'grain_b',d==1 and 4 or 6,x,s.y+22*d,2.3+.42*d,-90+21*i+31*d*sn(p*2))
                bend(b,-.42*d,55)
            end
        end
    end
    if p==140 or p==158 then aimed(s,'star_big',12,5,15,2.34) end
end

-- 在 60 度扇区内写出一条折线，每条镜轴两侧保持镜像。
local function mirror(s,p,d)
    local a=5+22*math.abs(sn(3*p))
    for k=0,5 do
        for q=-1,1,2 do
            local theta=60*k+q*a+d*.28*p
            local b=shot(s,'grain_a',q==1 and 4 or 8,s.x,s.y,3.04+.91*cs(6*p),theta)
            suspend(b,34,112-p,1.83,theta+d*q*26)
            bend(b,-d*q*.38,78)
        end
    end
end
function A.kaleidoscope(s,t)
    local p=t%228
    if p<=66 and p%6==0 then mirror(s,p,side(math.floor(t/228))) end
    if p==124 or p==154 or p==184 then aimed(s,'ball_mid',12,9,13,2.64) end
end

function A.afterimage(s,t)
    local p=t%66
    if p==0 then
        s.ghost={x=s.x,y=s.y,a=aim(s,s.x,s.y)}
        fan(s,'grain_b',4,s.x,s.y,2.78,s.ghost.a,17,9)
    elseif p==16 or p==32 then
        local g=s.ghost
        local d=p==16 and 1 or -1
        fan(s,'grain_a',d>0 and 6 or 8,g.x+42*d,g.y,2.21,g.a-5*d,16,9)
    end
end

-- 双环母弹沿横向八字穿行。交点的前后两枚母弹留下相反弯向的线迹。
local function loop(s,b,n)
    local a=n*1.95+b.phase
    b.x,b.y=124*sn(a),98+53*sn(2*a)
    if n%5==0 then
        for d=-1,1,2 do
            local theta=-90+38*cs(a)+19*d
            local c=shot(s,'grain_b',b.color,b.x,b.y,2.42,theta)
            bend(c,b.sign*.53,69)
        end
    end
end
local function knot(s)
    for d=-1,1,2 do
        local b=shot(s,'star_big',d>0 and 4 or 8,0,98,0,0)
        b.track,b.phase,b.life,b.sign=loop,d>0 and 0 or 180,186,d
    end
end
function A.ribbon(s,t)
    local p=t%252
    if p==0 then knot(s) end
    if p==75 or p==123 or p==171 then ring(s,s.x,s.y,'star_small',12,24,p*.6,2.16) end
end

-- 同一排内奇偶列在不同高度平滑横移，横移后恢复直落。
local function slip(_,b,n)
    local f=math.min(1,math.max(0,(n-b.delay)/28))
    b.x,b.y=b.cx+b.sign*23*(1-cs(180*f)),201-2.28*n
end
function A.displace(s,t)
    local p=t%200
    if p<=120 and p%24==0 then
        for j=-9,9 do
            local d=side(j+p/24)
            if (j+p/24)%6~=3 then
                local b=shot(s,'ball_mid_c',d>0 and 4 or 6,18*j,201,0,-90)
                b.track,b.cx,b.sign,b.delay=slip,b.x,d,53+d*19
            end
        end
    end
    if p%50==34 then aimed(s,'grain_b',16,9,12,2.74) end
end

-- 门扉是一对移动发射点。两侧的门弹同步收拢，再向内外分流。
local function door(s,p,d)
    local x=d*(106-74*sn(p*1.8))
    for i=-2,2 do
        local a=-90-d*(25+i*18)
        local b=shot(s,'grain_a',d==1 and 4 or 8,x,130+21*cs(p*3.6),2.48,a)
        suspend(b,32,52,2.14,-90+d*(i*24+28*sn(2*p)))
    end
end
function A.gate(s,t)
    local p=t%244
    if p<172 and p%10==0 then door(s,p,1);door(s,p,-1) end
    if p==62 or p==129 or p==196 then aimed(s,'star_small',12,11,12,2.91) end
end

function A.iris(s,t)
    local p=t%192
    if p<144 and p%8==0 then
        for i=0,9 do
            local a=36*i+22*sn(p*2.5)
            local b=shot(s,'grain_a',i%2==0 and 4 or 6,s.x,s.y,2.35+.58*sn(a*2),a)
            bend(b,.69*cs(2.5*p),86)
        end
    end
    if p==97 or p==154 then aimed(s,'ellipse',16,9,15,2.44) end
end

-- 砂粒从出生点匀速飞出，原路倒流到第三分之一处，顺着偏转后的切线散去。
local function rewind(_,b,n)
    local r=math.min(n,96-n)*2.44
    b.x,b.y=b.cx+r*cs(b.theta),b.cy+r*sn(b.theta)
    if n==48 then b.a=b.theta+180 end
    if n==80 then
        b.track,b.v,b.a=nil,2.13,b.theta+b.sign*54
        b.gravity=.011
    end
end
local function sand(s,d)
    for i=0,35 do
        local a=10*i+s.t*.38
        local b=shot(s,'grain_b',d>0 and 12 or 4,s.x,s.y,0,a)
        b.track,b.cx,b.cy,b.theta,b.sign=rewind,s.x,s.y,a,d
    end
end
function A.rewind(s,t)
    local p=t%256
    if p%64==0 then sand(s,side(p/64)) end
    if p%32==19 then aimed(s,'ball_small',8,7,15,2.73) end
end

function A.facets(s,t)
    local p=t%312
    if p<=66 and p%6==0 then mirror(s,p,side(math.floor(t/312))) end
    if p==60 then knot(s) end
    if p==127 or p==223 then sand(s,p==127 and 1 or -1) end
    if p==248 or p==270 then aimed(s,'ellipse',16,9,15,2.7) end
end

function A.awakening(s,t)
    local p=t%360
    if p%90==0 then sand(s,side(p/90)) end
    if p%60==24 then aimed(s,'star_small',8,11,13,2.43) end
    if t>=720 and p==71 then knot(s) end
    if t>=1440 and p>=162 and p<=222 and p%6==0 then
        mirror(s,p-162,side(math.floor(t/360)))
    end
end
return A,function(t,w) return w*sn(1.24*t),103+13*cs(2.48*t)-10*sn(.62*t) end
end
