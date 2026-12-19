return function(E)
local shot,fan,aimed,ring=E.shot,E.fan,E.aimed,E.ring
local bend,suspend,aim,side,cs,sn=E.bend,E.suspend,E.aim,E.side,E.cs,E.sn
local A={}

-- 书脊固定，两页上的文字从内侧向外翻落。
function A.pages(s,t)
    local p=t%180
    if p<108 and p%9==0 then
        local u=.5-.5*cs(p*1.8)
        for d=-1,1,2 do
            for j=0,5 do
                local a=-90+d*(13*j+32*u-11)
                local b=shot(s,'grain_b',d>0 and 14 or 4,s.x+74*d*u,s.y-32*sn(180*u),2.03+.12*j,a)
                bend(b,-d*.48,71)
            end
        end
    end
    if p==113 or p==145 then aimed(s,'ball_mid',12,7,14,2.76) end
end

-- 车轮上两颗星沿摆线滚动。最低点甩出的金粉比轮轴早落。
local function wheel(s,b,n)
    local a=n*4.6+b.phase
    b.x=b.sign*(-181+n*2.16+27*sn(a))
    b.y=102+27*cs(a)+16*sn(1.91*n)
    if n%6==0 then
        for d=-1,1,2 do
            local b1=shot(s,'star_small',b.color,b.x,b.y,1.74,-90+d*32+b.sign*26*cs(a))
            b1.gravity=.008
        end
    end
end
local function coach(s,d)
    for i=0,1 do
        local b=shot(s,'star_big',i==0 and 14 or 12,-181*d,102+27*side(i),0,0)
        b.track,b.phase,b.life,b.sign=wheel,180*i,169,d
    end
end
function A.carriage(s,t)
    local p=t%232
    if p==0 then coach(s,side(math.floor(t/232))) end
    if p%58==40 then ring(s,s.x,s.y,'ball_small',4,26,p*1.4,1.94) end
end

function A.feather(s,t)
    local p=t%156
    if p<114 and p%6==0 then
        local x=138*sn(3.1*p-90)*side(math.floor(t/156))
        for j=-3,3 do
            local b=shot(s,'grain_a',j==0 and 12 or 16,x,135+32*sn(p*7),2.57,-90+j*15+29*cs(p*3))
            bend(b,side(math.floor(t/156))*.45,59)
        end
    end
    if p==80 or p==127 then aimed(s,'ball_mid_c',4,9,13,2.37) end
end

-- 城垛从左右向中央逐级搭起，六颗星为一级，先筑好的台阶先松动。
local function stair(s,k,d)
    local x=d*(166-32*k)
    local y=68+k*21
    for i=0,5 do
        local b=shot(s,'ball_mid_c',d==1 and 4 or 8,x-i*d*6,y,0,-90)
        suspend(b,1,68+i*3,2.08,-90+d*(i*6-24))
    end
    local crown=shot(s,'star_big',12,x,y+14,0,0)
    suspend(crown,1,94,2.55,-90+20*d)
end
function A.castle(s,t)
    local p=t%240
    if p<=80 and p%16==0 then
        for d=-1,1,2 do stair(s,p/16,d) end
    end
    if p%48==28 then aimed(s,'grain_b',14,13,12,2.59) end
end

function A.chimes(s,t)
    local p=t%180
    if p<144 and p%8==0 then
        local a=-90+61*sn(p*2.5)
        local x,y=139*cs(a),210+139*sn(a)
        fan(s,'grain_a',p<72 and 12 or 4,x,y,2.36,a,7,14)
        if p%36==0 then ring(s,x,y,'ball_small',16,24,p,1.93) end
    end
    if p==77 or p==152 then aimed(s,'star_big',14,5,18,2.7) end
end

-- 蔷薇瓣沿螺线长出，外瓣最早离枝。
local function unfold(_,b,n)
    local r=b.radius*sn(math.min(n,55)*90/55)
    local a=b.theta+b.sign*n*.56
    b.x,b.y=b.cx+r*cs(a),b.cy+r*sn(a)
    b.a=a
    if n==b.open then
        b.track,b.v,b.a,b.gravity=nil,1.66,a+b.sign*42,.017
    end
end
local function rose(s,x,y,d)
    for i=0,47 do
        local a=i*37.5
        local b=shot(s,'grain_a',i%3==0 and 2 or 4,x,y,0,a)
        b.cx,b.cy,b.sign,b.theta=x,y,d,a
        b.radius,b.open,b.track=11+i*1.21,111-i,unfold
    end
end
function A.rose(s,t)
    local p=t%264
    if p%88==0 then rose(s,103*(p/88-1),112,side(math.floor(t/88))) end
    if p%66==44 then
        for d=-1,1,2 do
            local x=156*d
            fan(s,'grain_b',10,x,128,2.48,aim(s,x,128),7,15)
        end
    end
end

function A.rhyme(s,t)
    local p=t%192
    if p%48==0 or p%48==12 or p%48==30 then
        local a=aim(s,s.x,s.y)
        for i=-7,7 do
            local b=shot(s,'ball_small',p%48==30 and 14 or 8,s.x,s.y,2.66,a+11*i)
            if p%48~=30 then suspend(b,28,54-p%48,2.1,b.a+side(i)*9) end
        end
    end
end

-- 发条兵横走、下跳、换向，各排严格错开半拍。
local function march(_,b,n)
    local k=(n-1)%48
    local d=side(math.floor((n-1)/48))*b.sign
    if k<18 then
        b.x=b.x+2.35*d
        b.a=d>0 and 0 or 180
    else
        b.y=b.y-2.94
        b.a=-90
    end
end
function A.toys(s,t)
    local p=t%240
    if p%24==0 then
        local d=side(p/24)
        for i=-7,7 do
            if (i+2*p/24)%5~=0 then
                local b=shot(s,'arrow_small',d>0 and 2 or 8,21*i-21*d,205,0,-90)
                b.track,b.sign=march,d
            end
        end
    end
    if p==64 or p==153 or p==204 then aimed(s,'star_small',12,11,11,2.74) end
end

-- 十二响钟声间依次落星，第四响时马车再度经过。
function A.midnight(s,t)
    local p=t%300
    if p<216 and p%18==0 then
        local a=90-p*30/18
        local x,y=108*cs(a),105+82*sn(a)
        for i=-6,6 do
            local b=shot(s,'star_small',i%2==0 and 12 or 4,x,y,2.34,-90+13*i)
            bend(b,-.51*sn(a),63)
        end
    end
    if p==54 then coach(s,side(math.floor(t/300))) end
    if p==217 or p==248 then aimed(s,'ellipse',8,9,14,2.84) end
end

function A.epilogue(s,t)
    local p=t%360
    local d=side(math.floor(t/360))
    if p%120==0 then rose(s,101*(p/120-1)*d,121,d) end
    if p%60==24 then aimed(s,'star_small',12,11,12,2.49) end
    if t>=720 and p==55 then coach(s,d) end
    if t>=1440 and p>=162 and p<=242 and (p-162)%16==0 then
        for q=-1,1,2 do stair(s,(p-162)/16,q) end
    end
end
return A,function(t,w) return w*sn(.96*t),100+16*cs(1.92*t)+6*sn(2.88*t) end
end
