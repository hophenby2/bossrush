-- 「春江花月夜」一张耐久卡，联与联之间不清场。月行与景物只用本卡的首发时钟。
return function(E)
local P=dofile('mod/GAME/solo/river/score.lua')
local F=dofile('mod/GAME/solo/river/figures.lua')(E)
local shot,fan,ring,aim=E.shot,E.fan,E.ring,E.aim
local cs,sn,side,bend=E.cs,E.sn,E.side,E.bend
local floor,abs=math.floor,math.abs
local scenes={}

-- 月沿上三十粒明珠随月升落。只在换联时补齐已消掉的珠子，未消掉的珠子保留弹龄。
local function orbit(s,b,n)
    local x,y,r=P.moon(s.t)
    local a=b.index*12+.24*s.t
    b.x,b.y=x+r*cs(a),y+r*sn(a)
    local k,p=P.clock(s.t)
    if n==0 then return end
    if k==5 then
        if p%53==12 then
            local d=side(floor(p/53))
            local c=shot(s,'grain_a',b.color,b.x,b.y,2.39,a+d*19)
            bend(c,d*.35,70)
        end
    elseif k==18 and p>=225+3*b.index then
        b.track,b.v,b.a,b.gravity=nil,1.85,a,.029
    elseif p%84==24 and b.index==(floor(s.t/84)*7)%30 then
        -- 月光追人，先记下发射时的自机方向。空中孤月、卷帘与鱼雁各有独立节拍。
        if k==12 or k==14 or (k==18 and p>240) then return end
        local d=side(k)
        local heading=aim(s,b.x,b.y)
        for j=-4,4 do
            local c=shot(s,'grain_b',j==0 and 14 or 16,b.x,b.y,2.62-.07*abs(j),heading+j*13)
            if k==7 or k==13 or k==16 then bend(c,d*j*.11,63) end
        end
    end
end
local function moon(s,t)
    s.rim=s.rim or {}
    for i=0,29 do
        local old=s.rim[i+1]
        if not old or old.dead then
            local b=shot(s,i%3==0 and 'ball_mid_c' or 'ball_small',i%3==0 and 14 or 16,0,0,0,0)
            b.index,b.track,b.life=i,orbit,P.duration-t
            orbit(s,b,0)
            s.rim[i+1]=b
        end
    end
end

-- 潮头从水平线升起，银边随波错位。浪隙在左右两岸间来回移动。
local function swell(_,b,n)
    b.x=b.cx+9*sn(3*n+b.phase)
    b.y=b.cy-1.92*n+15*sn(3.2*n+b.phase)
end
scenes[1]=function(s,p)
    if p%48==0 then
        local gap=102*sn(1.16*p)
        for i=-10,10 do
            if abs(i*19-gap)>32 then
                local b=shot(s,'ball_mid_c',i%4==0 and 16 or 8,0,0,0,-90)
                b.cx,b.cy,b.phase,b.track=19*i,31+math.min(116,p*.63),24*i+p,swell
                swell(s,b,0)
            end
        end
    end
end

-- 月的倒影在水面由点展成椭圆，前后两侧的波纹以不同的速度传向江岸。
local function ripple(_,b,n)
    b.x=b.cx+b.d*23*sn(1.4*n)+(20+1.07*n)*cs(b.phase)
    b.y=b.cy-1.98*n+(6+.42*n)*sn(b.phase)
end
local function reflection(s,x,y,d)
    for i=0,31 do
        local a=11.25*i
        local b=shot(s,'ball_small',i%4==0 and 14 or 16,x+20*cs(a),y+6*sn(a),0,-90)
        b.cx,b.cy,b.phase,b.d=x,y,a,d
        b.track=ripple
    end
end
scenes[2]=function(s,p)
    if p%54==0 then reflection(s,118*cs(p*1.38),76+34*sn(p*1.54),side(p/54)) end
end

-- 江道的两岸共用随水位平移的曲线，横向的摆动从上游逐点传来。
local function stream(s,b,n)
    b.y=207-2.31*n
    b.x=b.dx+83*sn(1.32*s.t-1.88*n)+14*sn(n*3.4)
    b.a=-90+19*cs(1.32*s.t-1.88*n)
end
scenes[3]=function(s,p)
    if p%7==0 then
        for d=-1,1,2 do
            local b=shot(s,'grain_a',d==1 and 8 or 16,0,0,0,0)
            b.dx,b.track=54*d,stream
            stream(s,b,0)
        end
    end
    if p<=312 and p%24==0 then
        local i=p/24
        local d=side(i)
        local inner=i%4<2
        F.flower(s,d*(inner and 52 or 124),(inner and 109 or 66)+12*sn(p*2.4),d,false)
    end
end

