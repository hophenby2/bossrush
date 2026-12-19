return function(E)
local shot,fan,aimed,ring=E.shot,E.fan,E.aimed,E.ring
local bend,suspend,aim,side,cs,sn=E.bend,E.suspend,E.aim,E.side,E.cs,E.sn
local A={}

-- 霰粒在前方骤停，同排内从中心向两边恢复速度。
function A.sleet(s,t)
    local p=t%180
    if p<=108 and p%18==0 then
        for j=-8,8 do
            local a=-90+10*j+5*side(p/18)
            local b=shot(s,'ball_small',j%2==0 and 8 or 16,s.x,s.y,4.22,a)
            suspend(b,27,45+3*math.abs(j),2.24,a)
        end
    end
    if p==132 or p==148 then aimed(s,'knife_b',6,7,15,2.66) end
end

-- 冰晶有六条主枝，每枝四颗中轴冰粒和两对侧枝，解冻后各枝交叉。
local function snow(s,x,y,d)
    for i=0,5 do
        local a=i*60+s.t*.13
        for j=1,4 do
            local b=shot(s,'grain_b',8,x,y,.95*j,a)
            suspend(b,39,94+2*i,1.9,a+d*28)
            b.gravity=.015
        end
        for k=1,2 do
            for q=-1,1,2 do
                local b=shot(s,'grain_a',16,x,y,2.15+.61*k,a+q*(4+6*k))
                suspend(b,39,94+2*i+7*k,1.85,a-d*32+q*8)
                b.gravity=.015
            end
        end
    end
end
function A.crystal(s,t)
    local p=t%252
    if p%84==0 then snow(s,103*(p/84-1),114,side(p/84)) end
    if p%84==41 then aimed(s,'ball_mid_c',6,9,13,2.45) end
end

function A.northwind(s,t)
    local p=t%152
    if p<104 and p%8==0 then
        local d=side(math.floor(t/152))
        for j=0,7 do
            local a=-90-68*d+16*sn(j*27+p)
            local b=shot(s,'grain_b',j%2==0 and 6 or 8,189*d,208-24*j,3.02,a)
            bend(b,d*.81,104)
        end
    end
    if p==44 or p==89 or p==122 then aimed(s,'ball_mid',16,7,14,2.73) end
end

-- 从崖顶向下生长冰锥，几何缺口随轮次移动。不同高度的尖端先后启动。
local function spike(s,x,h,delay,d)
    for i=0,h do
        local b=shot(s,i==h and 'knife' or 'grain_b',i==h and 8 or 16,x,215-10*i,0,-90)
        suspend(b,1,delay+2*(h-i),1.74,-90+11*d)
        b.gravity=.018
    end
end
function A.icicle(s,t)
    local p=t%264
    if p<112 and p%8==0 then
        local i=p/8
        local k=math.floor(t/264)
        local j=(i+3*k)%14
        if i==0 or j%5~=3 then
            spike(s,(j-6.5)*26,5+(j*3+k)%6,68+(j*7)%15,side(k))
        end
    end
    if p==95 or p==130 or p==165 then
        ring(s,s.x,s.y,'ball_mid_c',6,30,p*.6,2.05)
    end
end

-- 雪阵共享风场。每颗雪粒从真实出生时刻开始积分，换风时不会瞬移。
local function gust(s,b,n)
    local dx=b.wind*sn(1.16*s.t)+.59*sn(4*n+b.phase)
    b.x,b.y=b.x+dx,b.y-b.v
    b.a=math.deg(math.atan2(-b.v,dx))
end
local function blizzard(s,k)
    for i=-6,6 do
        local x=i*35+14*sn(k*62)
        if math.abs(x-104*cs(k*19))>35 then
            local b=shot(s,'ball_small',i%2==0 and 16 or 8,x,218,1.87+.29*cs(25*i+k*50),-90)
            b.wind,b.phase,b.track=1.14,49*i,gust
        end
    end
