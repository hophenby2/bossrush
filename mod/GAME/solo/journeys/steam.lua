-- 铜鸣。白汽缓慢散开，黄铜件沿机构脱离，红色标记锅炉压力。
return function(E)
local shot,aimed,fan,ring=E.shot,E.aimed,E.fan,E.ring
local bend,suspend,side,cs,sn=E.bend,E.suspend,E.side,E.cs,E.sn
local A={}

function A.stoke(s,t)
    local p=t%180
    if p<=110 and p%10==0 then
        local d=side(p/10)
        for i=-6,6 do
            local b=shot(s,'grain_b',i%2==0 and 14 or 2,s.x+d*48,s.y-17,2.44+.38*cs(3*p+27*i),90+d*(49+10*i))
            b.gravity=.047
        end
    end
    if p==66 or p==123 or p==147 then aimed(s,'ball_mid_c',16,7,15,2.76) end
end

-- 两个八齿轮的节圆在中线相切，右轮比左轮错半齿。外缘按齿序拆散。
local function mesh(_,b,n)
    local a=b.start+b.omegaGear*n
    local r=b.r*sn(math.min(40,n)*2.25)
    b.x,b.y=b.cx+r*cs(a),101+r*sn(a)
    b.a=a
    if n==b.loose then
        b.track,b.a,b.v,b.gravity=nil,a+68*b.sign,1.92,.016
    end
end
local function gears(s,d)
    s.gears={}
    for q=-1,1,2 do
        local cx=64*q
        local sign=d*q
        for i=0,7 do
            for j=0,3 do
                local high=j==1 or j==2
                local b=shot(s,high and 'ball_mid' or 'ball_mid_c',high and 14 or (q==1 and 8 or 16),cx,101,0,0)
                b.cx,b.sign,b.r,b.omegaGear=cx,sign,high and 71 or 56,.94*sign
                b.start=i*45+11.25*(j-1.5)+(q==1 and 22.5 or 0)
                b.loose,b.track=94+5*((i*sign+2)%8),mesh
                if b.loose==129 and j==1 then s.gears[q]=b end
            end
        end
    end
end
function A.gears(s,t)
    if t%234==0 then gears(s,side(math.floor(t/234))) end
    if t%39==19 then aimed(s,'grain_a',12,9,14,2.55) end
end

-- 相邻活塞到达下止点的时间相差 24 帧，同一列的铆钉依次弹出。
local function hammer(_,b,n)
    local a=math.min(n,b.stop)*180/b.stop
    b.y=156+14*b.row-96*(.5-.5*cs(a))
    if n==b.stop then
        b.track,b.a,b.v=nil,-90+b.sign*(11+9*b.row),2.51
    end
end
local function pistons(s,d)
    for j=-4,4 do
        local q=side(j)*d
        for i=0,3 do
            local b=shot(s,i==0 and 'ball_mid' or 'grain_b',q==1 and 14 or 8,40*j,156+i*14,0,-90)
            b.sign,b.stop,b.row,b.track=q,45+12*q+3*i,i,hammer
        end
    end
end
function A.pistons(s,t)
    if t%60==0 then pistons(s,side(math.floor(t/60))) end
    if t%90==34 then aimed(s,'star_small',16,11,12,2.78) end
end

-- 压力表从低压扫向红区。指针到达刻度时才释放对应的蒸汽束。
local function vent(s,b,n)
    if n==b.tick then
        for i=-2,2 do
            local c=shot(s,'grain_a',b.color,b.x,b.y,2.48+.12*i,-90+12*i-b.x*.29)
            bend(c,b.sign*.39,68)
        end
        b.dead=true
    end
end
local function dial(s,d)
    s.gauge={}
    for i=0,18 do
        local a=180-i*10
        local b=shot(s,'ball_mid_c',i>=14 and 2 or (i>=8 and 14 or 8),d*140*cs(a),58+128*sn(a),0,0)
        b.sign,b.tick,b.track=d,31+6*i,vent
        s.gauge[i+1]=b
    end
end
function A.pressure(s,t)
    local p=t%222
    if p==0 then dial(s,side(math.floor(t/222))) end
    if p==54 or p==102 then aimed(s,'ellipse',16,9,14,2.43) end
    if p==139 or p==153 or p==167 then
        ring(s,0,58,'ball_small',p==153 and 2 or 14,32,p*.39,1.82+.023*(p-139))
    end
end

local function whistle(s,d)
    local x=155*d
    local a=E.aim(s,x,139)
    for j=-10,10 do
        local b=shot(s,'grain_a',j%2==0 and 16 or 8,x,139,2.21+.34*cs(j*26),a+j*9)
        bend(b,d*.41,53)
    end
