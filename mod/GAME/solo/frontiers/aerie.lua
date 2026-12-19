-- 云铎。桥上的信使、穿过云层的白帆和彩窗都由可消除的子弹组成。
return function(E)
local shot,fan,aimed,ring=E.shot,E.fan,E.aimed,E.ring
local bend,suspend,side,cs,sn=E.bend,E.suspend,E.side,E.cs,E.sn
local A={}

function A.belfry(s,t)
    local p=t%192
    if p<132 and p%11==0 then
        for d=-1,1,2 do
            local x=s.x+d*(55+38*cs(p*2.5))
            for i=-3,3 do
                local a=-90+15*i+d*36*sn(2.5*p)
                local b=shot(s,'grain_a',d==1 and 8 or 16,x,s.y+16*d,2.29+.13*i,a)
                bend(b,-d*.45,66)
            end
        end
    end
    if p==65 or p==134 or p==156 then aimed(s,'ball_mid_c',14,7,13,2.65) end
end

-- 两封信沿有不同垂度的悬索相向而行。每经过一根吊索，留下两颗分时坠落的信标。
local function cross(s,b,n)
    local u=n/84-1
    b.x,b.y=168*b.sign*u,178-b.sag*(1-u*u)
    if n%6==0 then
        for i=0,1 do
            local c=shot(s,'ball_small',i==0 and b.color or 16,b.x,b.y-11*i,0,-90)
            suspend(c,1,67-19*i,2.16,-90+b.sign*(33*u+12*i))
        end
    end
    if n==42 or n==126 then
        fan(s,'arrow_small',14,b.x,b.y,2.59,E.aim(s,b.x,b.y),7,14)
    end
end
local function bridge(s,d)
    s.cables={}
    for q=-1,1,2 do
        local b=shot(s,'ball_big',q==1 and 8 or 14,-168*q,178,0,0)
        b.sign,b.sag,b.track,b.life=q,q==d and 55 or 116,cross,169
        s.cables[q]=b
    end
end
function A.skybridge(s,t)
    if t%228==0 then bridge(s,side(math.floor(t/228))) end
    if t%57==33 then aimed(s,'grain_b',8,9,14,2.77) end
end

-- 叶片围绕各自的轴转开，释放时子弹沿当时的法线滑下。
local function tilt(_,b,n)
    local a=b.sign*(55*sn(n*2.5)-26)
    b.x,b.y=b.cx+b.u*cs(a),b.cy+b.u*sn(a)
    b.a=a-90
    if n==b.open then b.track,b.v=nil,2.32 end
end
function A.shutters(s,t)
    local p=t%180
    if p%45==0 then
        for i=-3,3 do
            local d=side(i+p/45)
            for j=-2,2 do
                local x,y=51*i,159+17*d
                local b=shot(s,'grain_a',d>0 and 8 or 10,x+j*10*cs(26),y-j*10*d*sn(26),0,-90-d*26)
                b.cx,b.cy,b.u,b.sign,b.open,b.track=x,y,j*10,d,56+5*i,tilt
            end
        end
    end
    if p==59 or p==142 then aimed(s,'star_small',14,9,13,2.61) end
end

-- 每扇尖拱的两边共用顶点。外尖先脱离，内圈的金星在最后一声钟响后放出。
local function pane(s,b,n)
    local r=b.radius*sn(math.min(1,n/46)*90)
    local a=b.theta+b.sign*24*sn(n*.9)
    b.x,b.y=s.x+r*cs(a),s.y+r*sn(a)
    b.a=a
    if n==b.crack then
        b.track,b.a,b.v,b.gravity=nil,a+b.sign*41,1.83,.017
    end
end
local function glass(s,d)
    local function point(i,r,a,delay,style,color)
        local b=shot(s,style,color,s.x,s.y,0,0)
        b.theta,b.radius,b.sign,b.crack,b.track=30*i+a,r,d,delay,pane
    end
    for i=0,11 do
        point(i,31,0,143,'star_small',14)
        point(i,99,0,91,'ball_mid_c',16)
        for j=1,3 do
            for q=-1,1,2 do
                point(i,99-15*j,q*3.6*j,91+10*j,'grain_a',i%2==0 and 8 or 6)
            end
        end
    end
end
function A.roseglass(s,t)
    if t%240==0 then glass(s,side(math.floor(t/240))) end
    if t%48==34 then aimed(s,'ball_mid',14,9,13,2.55) end
end

function A.beacon(s,t)
    local p=t%168
    if p<120 and p%5==0 then
        local d=side(math.floor(t/168))
        local a=-90+d*69*cs(p*1.5)
        for i=0,6 do
            local b=shot(s,'grain_b',i%2==0 and 12 or 14,s.x,s.y,1.69+.2*i,a)
            bend(b,d*(i-3)*.18,57)
        end
    end
    if p==52 or p==112 or p==144 then aimed(s,'ellipse',8,7,12,2.68) end
