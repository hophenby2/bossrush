-- 烬牙。喷口先蓄压，飞石先标出碎裂点。火山灰与炽热碎片的速度分开计算。
return function(E)
local shot,aimed,fan=E.shot,E.aimed,E.fan
local bend,suspend,side,cs,sn=E.bend,E.suspend,E.side,E.cs,E.sn
local A={}

function A.cinders(s,t)
    local p=t%180
    if p<=117 and p%9==0 then
        for i=-6,6 do
            local a=90+13*i+13*sn(3*p)
            local b=shot(s,'grain_b',i%2==0 and 14 or 2,s.x,s.y,2.08+.47*cs(37*i+4*p),a)
            b.gravity=.038
        end
    end
    if p==60 or p==128 or p==151 then aimed(s,'ball_mid_c',12,9,13,2.48) end
end

local function erupt(s,b,n)
    local k=n-b.ignition
    if k>=0 and k<=36 and k%9==0 then
        for i=-4,4 do
            local a=90+11*i+13*sn(5*k+b.x)
            local c=shot(s,'grain_a',k%18==0 and 14 or 2,b.x,b.y,3.13-.024*k+.22*cs(i*39),a)
            c.gravity=.045
        end
    end
    if k==39 then
        fan(s,'ball_mid',14,b.x,b.y,2.11,-90,9,15)
        b.dead=true
    end
