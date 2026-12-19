-- 在局部坐标中排弹。轮廓上的每一点都是普通敌弹，随形运动后各自离开。
return function(E)
local shot,cs,sn=E.shot,E.cs,E.sn
local F={}
local function follow(s,b,n)
    local g=b.figure
    local x,y,a=g.x,g.y,0
    if g.motion then x,y,a=g.motion(g,n,b) end
    b.x,b.y=x+b.u*cs(a)-b.h*sn(a),y+b.u*sn(a)+b.h*cs(a)
    b.a=a+b.slant
    if n==b.loose then
        b.track,b.figure=nil,nil
        b.a,b.v=b.heading,b.speed
        if b.burst then b.burst(s,b,n) end
    end
end
local function draw(s,g,u,h,style,color,delay,v,a,tilt)
    local b=shot(s,style,color,g.x+u,g.y+h,0,0)
    b.figure,b.u,b.h,b.slant=g,u,h,tilt or -90
    b.loose,b.speed,b.heading=delay,v,a
    b.track=follow
    follow(s,b,0)
    return b
end
local function sheet(s,x,y,motion)
    local g={x=x,y=y,motion=motion}
    return function(...) return draw(s,g,...) end
end
F.sheet=sheet

-- 五瓣花，两侧花瓣先后脱落。落花一联的花心入水后发出一圈涟漪。
local function bloom(g,n)
    return g.x+12*sn(n*1.6),g.y+n*g.drop,g.spin*n+g.seed
end
local function touch(s,b)
    for i=0,17 do
        local a=i*20
        shot(s,'ball_small',i%2==0 and 8 or 16,b.x,b.y,1.74+.39*cs(2*a),a)
    end
    b.dead=true
end
function F.flower(s,x,y,d,fall)
    local g={x=x,y=y,motion=bloom,spin=d*.51,seed=x*.7,drop=fall and -1.12 or -.14}
    local time=fall and 113 or 72
    local core=draw(s,g,0,0,'ball_mid',14,time,2.32,-90+d*22)
    if fall then core.burst=touch end
    for i=0,4 do
        for j=-1,1 do
            local a=72*i+16*j
            local r=j==0 and 24 or 14
            local delay=time+7*j+3*i
            local b=draw(s,g,r*cs(a),r*sn(a),'grain_a',j==0 and 4 or 16,delay,
                1.69+.13*j,-90+68*cs(a+g.seed+g.spin*delay),a)
            b.gravity=fall and .013 or .008
            E.bend(b,-d*.32,delay+53)
        end
    end
end

-- 斗笠、披风、手杖由三组不同步的弹组成。
function F.traveller(s,x,y,d,delay)
    local put=sheet(s,x,y)
    put(0,30,'ball_mid',14,delay+33,2.43,-90+12*d)
    for j=-2,2 do
        put(j*7,44-4*math.abs(j),'grain_b',16,delay+26+2*j,2.19,-90+23*j, -24*j)
    end
    for q=-1,1,2 do
        for i=1,4 do
            put(q*(3+i*2),28-i*8,'ball_small',8,delay+4*(4-i),2.14,-90+q*(10+i*8))
        end
    end
    for i=0,3 do put(d*(17+i),22-i*9,'grain_b',14,delay+2*i,2.52,-90+d*(6+9*i),-86) end
end

-- 镜边人。发髻向后斜挑，长袖落向镜台，裙摆从内向外分三拍散开。
function F.sleeve(s,x,y,d,delay)
    local put=sheet(s,x,y)
    put(0,33,'ball_mid',14,delay+28,2.33,-90+23*d)
    put(-6*d,42,'ball_mid_c',4,delay+32,2.2,-90-29*d)
    for j=-1,1 do put(-d*(8+8*j),43+3*j,'grain_b',14,delay+30+4*j,2.18,-90+31*j,-18*d) end
    for i=0,3 do
        put(d*(4+6*i),23-3*i,'grain_a',16,delay+6*i,2.52,-90+d*(17+8*i),-20*d)
        put(-7*d,24-7*i,'ball_small',4,delay+5*i,2.08,-90-d*(35-10*i))
    end
    for i=-2,2 do
        put(i*8,7-3*math.abs(i),'grain_a',4,delay+5*math.abs(i),2.19,-90+i*25,-90+23*i)
    end
end

local function sail(g,n)
    return g.x+g.d*g.speed*n,g.y+6*sn(n*2.6),5*sn(n*2.6+90)
end
local function bow(s,b)
    E.fan(s,'grain_a',8,b.x,b.y,2.25,E.aim(s,b.x,b.y),7,14)
