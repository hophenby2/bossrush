return function(E)
local shot,fan,aimed,ring=E.shot,E.fan,E.aimed,E.ring
local bend,suspend,aim,side,cs,sn=E.bend,E.suspend,E.aim,E.side,E.cs,E.sn
local A={}

-- 落叶的横摆叠在匀速风漂上，朝向随实际位移变化。
local function drift(_,b,n)
    local a=n*2.7+b.phase
    local x=b.cx+b.wind*n+29*(sn(a)-sn(b.phase))
    local y=b.cy-1.9*n+6*(cs(2*a)-cs(2*b.phase))
    b.a=math.deg(math.atan2(y-b.y,x-b.x))
    b.x,b.y=x,y
end
local function leaf(s,x,y,phase,wind)
    local b=shot(s,'grain_a',cs(phase)>0 and 2 or 14,x,y,0,-90)
    b.cx,b.cy,b.phase,b.wind,b.track=x,y,phase,wind,drift
end
function A.breeze(s,t)
    local p=t%180
    if p<120 and p%12==0 then
        for i=-5,5 do
            leaf(s,i*34,212,i*42+p*2,.29*side(math.floor(t/180)))
        end
    end
    if p%60==32 then aimed(s,'ball_mid',12,7,16,2.62) end
end

-- 七个叶尖比叶根先被吹离，下一轮反向飘落。
local function maple(s,x,y,d)
    for i=0,6 do
        for j=-3,3 do
            local a=i*360/7+j*7
            local b=shot(s,'grain_a',j==0 and 12 or 2,x,y,4.7-.93*math.abs(j),a)
            suspend(b,34,72+7*math.abs(j),1.62,-90+56*cs(a)+d*17)
            bend(b,-.33*d,64)
        end
    end
end
function A.maple(s,t)
    local p=t%240
    if p%80==0 then
        local d=side(math.floor(t/240))
        maple(s,d*(p/80-1)*100,115,d)
    end
    if p%80==41 then ring(s,s.x,s.y,'ball_small',14,22,t*.3,2.1) end
end

function A.harvest(s,t)
    local p=t%192
    if p<126 and p%6==0 then
        local a=-90+48*sn(2.6*p)
        for d=-1,1,2 do
            local x=d*(54+24*sn(1.4*t))
            for j=0,2 do
                local b=shot(s,'grain_b',j==0 and 14 or 12,x,168-p*.39,1.75+j*.28,-90+(a+90)*d)
                b.gravity=.011
            end
        end
    end
    if p==129 or p==148 then aimed(s,'ball_mid_c',2,9,14,2.8) end
end

-- 雁阵斜穿上空，越靠近领雁越早转向。过中线时分两翼向下散开。
local function goose(s,b,n)
    b.x=b.x+b.sign*2.32
    b.y=b.y-.63+.44*sn(n*4+10*b.i)
    if b.i%4==0 and n%26==0 then
        shot(s,'ball_small',12,b.x,b.y,1.8,-90+sn(n*3)*24)
    end
    if n==75+3*math.abs(b.i) then
        b.track,b.v,b.a=nil,2.26,-90+b.i*7+14*b.sign
    end
end
local function flock(s,d)
    for i=-8,8 do
        local b=shot(s,'grain_b',i==0 and 2 or 16,-d*(102+12*math.abs(i)),116+11*i,0,d>0 and -15 or 195)
        b.i,b.sign,b.track=i,d,goose
    end
end
function A.geese(s,t)
    local p=t%252
    if p%84==0 then flock(s,side(math.floor(t/84))) end
    if p%63==30 then
        for j=-7,7 do leaf(s,j*25,196,j*33+t,.25*side(math.floor(t/252))) end
    end
end

-- 横弦在波节附近留空，先上下振动再沿弦的法线飘落。
local function chord(_,b,n)
    b.y=b.cy+24*sn(2*b.x)*sn(n*6)*((60-n)/60)
    if n==60 then
        b.a,b.v,b.track=-90+b.sign*28*cs(2*b.x),2.34,nil
    end
end
function A.strings(s,t)
    local p=t%210
    if p%42==0 then
        local d=side(p/42)
        for i=-11,11 do
            if (i+2*p/42)%6~=0 then
                local b=shot(s,'ball_mid_c',d>0 and 14 or 2,16*i,126+d*24,0,-90)
                b.cy,b.sign,b.track=b.y,d,chord
            end
        end
    end
    if p%70==24 then aimed(s,'grain_a',12,11,12,2.7) end
end

local function crescent(s,d)
    for i=0,29 do
        local a=-90+d*(i*8-44)
        for k=0,1 do
            local b=shot(s,'grain_a',k==1 and 14 or 12,s.x,s.y,3.8-k*1.44*sn(i*180/29),a)
            suspend(b,48,73+10*k,1.86,-90+d*(i-15)*4)
            bend(b,d*.42,58)
        end
    end
end
function A.moonbow(s,t)
    local p=t%240
    if p%120==0 then crescent(s,side(p/120)) end
    if p%60==31 then
        local d=side(math.floor(p/60))
        local x=161*d
        fan(s,'arrow_small',2,x,148,2.55,aim(s,x,148),13,9)
    end
end

function A.whorl(s,t)
    local p=t%204
    if p<156 and p%6==0 then
        for i=0,6 do
            local a=i*360/7+p*1.64
            local b=shot(s,'grain_b',i%2==0 and 2 or 14,s.x,s.y,2.23,a)
            bend(b,.82*side(math.floor(t/204)),86)
        end
    end
    if p==52 or p==115 or p==168 then aimed(s,'ellipse',12,5,18,2.91) end
end

-- 狐火各循一条弧线，尾迹待母弹通过后逆着来路拐出。
local function flame(s,b,n)
    b.a=b.a+b.sign*.7*cs(n*1.8)
    b.x,b.y=b.x+1.84*cs(b.a),b.y+1.84*sn(b.a)
    if n%9==0 then
        local a=b.a+90*b.sign
        local c=shot(s,'ball_small',14,b.x,b.y,1.04,a)
        suspend(c,13,47,1.95,-90+39*cs(a))
    end
end
local function fox(s,d)
    for j=-4,4 do
        local b=shot(s,'ball_mid',j%2==0 and 2 or 12,s.x,s.y,0,-90+19*j)
        b.sign,b.life,b.track=d*side(j),109,flame
    end
end
function A.fox(s,t)
    local p=t%270
    if p%135==0 then fox(s,side(p/135)) end
    if p%54==31 then aimed(s,'grain_b',12,11,13,2.79) end
end

function A.mill(s,t)
    local p=t%312
    if p<=180 and p%9==0 then
        for d=-1,1,2 do
            for i=0,4 do
                local a=i*72+d*(p*1.14+26*sn(p*2))
                local b=shot(s,'grain_a',d==1 and 2 or 12,104*d,114,2.01,a)
                bend(b,-d*.62,77)
            end
        end
    end
    if p==48 or p==192 then flock(s,p==48 and 1 or -1) end
    if p==224 or p==250 then aimed(s,'arrow_small',14,9,11,3.1) end
end

function A.equinoxFall(s,t)
    local p=t%360
    local d=side(math.floor(t/360))
    if p%120==0 then maple(s,(p/120-1)*107*d,112,d) end
    if p%36==18 then
        for i=-4,4 do leaf(s,i*42,204,t+43*i,.3*d) end
    end
    if t>=720 and (p==35 or p==207) then flock(s,p==35 and d or -d) end
    if t>=1440 and p==125 then fox(s,d) end
end
return A,function(t,w) return w*sn(.75*t)*cs(.25*t),99+17*cs(1.5*t) end
end