end
local function vents(s,d)
    s.vents={}
    for i=-1,1 do
        local b=shot(s,'ball_big',i==0 and 14 or 2,116*i,26+19*math.abs(i),0,0)
        b.track,b.ignition=erupt,84+36*i*d
        s.vents[#s.vents+1]=b
    end
end
function A.vents(s,t)
    if t%252==0 then vents(s,side(math.floor(t/252))) end
    if t%63==34 then aimed(s,'grain_b',16,9,14,2.62) end
end

-- 裂缝从中心向两岸延伸，先形成折线，再沿裂口两侧逐点喷发。
local function crack(s,p,d)
    for q=-1,1,2 do
        local x=q*(9+p*2.3)
        local y=98+32*d*sn(7.5*p+q*42)
        for j=-1,1,2 do
            local b=shot(s,'ball_mid_c',j==1 and 2 or 14,x,y+6*j,0,-90)
            suspend(b,1,38+9*j,2.35,-90+q*(16*j+29*cs(p*5)))
            bend(b,q*.31,61)
        end
    end
end
function A.fault(s,t)
    local p=t%204
    if p%102<=72 and p%6==0 then crack(s,p%102,p<102 and 1 or -1) end
    if p%51==26 then aimed(s,'arrow_small',12,11,13,2.76) end
end

-- 用端点和拱高定义抛物线，预告环与实际落点共用坐标。提前消弹可阻止碎裂。
local function ballistic(s,b,n)
    local f=n/72
    b.x=b.ox+(b.tx-b.ox)*f
    b.y=b.oy+(b.ty-b.oy)*f+179*f*(1-f)
    if n%6==0 and n<60 then
        local c=shot(s,'ball_small',14,b.x,b.y,.82,90)
        c.gravity=.032
    end
    if n==72 then
        for j=0,23 do
            local c=shot(s,'grain_a',j%2==0 and 2 or 16,b.tx,b.ty,2.22+.33*side(j),j*15+b.tx*.7)
            bend(c,side(j)*.5,41)
            c.gravity=.011
        end
        b.dead=true
    end
end
local function bomb(s,x,y)
    local b=shot(s,'ball_big',2,s.x,s.y,0,0)
    b.ox,b.oy,b.tx,b.ty,b.track=s.x,s.y,x,y,ballistic
end
function A.obsidian(s,t)
    local p=t%240
    if p<=160 and p%40==0 then
        bomb(s,134*sn(t*2.1-90),24+29*cs(3*p))
    end
    if p%60==28 then aimed(s,'ellipse',14,7,14,2.53) end
end

local function refract(_,b,n)
    local h=math.max(0,math.min(1,(n-b.wait)/66))
    b.x=b.cx+b.sign*49*sn(180*h)
    b.y=195-2.27*n
    b.a=math.deg(math.atan2(-2.27,h>0 and h<1 and 2.33*b.sign*cs(180*h) or 0))
end
function A.thermal(s,t)
    local p=t%198
    if p<=132 and p%22==0 then
        for j=-9,9 do
            if (j+p/22)%7~=0 then
                local d=side(j+p/22)
                local b=shot(s,'grain_b',d>0 and 2 or 14,j*18,195,0,-90)
                b.cx,b.sign,b.wait,b.track=b.x,d,56+2*j,refract
            end
        end
    end
    if p%66==21 then aimed(s,'ball_mid',16,9,14,2.73) end
end

-- 熔岩泡由一圈弹组成，先膨胀再收缩，破裂时按各点的法向散开。
local function boil(_,b,n)
    local r=(42+11*sn(6*n))*sn(math.min(n,44)*90/44)
    local a=b.theta+b.sign*.94*n
    b.x=b.cx+r*cs(a)
    b.y=46+n*.76+r*sn(a)
    if n==93 then
        b.track,b.v,b.a,b.gravity=nil,1.76+.29*cs(b.theta*3),a+22*b.sign,.023
    end
end
local function magma(s,x,d)
    for i=0,25 do
        local b=shot(s,'ball_mid_c',i%2==0 and 14 or 2,x,46,0,0)
        b.cx,b.sign,b.theta,b.track=x,d,360*i/26,boil
    end
end
function A.magma(s,t)
    local p=t%264
    if p%44==0 then magma(s,121*cs(90*p/44+t-p),side(p/44)) end
    if p%66==24 then aimed(s,'grain_a',12,11,12,2.68) end
end

function A.shockwave(s,t)
    local p=t%180
    if p%90<=30 and p%15==0 then
        local k=p%90/15
        local a=E.aim(s,s.x,s.y)+6*side(k)
        for j=-13,13 do
            if (j+k)%7~=0 then
                local b=shot(s,'grain_a',k==1 and 16 or 14,s.x,s.y,1.72+.45*k,a+j*11)
                bend(b,side(math.floor(t/90))*.34,53)
            end
        end
    end
    if p==49 or p==139 then aimed(s,'ball_mid_c',2,9,13,2.92) end
end

-- 灰幕缓慢横漂。夹在灰中的火星从一侧开始依次离开风带，转为斜射。
local function ash(_,b,n)
    b.x=b.cx+18*(sn(1.54*n+b.phase)-sn(b.phase))
    b.y=193-1.61*n
    if n==b.flash then
        b.track,b.v,b.a=nil,2.83,-90+b.sign*26
        bend(b,-b.sign*.36,75)
    end
end
function A.ashfall(s,t)
    local p=t%240
    if p<180 and p%20==0 then
        local d=side(math.floor(t/240))
        for j=-9,9 do
            if (j+p/20)%6~=0 then
                local hot=(j+p/20)%3==1
                local b=shot(s,hot and 'grain_b' or 'ball_small',hot and 2 or 16,19*j,193,0,-90)
                b.cx,b.phase,b.sign,b.track=b.x,2*t+j*13,d,ash
                if hot then b.flash=84+d*4*j end
            end
        end
    end
    if p==56 or p==134 or p==192 then aimed(s,'star_small',14,11,12,2.71) end
end

-- 玄武岩柱从两翼向中央崩落，基部先碎。相邻柱偏向不同侧。
local function column(s,i,d)
    for j=0,6 do
        local b=shot(s,'ball_mid',j==6 and 14 or 2,i*27,72+j*14+10*(6-math.abs(i)),0,-90)
        suspend(b,1,45+(6-math.abs(i))*6+4*j,1.64,-90+side(i)*d*(7+5*j))
        b.gravity=.013
    end
end
function A.caldera(s,t)
    local p=t%300
    local d=side(math.floor(t/300))
    if p==0 then
        for i=-6,6 do
            if i%5~=2 then column(s,i,d) end
        end
    end
    if p==54 or p==105 or p==156 then bomb(s,d*(p-105)*2,29) end
    if p>=186 and p<=258 and p%6==0 then crack(s,p-186,d) end
    if p%60==37 then aimed(s,'grain_a',16,9,13,2.72) end
end
function A.mantle(s,t)
    local p=t%360
    local d=side(math.floor(t/360))
    if p==0 then vents(s,d) end
    if p>=180 and p<=252 and p%6==0 then crack(s,p-180,d) end
    if p%60==22 then aimed(s,'grain_b',12,11,12,2.65) end
    if t>=720 and (p==76 or p==212) then bomb(s,p==76 and 99*d or -99*d,9) end
    if t>=1440 and p%120==104 then magma(s,108*d*(math.floor(p/120)-1),d) end
end
return A,function(t,w) return w*sn(.74*t),103+13*cs(t*1.48)+6*sn(t*4.44) end
end