end
function F.boat(s,x,y,d,scale,delay)
    local g={x=x,y=y,d=d,motion=sail,speed=scale<1 and .92 or .59}
    local function bead(u,h,style,c,t,a,tilt)
        return draw(s,g,d*u*scale,h*scale,style,c,delay+t,2.07,-90+d*a,tilt)
    end
    for j=-6,6 do
        local b=bead(9*j,math.max(math.abs(j)-3,0)^2,'grain_b',16,3*(j+6),j*8,0)
        if j==6 then b.burst=bow end
    end
    for j=-3,3 do bead(j*9,-9,'ball_small',8,3*(j+3),9*j) end
    if scale<1 then
        bead(-6,14,'ball_mid',14,36,-9)
        for j=-1,1 do bead(j*10-6,26-3*math.abs(j),'grain_b',14,42,j*20,0) end
    else
        for i=1,7 do bead(-9,i*10,'grain_b',14,40+3*i,-7*i) end
        for j=1,6 do
            bead(-9+(7-j)*6,j*10,'grain_b',16,46+3*j,j*10,120)
        end
        for j=1,4 do bead(j*8-9,10,'ball_small',8,37+3*j,8*j) end
        bead(-31,12,'ball_mid',14,28,-12)
        for j=-1,1 do bead(j*7-31,21-3*math.abs(j),'grain_b',14,36+j*2,j*20,0) end
    end
end
function F.tower(s,x,y)
    local put=sheet(s,x,y)
    for k=0,1 do
        for i=-5,5 do
            local z=math.abs(i)
            put(i*(10-k),48+51*k+3*math.max(0,z-3)^2+5*math.max(0,3-z),
                'grain_a',k==1 and 14 or 8,141+k*39-4*z,2.06,-90+11*i,0)
        end
        for q=-1,1,2 do
            for i=0,3 do
                put(q*(31-7*k),i*11+51*k,'grain_b',16,100+51*k+6*i,2.41,-90+q*(12+i*10))
            end
        end
    end
    for i=-2,2 do put(i*9,72,'ball_mid_c',14,158+i*3,2.31,-90+22*i) end
end

-- 云卷、枫叶。
local function floating(g,n)
    return g.x+1.19*n,g.y+9*sn(1.8*n),0
end
function F.cloud(s)
    local put=sheet(s,-131,66,floating)
    for i=-7,7 do put(i*8,0,'grain_b',8,159-5*i,2.02,-90+7*i,0) end
    for j=-1,1 do
        local r=j==0 and 25 or 14
        for i=0,6 do
            local a=30*i
            put(j*38+r*cs(a),9+r*sn(a),'ball_small',16,171-22*j+4*i,2.12,-90+53*cs(a))
        end
    end
end
function F.maple(s,x,d)
    local put=sheet(s,x,175,function(g,n)
        return g.x+18*d*sn(2.3*n),g.y-1.03*n,d*47*sn(2.3*n)
    end)
    for i=-2,2 do
        local a=90+i*39
        for j=1,3 do
            local r=j*(10-math.abs(i)*1.5)
            put(r*cs(a),r*sn(a),'grain_a',j==3 and 14 or 2,106+6*i-3*j,2.02,-90+24*i+6*d*j,a)
        end
    end
    for j=0,2 do put(0,-9*j,'grain_b',14,88+6*j,2.51,-90+d*11*j) end
end

-- 雁翼上下拍动，羽尖逐一脱落。鱼脊在抛物线上滞后，鱼尾最后入水。
function F.goose(s,x,y,d)
    local put=sheet(s,x,y,function(g,n,b)
        return g.x+d*1.63*n,g.y-0.34*n+math.abs(b.u)*.34*sn(6*n),0
    end)
    put(0,0,'ball_mid_c',14,147,2.56,-90+24*d)
    for q=-1,1,2 do
        for j=1,5 do
            local angle=-90+q*(12+j*10)
            local b=put(j*q*9,-j*6,'grain_a',16,144-j*11,2.11,angle,-q*32)
            E.bend(b,-q*.48,b.loose+67)
        end
    end
end
function F.fish(s,x,d)
    local put=sheet(s,x,1,function(g,n,b)
        local t=math.max(0,n+b.u*d*.48)
        return g.x+1.52*d*t,g.y+.037*t*(104-t),d*(53-t)
    end)
    local head=put(0,0,'ball_mid',14,104,0,0)
    head.burst=touch
    for j=1,7 do
        local b=put(-7*j*d,0,'grain_a',j%2==1 and 8 or 16,104+4*j,2.06,-90+d*(8*j-31))
        b.slant=d==1 and 0 or 180
    end
    for q=-1,1,2 do put(-54*d,9*q,'grain_a',14,135,2.32,-90+q*51,48*q) end
end

-- 末联江树。枝头先摇，花雨沿枝梢向根部逆次松动。
function F.tree(s,d,second)
    local put=sheet(s,d*154,-12,function(g,n,b)
        return g.x+.073*b.h*sn(3*n+b.h),g.y,0
    end)
    for j=0,10 do
        put(-d*(j*3+5*sn(j*34)),j*12,'grain_b',14,206-5*j,2.13,-90-d*(19+3*j),103*d)
    end
    for j=1,5 do
        local q=j%2==1 and -d or d
        local len=q==-d and 8 or 5
        for i=1,len do
            local u=-d*6*j+q*9*i
            local h=22*j+8*i-.71*i*i
            local n=203+6*j-10*i
            put(u,h,'grain_b',i<=3 and 8 or 16,n,1.92,-90+5*q*i,0)
            if i>=4 then
                local b=put(u,h+10+5*sn(90*i),'grain_a',second and 14 or 4,n-12,1.74,-90-d*55+q*17*sn(44*i),48*i)
                E.bend(b,d*.52,n+42)
            end
        end
    end
end
return F
end