end

-- 风帆保持队形横渡。脱离后帆布顺风漂开，船底向相反方向甩出。
local function drift(_,b,n)
    b.x=b.sign*(-172+2.4*n+b.u)
    b.y=b.h+b.v0+14*sn(2.4*n)
    if n==b.leave then
        b.track,b.a,b.v=nil,-90+b.sign*b.tilt,2.08
        bend(b,b.sign*.27,62)
    end
end
local function sail(s,d,h)
    local function bead(x,y,age,angle,color)
        local b=shot(s,'ball_mid_c',color,d*(x-172),h+y,0,-90)
        b.u,b.v0,b.sign,b.h=x,y,d,h
        b.leave,b.tilt,b.track=age,angle,drift
    end
    for j=0,5 do
        for i=0,j do bead(-22+i*10,62-j*10,62+6*j,9*i-14,16) end
    end
    for i=-4,4 do bead(10*i,0,110+2*i,8*i-24,8) end
    for i=-3,3 do bead(10*i,-10,122+2*i,8*i-24,14) end
end
function A.flotilla(s,t)
    local p=t%288
    if p%96==0 then sail(s,side(math.floor(t/96)),p==96 and 110 or 56) end
    if p%48==27 then aimed(s,'grain_a',6,11,12,2.56) end
end

local function fountain(_,b,n)
    b.x=b.cx+b.sign*31*sn(n*1.23)
    b.y=b.cy+3.33*n-.024*n*n
    b.a=math.deg(math.atan2(3.33-.048*n,b.sign*.666*cs(n*1.23)))
end
function A.waterfall(s,t)
    local p=t%204
    if p<135 and p%9==0 then
        for d=-1,1,2 do
            for j=0,4 do
                local x=d*(37+24*j+13*sn(2*p))
                local b=shot(s,'grain_a',j%2==0 and 8 or 16,x,23+5*j,0,90)
                b.cx,b.cy,b.sign,b.track=x,b.y,d,fountain
            end
        end
    end
    if p==28 or p==95 or p==172 then aimed(s,'ball_mid_c',14,11,12,2.71) end
end

-- 三条不同倾角的环线在同心站台交错。各车厢只在下半圈抛下车票。
local function rail(s,b,n)
    local a=b.start+2*n
    local u,v=119*cs(a),36*sn(a)
    b.x=u*cs(b.bank)-v*sn(b.bank)
    b.y=108+u*sn(b.bank)+v*cs(b.bank)
    if n%6==0 and b.y<108 then
        local theta=-90+40*cs(a)
        fan(s,'grain_b',b.color,b.x,b.y,2.19,theta,4,15)
    end
end
function A.transit(s,t)
    local p=t%240
    if p==0 then
        s.trains={}
        for i=-1,1 do
            local b=shot(s,'star_big',i==0 and 14 or (i==1 and 8 or 16),0,0,0,0)
            b.bank,b.start,b.life,b.track=i*38,120*i+90,181,rail
            local u,v=119*cs(b.start),36*sn(b.start)
            b.x,b.y=u*cs(b.bank)-v*sn(b.bank),108+u*sn(b.bank)+v*cs(b.bank)
            s.trains[#s.trains+1]=b
        end
    end
    if p==60 or p==132 then ring(s,s.x,s.y,'ball_small',8,30,p*.6,2.31) end
    if p==165 or p==194 then aimed(s,'star_small',14,9,12,2.8) end
end

local function spire(_,b,n)
    local a=b.sign*180*math.min(1,n/83)
    b.x,b.y=b.cx-b.h*sn(a),114+b.h*cs(a)
    if n==b.drop then b.track,b.v,b.a=nil,2.14,-90+b.sign*b.tilt end
end
function A.inverted(s,t)
    local p=t%300
    if p==0 then
        for i=-3,3 do
            local h=8-math.abs(i)
            local d=side(math.floor(t/300)+i)
            for j=0,h do
                local b=shot(s,j==h and 'star_big' or 'ball_mid_c',j==h and 14 or 8,42*i,114+10*j,0,0)
                b.cx,b.h,b.sign,b.tilt,b.drop,b.track=b.x,10*j,d,8*j-32,145-6*j,spire
            end
        end
    end
    if p==37 or p==167 then sail(s,p==37 and 1 or -1,65) end
    if p%60==21 then aimed(s,'grain_b',16,11,12,2.81) end
end
function A.daybreak(s,t)
    local p=t%360
    local d=side(math.floor(t/360))
    if p==0 then sail(s,d,76) end
    if p==144 then sail(s,-d,30) end
    if p%60==36 then aimed(s,'grain_a',14,11,13,2.6) end
    if t>=720 and p==56 then bridge(s,d) end
    if t>=1440 and p==205 then glass(s,d) end
end
return A,function(t,w) return w*sn(.82*t),103+13*cs(1.64*t)+7*sn(.46*t) end
end