end
function A.whistle(s,t)
    local p=t%180
    if p%90<=48 and p%12==0 then whistle(s,side(math.floor(t/90))) end
    if p==55 or p==143 then aimed(s,'ball_mid',14,7,14,2.75) end
end

-- 飞锤加速时离轴距离增大，达到最大张角后逐渐收回。
local function revolve(s,b,n)
    local f=sn(n*.9)
    local r=28+101*f
    local a=n*1.6+.013*n*n
    b.x,b.y=b.sign*r*cs(a),57+64*f+b.sign*r*.32*sn(a)
    if n%5==0 then
        for q=-1,1,2 do
            local c=shot(s,'ball_small',b.color,b.x,b.y,1.84,90*q)
            suspend(c,16,41+10*q,2.12,-90+q*18-b.sign*39*sn(a))
        end
    end
    if n==50 or n==150 then fan(s,'arrow_small',16,b.x,b.y,2.76,E.aim(s,b.x,b.y),9,12) end
end
function A.governor(s,t)
    local p=t%258
    if p==0 then
        s.weights={}
        for d=-1,1,2 do
            local b=shot(s,'ball_big',d==1 and 14 or 8,d*28,57,0,0)
            b.sign,b.track,b.life=d,revolve,201
            s.weights[d]=b
        end
    end
    if p%86==34 then ring(s,s.x,s.y,'grain_b',12,28,p,2.12) end
end

local function elbow(_,b,n)
    b.y=198-3.4*n
    if n==b.corner then
        b.track,b.v,b.a=nil,2.62,-90+b.sign*64
        bend(b,-b.sign*.87,82)
    end
end
function A.valves(s,t)
    local p=t%192
    if p<=132 and p%6==0 then
        for j=-3,3 do
            local d=side(j+math.floor(p/36))
            local b=shot(s,'arrow_small',d>0 and 14 or 8,j*48,198,0,-90)
            b.sign,b.track,b.corner=d,elbow,28+11*side(j)+math.floor(7*sn(p*4))
        end
    end
    if p%64==51 then aimed(s,'ball_mid_c',16,9,12,2.76) end
end

-- 两枚梭子往返三次，留下的经纬线以相反次序解开。
local function weave(s,b,n)
    local a=2.5*n
    b.x,b.y=b.sign*161*cs(a),115+b.sign*43*sn(4*a)
    if n%3==0 then
        local c=shot(s,'grain_b',b.color,b.x,b.y,0,-90)
        suspend(c,1,56+math.floor(22*b.sign*cs(a)),2.29,-90+28*b.sign*sn(2*a))
        bend(c,-b.sign*.27,48)
    end
end
function A.loom(s,t)
    local p=t%252
    if p==0 then
        for d=-1,1,2 do
            local b=shot(s,'ball_big',d>0 and 4 or 8,161*d,115,0,0)
            b.sign,b.track,b.life=d,weave,217
        end
    end
    if p%42==24 then aimed(s,'grain_a',14,11,12,2.72) end
end

-- 烟囱是母弹，轮下的火星与车顶的白烟都随车产生。
local function locomotive(s,b,n)
    b.x=b.sign*(2.16*n-186)
    if n%6==0 then
        local c=shot(s,'ball_mid_c',16,b.x,b.y,2.42,90+31*b.sign)
        suspend(c,33,72,2.04,-90-b.sign*27*cs(n*3))
    end
    if n%15==0 then
        local x=b.x-32*b.sign
        for j=-3,3 do
            local c=shot(s,'grain_b',j%2==0 and 14 or 2,x,b.y-32,2.26,90+14*j+24*b.sign)
            c.gravity=.044
        end
    end
end
local function engine(s,d)
    local b=shot(s,'ball_big',14,-186*d,148,0,0)
    b.sign,b.track,b.life=d,locomotive,173
    s.engine=b
end
function A.express(s,t)
    local p=t%288
    local d=side(math.floor(t/288))
    if p==0 then engine(s,d) end
    if p==56 or p==182 then pistons(s,p==56 and d or -d) end
    if p==139 or p==162 or p==221 then whistle(s,d) end
    if p%72==34 then aimed(s,'star_small',8,9,13,2.53) end
end
function A.industry(s,t)
    local p=t%360
    local d=side(math.floor(t/360))
    if p==0 then engine(s,d) end
    if p==182 or p==211 or p==240 then whistle(s,d) end
    if p%60==21 then aimed(s,'grain_a',8,11,12,2.61) end
    if t>=720 and (p==72 or p==272) then pistons(s,p==72 and d or -d) end
    if t>=1440 and p==156 then gears(s,d) end
end
return A,function(t,w) return w*sn(t*.88),100+16*cs(t*1.76)+4*sn(t*3.52) end
end