-- 霜从斜上方飘来，白沙先在两岸弯成沙洲，再顺浅滩逐粒流走。
scenes[4]=function(s,p)
    if p%16==0 and p<313 then
        for j=-2,2 do
            local b=shot(s,'grain_b',16,75*j+31*sn(p*4+j*91),198,2.11+.31*cs(p+j*57),-90+32*cs(1.74*p+j*24))
            bend(b,side(j)*.27,95)
        end
    end
    if p==88 or p==183 or p==278 then
        local d=p==183 and -1 or 1
        for i=-13,13 do
            local x=84*d+8*i
            local y=46+23*sn(i*12)-.26*i*i
            local b=shot(s,'ball_small',i%3==0 and 14 or 16,x,y,0,0)
            E.suspend(b,1,59+3*i*d,1.98,-90+33*sn(i*9)-16*d)
        end
    end
end

-- 第五联只留一轮明月。外圈由月缘母弹发射，内圈从月心穿出来。
scenes[5]=function(s,p)
    if p==105 or p==211 or p==317 then
        local x,y=P.moon(s.t)
        ring(s,x,y,'ball_mid_c',14,36,p*.38,2.09)
    end
end

local function question(s,x,y,d)
    local mx,my=P.moon(s.t)
    for i=1,13 do
        local f=i/14
        local b=shot(s,'grain_a',i%2==0 and 14 or 16,mx+(x-mx)*f,my+(y-my)*f+22*sn(f*180),0,-90)
        E.suspend(b,1,26+4*(d==1 and i or 14-i),2.19,-90+d*(i-7)*10)
    end
end
scenes[6]=function(s,p)
    if p==0 or p==206 then
        local d=p==0 and -1 or 1
        F.traveller(s,d*108,22,-d,133)
    end
    if p%206==42 or p%206==106 then
        local d=p<206 and -1 or 1
        question(s,d*108,71,p%206==42 and d or -d)
    end
    if p%69==33 then reflection(s,96*side(floor(p/69)),11,side(floor(p/69))) end
end
scenes[7]=function(s,p)
    if p%49==0 and p<343 then
        local i=p/49
        F.traveller(s,47*(i-3),54+23*cs(60*i),side(i),105)
    end
    if p%98==22 then
        local x,y=P.moon(s.t)
        for i=0,29 do
            local a=i*12+p*.36
            local b=shot(s,'ball_small',14,x+32*cs(a),y+32*sn(a),1.86,a)
            b.gravity=.011
        end
    end
end

local function current(s,b,n)
    local a=2.34*n+b.phase
    b.x=b.cx+49*sn(a)+b.dx*sn(n*.82)
    b.y=b.cy-n*2.24
    b.a=-90+42*cs(a)
end
local function river(s,p,petals)
    if p%10==0 then
        for j=-2,2 do
            local x=j*73+17*cs(p*.91)
            local b=shot(s,petals and 'grain_a' or 'grain_b',petals and 4 or (j%2==0 and 8 or 16),x,201,0,-90)
            b.cx,b.cy,b.dx,b.phase,b.track=x,201,petals and 31 or 12,p*.45+9*j,current
            current(s,b,0)
        end
    end
end
scenes[8]=function(s,p)
    river(s,p,false)
    if p==60 or p==210 then F.traveller(s,-141,48,1,96) end
end
scenes[9]=function(s,p)
    if p==0 or p==191 then F.cloud(s) end
    if p>=48 and p%48==0 then
        local i=p/48
        F.maple(s,side(i)*(74+38*cs(74*i)),side(i))
    end
end

-- 隔江相望。舟从左出，月楼在右；后半联船离岸，楼檐自下而上卸落。
scenes[10]=function(s,p)
    if p==0 then F.boat(s,-142,22,1,1,216) end
    if p==52 then F.tower(s,106,28) end
    if p%78==42 then reflection(s,-132+p*.6,-3,1) end
    if p==238 then question(s,106,98,-1) end
end

-- 妆镜绕自己的轴转动。打到镜面上的光珠随镜面转向分成七路，镜座比镜沿晚落。
local function reflected(s,b,n)
    b.x=b.cx+b.dx*n
    b.y=b.cy+b.dy*n
    if n==42 then
        local a=-90+47*sn(2*s.t)
        fan(s,'grain_a',14,b.x,b.y,2.44,a,7,12)
        b.dead=true
    end
end
local function mirror(s)
    local put=F.sheet(s,74,62,function(g,n,b)
        return g.x+b.u*(cs(2.4*n)-1),g.y,0
    end)
    for j=0,23 do
        local a=15*j
        put(42*cs(a),42*sn(a),'ball_mid_c',j%2==0 and 8 or 16,208+2*j,2.05,-90+69*cs(a),a)
    end
    local foot=F.sheet(s,74,4)
    for j=-5,5 do foot(j*11,0,'grain_b',14,251+4*j,2.35,-90+12*j,0) end
    for i=1,2 do foot(0,i*9,'ball_small',14,242+i*11,2.47,-90+i*13) end
end
scenes[11]=function(s,p)
    if p==0 then mirror(s);F.sleeve(s,147,16,-1,174) end
    if p<=210 and p%24==0 then
        local x,y=P.moon(s.t)
        local b=shot(s,'ball_mid',14,x,y,0,-90)
        b.cx,b.cy,b.dx,b.dy,b.track=x,y,(74-x)/42,(62-y)/42,reflected
    end
    if p==191 or p==285 then question(s,74,62,side(p)) end
end

