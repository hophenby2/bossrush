-- 塞芮。金色为太阳与沙，青色为水与羽，赤色标出秤心。
return function(E)
local shot,aimed,fan,ring=E.shot,E.aimed,E.fan,E.ring
local bend,suspend,side,cs,sn=E.bend,E.suspend,E.side,E.cs,E.sn
local A={}

local function dune(s,d)
    for j=-10,10 do
        local x=j*17
        local a=22*j+d*s.t
        local b=shot(s,'grain_b',j%2==0 and 12 or 14,x,169+27*sn(a),2.12+.34*cs(a),-90+d*26)
        bend(b,-d*.49,93)
    end
end
function A.dunes(s,t)
    local p=t%192
    if p<=120 and p%24==0 then dune(s,side(math.floor(t/96))) end
    if p==29 or p==101 or p==149 then aimed(s,'ball_mid_c',8,7,15,2.53) end
end

-- 日盘由地平线的一端升起，沿半椭圆西行。每个刻度留下向外散开的光束。
local function sunrise(s,b,n)
    b.x,b.y=-b.sign*156*cs(n),65+106*sn(n)
    if n%12==0 then
        for i=0,9 do
            local a=36*i+b.sign*1.7*n
            local c=shot(s,'grain_a',i%2==0 and 12 or 14,b.x,b.y,2.36,a)
            bend(c,b.sign*.52,53)
            c.gravity=.012
        end
    end
    if n==48 or n==132 then
        ring(s,b.x,b.y,'ball_small',16,24,n,2.55)
    end
end
local function sun(s,d)
    local b=shot(s,'ball_big',12,-d*156,65,0,0)
    b.track,b.life,b.sign=sunrise,181,d
end
function A.scarab(s,t)
    local p=t%252
    if p==0 then sun(s,side(math.floor(t/252))) end
    if p%63==39 then aimed(s,'ellipse',8,7,15,2.66) end
end

function A.oars(s,t)
    local p=t%168
    if p<132 and p%6==0 then
        for d=-1,1,2 do
            local a=-90+d*(76+51*sn(3*p))
            local x,y=107*cs(a),151+107*sn(a)
            for j=-2,2 do
                local b=shot(s,'grain_a',j==0 and 12 or 8,x,y,2.34+.16*j,-90+d*(j*15+38*cs(p*3)))
                bend(b,-d*.54,65)
            end
        end
    end
    if p==45 or p==143 then aimed(s,'ball_mid',14,7,16,2.84) end
end

-- 秤盘末端沿圆弧上下交替。羽毛先轻摆再滑落，心形弹以抛物线坠下。
local function weigh(s,b,n)
    local a=26*sn(n*2)
    b.x,b.y=126*b.sign*cs(a),119+126*b.sign*sn(a)
    if b.sign==b.red then
        if n%30==15 then
            for j=-2,2 do
                local c=shot(s,'heart',2,b.x,b.y,1.92,90+b.sign*(33+j*24))
                c.gravity=.039
            end
        end
    elseif n%12==0 then
        for j=-3,3 do
            local c=shot(s,'grain_a',j%2==0 and 8 or 16,b.x,b.y,2.24,-90-b.sign*(27+j*15))
            bend(c,b.sign*.51,87)
        end
    end
end
local function scale(s,d)
    s.pans={}
    for q=-1,1,2 do
        local b=shot(s,'ball_big',q==d and 2 or 8,q*126,119,0,0)
        b.sign,b.red,b.track,b.life=q,d,weigh,181
        s.pans[q]=b
    end
end
function A.scales(s,t)
    local p=t%252
    if p==0 then scale(s,side(math.floor(t/252))) end
    if p%42==18 then aimed(s,'grain_b',12,9,13,2.52) end
end

-- 环、横梁与长柄共用一个释放时钟。环从最高点开始松开，末端最后离开。
local function key(s,x,d)
    local function bead(u,v,delay,color)
        local b=shot(s,'ball_mid_c',color,x+u,109+v,0,-90)
        suspend(b,1,delay,2.18,-90+u*1.25-d*15)
        bend(b,d*.45,62)
    end
    for i=0,11 do
        local a=30*i
        bead(24*cs(a),32+30*sn(a),57-math.floor(12*sn(a)),12)
    end
    for i=-4,4 do bead(i*11,-8,70+math.abs(i)*2,8) end
    for i=1,6 do bead(0,-8-11*i,78+3*i,14) end