end
function A.whiteout(s,t)
    local p=t%192
    if p<144 and p%12==0 then blizzard(s,p/12) end
    if p%64==40 then aimed(s,'knife_b',6,7,12,3.16) end
end

-- 棱镜弹碰到两条不同高度的分界线后分色，母弹随即消失。
local function refraction(s,b,n)
    b.x,b.y=b.x+b.v*cs(b.a),b.y+b.v*sn(b.a)
    if b.y<=b.limit then
        for i=-1,1 do
            local a=b.a+i*26
            bend(shot(s,'grain_a',({6,8,16})[i+2],b.x,b.y,2.18+.2*i,a),-i*.42,63)
        end
        b.dead=true
    end
end
local function prism(s,k)
    for j=-3,3 do
        local b=shot(s,'square',16,s.x,s.y,3.18,-90+15*j+7*sn(31*k))
        b.limit,b.track=22*side(k),refraction
        b.spin=4
    end
end
function A.prism(s,t)
    local p=t%234
    if p<175 and p%26==0 then prism(s,p/26) end
    if p==92 or p==185 then ring(s,s.x,s.y,'ball_mid_c',6,26,p,1.9) end
end

-- 横向漂移的冰排碰到场边碎裂，碎冰不再反弹。
local function floe(s,b,n)
    b.x,b.y=b.x+b.sign*2.4,b.y-1.13
    if math.abs(b.x)>=181 then
        fan(s,'grain_b',8,b.x,b.y,2.4,-90-44*b.sign,7,13)
        b.dead=true
    end
end
function A.floe(s,t)
    local p=t%220
    if p<165 and p%11==0 then
        for d=-1,1,2 do
            local b=shot(s,'square',d>0 and 6 or 16,s.x,s.y+28*sn(3*p),0,0)
            b.sign,b.track,b.spin=d,floe,d*3
        end
    end
    if p%55==27 then aimed(s,'ball_mid_c',8,7,15,2.46) end
end

local function ricochet(_,b,n)
    b.x,b.y=b.x+b.v*cs(b.a),b.y+b.v*sn(b.a)
    if math.abs(b.x)>=182 then
        local edge=b.x>0 and 182 or -182
        b.x,b.a=2*edge-b.x,180-b.a
        b.v,b.track=2.32,nil
    end
end
function A.mirrorIce(s,t)
    local p=t%252
    if p<=153 and p%9==0 then
        for d=-1,1,2 do
            for j=0,3 do
                local a=-90+d*(40+10*j+10*sn(2*p))
                shot(s,'knife_b',d==1 and 8 or 6,s.x,s.y,3.19,a).track=ricochet
            end
        end
    end
    if p==68 or p==131 or p==182 then ring(s,s.x,s.y,'ball_small',16,32,t*.32,1.78) end
end

-- 十二道刻线同步冻结，先发的外圈从十二点顺时针解冻，内圈逆向解冻。
local function dial(s,p)
    local k=p/12
    for i=0,11 do
        local a=90-i*30+2*k
        local b=shot(s,'grain_b',k%2==0 and 8 or 16,0,83,4.85-k*.58,a)
        suspend(b,46,144-p+5*(k<4 and i or (12-i)%12),2.14,a+side(k)*34)
        b.gravity=.013
    end
end
function A.clock(s,t)
    local p=t%300
    if p<=84 and p%12==0 then dial(s,p) end
    if p==96 or p==116 then aimed(s,'ball_mid_c',6,9,14,2.68) end
    if p==160 or p==224 then prism(s,p/32) end
end

function A.solstice(s,t)
    local p=t%360
    if p%120==0 then snow(s,side(math.floor(t/360))*(p/120-1)*106,111,side(p/120)) end
    if p%60==32 then aimed(s,'knife_b',6,9,13,2.52) end
    if t>=720 and p%36==12 then blizzard(s,p/36) end
    if t>=1440 and p%90==44 then prism(s,math.floor(p/90)) end
end
return A,function(t,w) return w*sn(t*.86)^3,105+11*cs(t*1.72) end
end