-- 珠帘先收向门楣，停一拍后相邻两股向相反方向展开。杵落在砧上，余波向两侧回卷。
local function curtains(s,d)
    local put=F.sheet(s,0,185,function(g,n,b)
        local y=math.min(n,68)
        return g.x,g.y-b.h*.92*sn(90*y/68),0
    end)
    for j=-4,4 do
        for i=1,7 do
            local q=d*side(j)
            put(33*j,-15*i,'ball_small',i==7 and 14 or 8,90+6*(7-i)+j*d*4,
                2.23,-90+q*(5+4*i))
        end
    end
end
local function beat(s,b,n)
    b.y=137-107*(n/44)^2
    if n==44 then
        for d=-1,1,2 do
            for j=0,8 do
                local c=shot(s,'grain_b',16,b.x,b.y,2.41,-90+d*(8+13*j))
                bend(c,-d*.72,87)
            end
        end
        b.dead=true
    end
end
scenes[12]=function(s,p)
    if p==0 or p==184 then curtains(s,p==0 and 1 or -1) end
    if p%62==38 then
        local x=side(floor(p/62))*85
        local put=F.sheet(s,x,20)
        for i=-3,3 do put(i*10,0,'grain_b',14,50+3*i,2.27,-90+16*i,0) end
        shot(s,'ball_big',16,x,137,0,-90).track=beat
    end
end

local function letter(_,b,n)
    local f=n/129
    b.x=b.d*144*cs(180*f)
    b.y=76+62*sn(180*f)+b.d*16*sn(720*f)
    if n==129 then
        b.track,b.v,b.a=nil,2.65,-90+b.d*(42+32*sn(b.phase))
    end
end
scenes[13]=function(s,p)
    if p==0 or p==194 then
        F.traveller(s,-144,24,1,136)
        F.sleeve(s,144,24,-1,136)
    end
    if p<=278 and p%9==0 then
        for d=-1,1,2 do
            local b=shot(s,'grain_a',d==1 and 14 or 8,d*144,76,0,90)
            b.d,b.phase,b.track=d,p*2.7,letter
            bend(b,-d*.32,213)
        end
    end
    if p%96==47 then
        for d=-1,1,2 do question(s,d*144,76,d) end
    end
end

scenes[14]=function(s,p)
    if p<=264 and p%44==0 then
        local d=p<=132 and 1 or -1
        F.goose(s,-148*d,177-31*(p%132/44),d)
    end
    if p%83==11 then
        local d=side(floor(p/83))
        F.fish(s,-d*96,d)
    end
end
scenes[15]=function(s,p)
    if p<=300 and p%36==0 then
        F.flower(s,136*sn(2.25*p+68),148+19*sn(1.6*p),side(p/36),true)
    end
    if p==90 then F.boat(s,133,17,-1,.65,160) end
end
scenes[16]=function(s,p)
    river(s,p,true)
    if p%76==18 then
        local x,y=P.moon(s.t)
        reflection(s,x*.81,y-58,1)
    end
end

-- 两地的山脊先后崩散，海雾中留下一对向远处收拢、向玩家张开的岸线。
local function headland(s,d)
    local put=F.sheet(s,d*122,52)
    for i=-8,8 do
        local h=72-7*abs(i)+18*cs(i*49)
        if d==1 then h=26+17*sn(i*31) end
        put(i*8,h,'grain_a',8,112+5*i*d,2.24,-90-35*d+6*i,35*side(i))
        if i%2==0 then
            for j=0,2 do put(i*8,h-11-10*j,'ball_small',16,129+4*i*d-8*j,1.91,-90-34*d+11*i) end
        end
    end
end
local function road(s,b,n)
    local a=.92*s.t+1.28*n
    b.y=143-2.31*n
    b.x=89*sn(a)+b.d*(17+.44*n)
    b.a=-90+54*cs(a)
end
scenes[17]=function(s,p)
    if p==7 or p==128 then headland(s,p==7 and -1 or 1) end
    if p%5==0 then
        for d=-1,1,2 do
            local b=shot(s,'grain_b',d==1 and 16 or 8,0,0,0,-90)
            b.d,b.track=d,road
            road(s,b,0)
        end
    end
    if p%52==16 then
        local x=141*side(floor(p/52))
        for j=-6,6 do
            local b=shot(s,'ball_small',16,x,119,2.01,-90-x*.29+j*11)
            bend(b,-side(floor(p/52))*.43,63)
        end
    end
end
scenes[18]=function(s,p)
    if p==0 or p==92 then
        local d=p==0 and 1 or -1
        F.boat(s,-159*d,42-p*.44,d,.65,152)
    end
    if p==20 or p==133 then F.tree(s,p==20 and -1 or 1,p==133) end
    if p==57 or p==156 or p==201 then reflection(s,68*sn(p*2),1,side(p)) end
    if p==205 then
        for d=-1,1,2 do F.flower(s,123*d,96,d,true) end
    end
end

local function perform(s,t)
    if t>=P.duration then return end
    local k,p=P.clock(t)
    if p==0 then moon(s,t) end
    scenes[k](s,p)
end
return {river=perform},function() return 0,116 end
end