end
function A.ankh(s,t)
    local p=t%216
    if p%72==0 then key(s,111*(p/72-1),side(math.floor(t/72))) end
    if p%54==24 then aimed(s,'grain_a',16,11,12,2.68) end
end

-- 九层塔从顶端向下铺开。左右斜边先滑落，塔心沿竖直通道错拍下沉。
local function block(_,b,n)
    local f=sn(math.min(n,29)*90/29)
    b.x,b.y=b.dx*f,194-b.dy*f
    if n==b.drop then
        b.track,b.v,b.a=nil,2.12,-90+b.lean
        b.gravity=.006
    end
end
local function tier(s,k,d)
    for i=-k,k do
        local edge=math.abs(i)==k
        local b=shot(s,edge and 'ball_mid' or 'ball_small',edge and 12 or (k%2==0 and 14 or 8),0,194,0,-90)
        b.dx,b.dy,b.track=16*i,16*k,block
        b.drop=141-11*k+2*(k-math.abs(i))
        b.lean=5*i+d*(k%2==0 and 15 or -7)
    end
end
function A.pyramid(s,t)
    local p=t%246
    if p<=56 and p%7==0 then tier(s,p/7,side(math.floor(t/246))) end
    if p==44 or p==144 or p==180 or p==216 then
        for d=-1,1,2 do
            fan(s,'grain_b',16,163*d,129,2.47,E.aim(s,163*d,129),7,13)
        end
    end
end

-- 蛇首下探时留鳞，越过中线后停止派生，鳞片停住后向两侧脱离。
local function slither(s,b,n)
    local a=3*n+b.offset
    b.x,b.y=b.sign*(91+53*sn(a)),195-2.36*n
    if n<=81 and n%3==0 then
        for d=-1,1,2 do
            local c=shot(s,'grain_b',d>0 and 10 or 12,b.x+6*d,b.y,0,-90)
            suspend(c,1,41,2.04,-90+31*d+b.sign*23*cs(a))
        end
    end
end
local function snake(s,d,offset)
    local b=shot(s,'ball_big',10,d*(91+53*sn(offset)),195,0,-90)
    b.track,b.sign,b.offset=slither,d,offset
end
function A.cobra(s,t)
    local p=t%216
    if p==0 or p==72 then snake(s,p==0 and -1 or 1,p==0 and 0 or 180) end
    if p%54==34 then aimed(s,'arrow_small',14,11,12,2.83) end
end

-- 三颗腰带星依次点亮，相邻星系的旋臂反向卷起。
local function orbit(s,b,n)
    local a=19*sn((n+b.offset)*1.74)
    b.x,b.y=b.index*111*cs(a),111+b.index*111*sn(a)
    if n<=132 and n%11==0 then
        for j=0,4 do
            local angle=j*72+b.sign*(1.1*n+27)
            local c=shot(s,'star_small',b.color,b.x,b.y,1.95,angle)
            bend(c,-b.sign*.66,84)
            c.gravity=.008
        end
    end
end
function A.belt(s,t)
    local p=t%228
    if p==0 or p==22 or p==44 then
        local k=p/22-1
        local a=19*sn(p*1.74)
        local b=shot(s,'star_big',k==0 and 8 or 12,k*111*cs(a),111+k*111*sn(a),0,0)
        b.track,b.index,b.sign,b.offset,b.life=orbit,k,side(k),p,155
    end
    if p==106 or p==189 then aimed(s,'ellipse',16,9,14,2.65) end
end

function A.crowns(s,t)
    local p=t%312
    if p==0 then snake(s,-1,0);snake(s,1,180) end
    if p==64 or p==176 then key(s,0,p==64 and -1 or 1) end
    if p==104 or p==138 or p==172 then
        for d=-1,1,2 do
            for j=-8,8 do
                local b=shot(s,'grain_a',d>0 and 2 or 16,94*d,92,3.21+.64*cs(90*j),90+10*j)
                suspend(b,27,63,2.17,-90+j*8-17*d)
            end
        end
    end
    if p%78==48 then aimed(s,'ball_mid_c',12,9,12,2.65) end
end
function A.barque(s,t)
    local p=t%360
    local d=side(math.floor(t/360))
    if p==0 then sun(s,d) end
    if p==194 or p==234 or p==274 then dune(s,d) end
    if p%60==27 then aimed(s,'grain_a',8,9,12,2.55) end
    if t>=720 and (p==109 or p==269) then key(s,p==109 and 93*d or -93*d,d) end
    if t>=1440 and p==152 then scale(s,d) end
end
return A,function(t,w) return w*sn(t*.69),100+16*cs(t*1.38) end
end
