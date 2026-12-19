return function(E)
local shot,fan,aimed,ring=E.shot,E.fan,E.aimed,E.ring
local bend,suspend,aim,side,cs,sn=E.bend,E.suspend,E.aim,E.side,E.cs,E.sn
local A={}

-- 热浪逐排掠过；各排速度峰从左向右移动。
function A.heat(s,t)
    local p=t%156
    if p<=84 and p%12==0 then
        for j=-8,8 do
            local u=sn(j*31-p*2)
            shot(s,'grain_a',j%2==0 and 14 or 12,s.x,s.y,2.21+.61*u,-90+10*j+5*u)
        end
    end
    if p==104 or p==123 then aimed(s,'ball_mid',2,5,19,2.58) end
end

-- 萤群先盘旋聚拢，再逐只锁定当时的自机位置，沿两侧掠过。
local function firefly(s,b,n)
    local a=b.phase+3*n
    local r=46-28*sn(n*1.5)
    b.x,b.y=b.cx+r*cs(a),b.cy-.46*n+r*.68*sn(a)
    if n==b.launch then
        b.track,b.v,b.a=nil,2.31,aim(s,b.x,b.y)+b.offset
    end
end
local function swarm(s,x,y)
    for i=0,17 do
        local a=20*i
        local b=shot(s,'ball_small',i%2==0 and 10 or 12,x+46*cs(a),y+31.28*sn(a),0,a)
        b.cx,b.cy,b.phase,b.launch,b.offset=x,y,a,62+4*i,(i%6-2.5)*11
        b.track=firefly
    end
end
function A.firefly(s,t)
    local p=t%264
    if p%66==0 then swarm(s,111*cs(p*360/264),116+27*sn(p*360/264)) end
    if p%44==27 then ring(s,s.x,s.y,'grain_a',8,22,p*.78,1.94) end
end

function A.drums(s,t)
    local p=t%168
    if p%42==0 then
        local d=side(p/42)
        local x=s.x+54*d
        for j=0,25 do
            local a=360*j/26+p*.3
            local b=shot(s,'ball_mid_c',d>0 and 2 or 12,x,s.y,3.45,a)
            suspend(b,22,37,2.04,a+d*14)
        end
    elseif p%42==19 or p%42==27 then
        aimed(s,'grain_b',14,7,13,2.89)
    end
end

-- 烟花从两岸斜射入空。母弹的上行速度逐渐衰减，爆开后由重力拉成垂柳。
local function shell(s,b,n)
    b.x=b.x+b.sign*1.42
    b.y=b.y+3.75-.05*n
    if n%5==0 then
        local ember=shot(s,'ball_small',12,b.x,b.y,.58,-90+32*sn(n*36))
        ember.gravity=.015
    end
    if n==64 then
        for i=0,35 do
            local a=i*10+b.phase
            local spark=shot(s,'grain_a',b.color,b.x,b.y,2.23+.38*cs(5*a),a)
            spark.gravity=.021
        end
        ring(s,b.x,b.y,'star_small',12,12,b.phase,1.7)
        b.dead=true
    end
end
local function flare(s,d,color)
    local b=shot(s,'ball_big',color,-180*d,6,0,90)
    b.track,b.sign,b.phase=shell,d,s.t*.6
end
function A.salute(s,t)
    local p=t%288
    if p%72==0 then flare(s,side(p/72),p<144 and 2 or 8) end
    if p==117 or p==210 then aimed(s,'ellipse',14,9,15,2.58) end
end

function A.squall(s,t)
    local p=t%174
    if p<110 and p%6==0 then
        local d=side(math.floor(t/174))
        for i=-4,4 do
            local x=i*43-30*d+16*sn(p*4)
            if (i+math.floor(p/18))%5~=0 then
                bend(shot(s,'grain_b',p%12==0 and 8 or 6,x,208,3.13,-90+29*d),-.39*d,76)
            end
        end
    end
    if p%58==35 then aimed(s,'ball_mid',12,7,18,2.32) end
end

-- 折线状的闪电先由上向下写出，在落雷结束后从拐点向两边剥离。
local function bolt(s,p,x,d)
    local k=p/3
    local dx=34*math.abs((k%12)-6)/3-34
    local y=211-k*7.6
    local a=-90+d*(k%12<6 and -37 or 37)
    local b=shot(s,'grain_b',8,x+d*dx,y,0,a)
    suspend(b,1,100-p,2.55,-90+d*42*cs(k*30))
    if k%6==0 then
        for j=-2,2 do
            local spark=shot(s,'star_small',12,x+d*dx,y,0,0)
            suspend(spark,1,108-p+3*math.abs(j),2.08,-90+j*30)
        end
    end
end
function A.thunder(s,t)
    local p=t%216
    if p<=81 and p%3==0 then
        for d=-1,1,2 do bolt(s,p,d*94,d*side(math.floor(t/216))) end
    end
    if p>=105 and p<=165 and p%12==9 then
        aimed(s,'grain_a',16,9,13,3.15)
    end
end

function A.paperfan(s,t)
    local p=t%184
    if p<134 and p%7==0 then
        local a=-90+53*sn(t*2.3)
        for j=-3,3 do
            local b=shot(s,'grain_a',j==0 and 2 or 14,s.x,s.y,2.64-.22*math.abs(j),a+j*7)
            bend(b,-.44*cs(t*2.3),62)
        end
    end
    if p==65 or p==137 then ring(s,s.x,s.y,'ball_small',12,26,p*.4,1.86) end
end

local function lantern(s,b,n)
    b.x,b.y=b.sign*(190-2.1*n),97+34*sn(n*2.8+b.phase)
    if n%16==0 then
        local a=33*sn(n*3+b.phase)
        for j=-2,2 do
            local b1=shot(s,'ball_mid',b.color,b.x,b.y,1.2,-90+a+j*23)
            suspend(b1,19,46,2.13,-90+a+j*16)
        end
    end
end
function A.procession(s,t)
    local p=t%290
    if p<=84 and p%42==0 then
        local d=side(p/42+math.floor(t/290))
        local b=shot(s,'ball_big',d>0 and 2 or 14,190*d,97+34*sn(p*3),0,-90)
        b.sign,b.phase,b.life,b.track=d,p*3,182,lantern
    end
    if p%58==28 then aimed(s,'grain_b',12,11,12,2.88) end
end

local function sun(s,p)
    local k=p/6
    for i=0,11 do
        local a=30*i+1.42*p
        bend(shot(s,'grain_a',i%2==0 and 14 or 12,s.x,s.y,1.95+.43*cs(k*23),a),-.65,74)
    end
end
function A.sunwheel(s,t)
    local p=t%288
    if p<144 and p%6==0 then sun(s,p) end
    if p==150 or p==207 then flare(s,p==150 and 1 or -1,2) end
    if p==187 or p==249 then aimed(s,'star_big',14,7,15,2.65) end
end

function A.festival(s,t)
    local p=t%360
    if p%90==0 then flare(s,side(p/90),({2,8,4,14})[1+p/90]) end
    if p%72==32 then aimed(s,'grain_b',12,9,12,2.51) end
    if t>=720 and p%120==30 then swarm(s,105*cs(p),119) end
    if t>=1440 and p<60 and p%6==0 then sun(s,p) end
end
return A,function(t,w) return w*sn(t*1.18),98+18*cs(t*2.36) end
end
