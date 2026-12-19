-- 独立的 60 Hz 攻击时钟。位置使用宿主上正坐标，角度用度。
-- 母弹和普通弹共用生存表；母弹被清除后不再留下子弹。
local M={}
local function cs(a) return math.cos(math.rad(a)) end
local function sn(a) return math.sin(math.rad(a)) end
local function aim(s,x,y) return math.deg(math.atan2(s.py-y,s.px-x)) end
local function side(n) return n%2==0 and 1 or -1 end
local function shot(s,style,color,x,y,v,a)
    local b={style=style,color=color,x=x,y=y,v=v,a=a,age=0,life=540}
    s.live[#s.live+1]=b
    s.spawned=s.spawned+1
    return b
end
local function fan(s,style,color,x,y,v,a,count,step)
    for j=0,count-1 do
        shot(s,style,color,x,y,v,a+(j-(count-1)*.5)*step)
    end
end
local function aimed(s,style,color,n,step,v)
    fan(s,style,color,s.x,s.y,v,aim(s,s.x,s.y),n,step)
end
local function bend(b,turn,duration)
    b.omega,b.turnTime=turn,duration
    return b
end
-- 先减速至静止，停留后以新的角度和末速放出。等待期仍有碰撞。
local function suspend(b,brake,delay,v,a)
    b.brake,b.release,b.initial,b.target,b.outAngle=brake,delay,b.v,v,a
    return b
end
local function ring(s,x,y,style,color,n,a,v)
    for j=0,n-1 do shot(s,style,color,x,y,v,a+j*360/n) end
end
local attacks={}

-- 澜灯。两层浪头向相反方向弯曲，下一组与前一组错半格。
function attacks.swell(s,t)
    local p=t%168
    if p<84 and p%14==0 then
        local k=p/14
        for j=-8,8 do
            local a=-90+10*j+5*(k%2)
            local v=1.95+.38*cs(j*38+k*48)+.09*k
            bend(shot(s,'grain_a',k%2==0 and 8 or 6,s.x,s.y,v,a),side(k)*.32,54)
        end
    elseif p==96 or p==108 then
        aimed(s,'ball_mid',16,5,13,p==96 and 2.7 or 2.35)
    end
end

-- 每颗水母沿正弦曲线下潜，脉冲时向外打开伞缘，向后拖出成对的触须。
local function jelly(s,b,n)
    b.x=b.cx+28*sn(n*2.3+b.phase)
    b.y=183-n*1.26+9*sn(4*n)
    if n<=192 and n%48==12 then
        for j=-6,6 do
            local a=-90+j*13
            local drop=shot(s,'ball_small',8,b.x,b.y,2.5+.5*cs(j*25),a)
            drop.gravity=.009
        end
    end
    if n%10==0 and n<182 then
        for d=-1,1,2 do
            suspend(shot(s,'grain_b',16,b.x+d*10,b.y,.7,90+d*22),18,48,1.95,-90+d*14)
        end
    end
end
function attacks.medusa(s,t)
    local p=t%264
    if p<=80 and p%40==0 then
        local i=p/40-1
        local x=i*109*side(math.floor(t/264))
        local b=shot(s,'ball_big',6,x,183,0,0)
        b.cx,b.phase,b.track,b.life=x,0,jelly,224
    end
    if p==130 or p==202 then aimed(s,'ellipse',4,7,16,2.6) end
end

-- 两岸擦过的水流先平行，向内弯，再从间断处穿出。
function attacks.undertow(s,t)
    local p=t%126
    if p<90 and p%6==0 then
        for d=-1,1,2 do
            local a=-90-49*d+12*sn(3*t+d*55)
            for j=0,2 do
                local y=186-25*j-22*sn(2*t)
                bend(shot(s,'grain_b',d==1 and 8 or 6,185*d,y,2.8,a),d*.73,92)
            end
        end
    end
    if p%42==18 then aimed(s,'ball_mid_c',16,7,15,2.3) end
end

-- 围绕两个定点收卷，锁定半径后从切线甩出。
local function spiral(_,b,n)
    local r=12+.5*n
    local a=b.phase+b.sign*2.9*n
    b.x,b.y=b.cx+r*cs(a),b.cy+r*sn(a)
    b.a=a+b.sign*77
    if n==84 then
        b.track=nil
        b.v=1.95
        b.gravity=.012
    end
end
function attacks.whirlpool(s,t)
    local p=t%236
    if p<156 and p%6==0 then
        for d=-1,1,2 do
            local x,y=96*d,82+d*19*sn(1.5*t)
            for j=0,2 do
                local a=j*120-d*p*1.8
                local b=shot(s,'grain_a',d>0 and 8 or 4,x+12*cs(a),y+12*sn(a),0,a)
                b.cx,b.cy,b.phase,b.sign,b.track=x,y,a,d,spiral
            end
        end
    end
    if p==110 or p==132 then
        ring(s,s.x,s.y,'ball_mid',16,24,p==110 and 0 or 7.5,2.05)
    end
end

-- 终潮：月珠下沉，每隔一段距离结出六颗潮泡。下一轮月珠换边，旧泡继续上浮再回落。
local function moon(s,b,n)
    b.x=b.cx+37*sn(n*1.75)*b.sign
    b.y=184-n*1.35
    if n<=180 and n%30==10 then
        for j=0,5 do
            local a=j*60+n*1.5
            local pearl=suspend(shot(s,'ball_mid',8,b.x,b.y,2.4,a),20,79,1.5,a)
            pearl.gravity=.014
        end
    end
end
function attacks.moonsea(s,t)
    local p=t%312
    if p==0 or p==72 then
        local sign=side(math.floor(t/312))*(p==0 and 1 or -1)
        local b=shot(s,'ball_big',16,sign*104,184,0,-90)
        b.cx,b.track,b.sign,b.life=b.x,moon,sign,235
    end
    if p<150 and p%9==0 then
        local a=64*sn(1.14*p)
        for d=-1,1,2 do
            for j=0,2 do
                local b=shot(s,'grain_a',j==1 and 8 or 6,s.x,s.y,2.1+j*.24,-90+d*(a+4*j))
                b.gravity=.009
            end
        end
    end
    if p==184 or p==206 or p==228 then aimed(s,'ellipse',4,9,14,2.5) end
    if t>=312 and p%78==50 then
        ring(s,s.x,s.y,'ball_small',16,28,t*.23,1.32)
    end
end

-- 星衡。两色旋臂在转向前后交错，中心每轮移动到另一侧。
function attacks.pinwheel(s,t)
    local p=t%204
    if p<156 and p%5==0 then
        local sign=side(math.floor(t/204))
        for j=0,5 do
            local a=sign*(p*1.35+15*sn(p*2.3))+60*j
            bend(shot(s,'star_small',j%2==0 and 12 or 4,s.x,s.y,1.9+.35*sn(3*p),a),sign*.34,80)
        end
    end
    if p==68 or p==152 then aimed(s,'star_big',14,5,21,2.45) end
end

-- 双星共享一条椭圆轨道，两个弹环错半格，停顿后分别向内外偏转。
local function binaryStar(s,b,n)
    local a=b.phase+1.5*n
    b.x,b.y=s.x+108*cs(a),s.y+53*sn(a)
    if n%24==0 then
        local offset=b.phase==0 and 0 or 11.25
        for j=0,15 do
            local theta=22.5*j+offset+a*.25
            local r=shot(s,'star_small',b.color,b.x,b.y,2.9,theta)
            suspend(r,22,46,1.65,theta+(b.phase==0 and 20 or -20))
        end
    end
end
function attacks.binary(s,t)
    local p=t%288
    if p==0 then
        for i=-1,1,2 do
            local b=shot(s,'star_big',i>0 and 12 or 4,s.x+108*i,s.y,0,0)
            b.phase,b.track,b.life=i>0 and 0 or 180,binaryStar,241
        end
    end
    if p==66 or p==174 then aimed(s,'grain_b',16,11,8,3.15) end
end

-- 彗核飞过弧线，留下两种不同延迟的尾迹。母弹被消除时尾迹发射同步停止。
local function comet(s,b,n)
    b.a=b.a-.64*b.sign
    b.x,b.y=b.x+b.v*cs(b.a),b.y+b.v*sn(b.a)
    if n%4==0 then
        for d=-1,1,2 do
            local a=b.a+90*d
            local tail=shot(s,'star_small',d>0 and 6 or 16,b.x,b.y,1.45,a)
            suspend(tail,17,d==1 and 42 or 62,1.85,-90+b.sign*20+d*9)
        end
    end
end
local function launchComet(s,d,y)
    local b=shot(s,'star_big',14,-d*201,y,4.05,d>0 and 22 or 158)
    b.sign,b.track=d,comet
end
function attacks.comet(s,t)
    local p=t%174
    if p==0 or p==56 then
        launchComet(s,side(math.floor(t/174))*(p==0 and 1 or -1),p==0 and 129 or 65)
    end
    if p%58==28 then ring(s,s.x,s.y,'grain_a',12,24,t*.4,2.24) end
end

-- 七曜依次亮起。每条星链由七颗静止星组成，按相反的次序逐段脱落。
function attacks.chart(s,t)
    local p=t%270
    local sign=side(math.floor(t/270))
    if p<=72 and p%12==0 then
        local i=p/12
        local x=-156+52*i
        local y=74+57*sn(60*i+sign*34)
        local node=shot(s,'star_big',12,x,y,0,-90)
        suspend(node,1,149-i*16,1.8,-90+sign*(i-3)*6)
        if i~=0 then
            local y0=74+57*sn(60*(i-1)+sign*34)
            for j=1,7 do
                local f=j/8
                local star=shot(s,'star_small',4,x-52+52*f,y0+(y-y0)*f,0,0)
                suspend(star,1,129-12*i-3*j,1.48+.08*j,-90+sign*27*cs(37*(i+f)))
            end
        end
        for j=-4,4 do
            bend(shot(s,'grain_a',16,x,y,2.35,-90+j*16),sign*.3,58)
        end
    end
    if p>=126 and p<=210 and p%14==0 then
        aimed(s,'star_small',14,7,12,2.9)
    end
end

-- 超新星先展开多层空心星壳，停顿后内外两层向相反方向旋出。
function attacks.nova(s,t)
    local p=t%336
    if p<=54 and p%18==0 then
        local k=p/18
        local sign=side(k)
        for j=0,35 do
            local a=10*j+5*k+17*math.floor(t/336)
            local speed=4.7-.75*k+1.1*cs(5*a)
            local b=shot(s,'star_small',sign>0 and 12 or 4,s.x,s.y,speed,a)
            suspend(b,42,108-p+6*k,1.8+k*.17,a+sign*44)
            bend(b,-sign*.45,76)
        end
    end
    if p>=128 and p<248 and p%6==2 then
        for j=0,7 do
            shot(s,'grain_b',16,s.x,s.y,2.15,45*j+1.3*p)
        end
    end
    if p==236 or p==258 then aimed(s,'star_big',14,7,15,2.6) end
    if t>=336 and (p==54 or p==194) then
        launchComet(s,side(math.floor(t/336))*(p==54 and 1 or -1),128)
    end
end

-- 玄羽。左右笔锋对向弯折，两色都能命中自机。
local function ink(sign) return sign>0 and 16 or 15 end
function attacks.brush(s,t)
    local p=t%180
    if p<120 and p%10==0 then
        for d=-1,1,2 do
            local x=s.x+d*(22+24*sn(2*p))
            for j=0,5 do
                local a=-90+d*(10*j+31*sn(2.5*p)-18)
                bend(shot(s,'grain_b',ink(d),x,s.y,2+.09*j,a),-d*.35,68)
            end
        end
    end
    if p==138 then aimed(s,'ball_mid',ink(side(math.floor(t/180))),9,12,2.55) end
end

-- 折纸鹤先维持雁阵下滑，翼尖先行，两翼向内折，再错开散去。
local function wing(_,b,n)
    local q=math.max(0,math.min(1,(n-50+2*math.abs(b.i))/45))
    b.x=b.cx+b.i*(12-8*q)+b.sign*.26*n
    b.y=b.cy-1.58*n+math.abs(b.i)*(8-14*q)
    if n==96 then
        b.v,b.a,b.track=2.25,-90+b.i*7+b.sign*10,nil
    end
end
local function crane(s,d,x,y)
    for i=-7,7 do
        local b=shot(s,i==0 and 'ball_mid' or 'grain_a',ink(d),x+12*i,y+8*math.abs(i),0,-90)
        b.i,b.sign,b.cx,b.cy,b.track=i,d,x,y,wing
    end
end
function attacks.crane(s,t)
    local p=t%228
    if p%38==0 then
        local d=side(p/38)
        crane(s,d,-d*(53+42*sn(t*1.1)),168)
    end
    if p%76==22 then
        local d=side(math.floor(p/76))
        for j=0,19 do
            bend(shot(s,'ball_small',ink(d),s.x,s.y,1.75,j*18+p),d*.62,112)
        end
    end
end

-- 棋盘按列交替放行；同色隔列错开，不在玩家附近凭空生成。
function attacks.stones(s,t)
    local p=t%224
    if p<120 and p%16==0 then
        local row=p/16
        for i=-7,7 do
            if (i+2*row+math.floor(t/224))%5~=0 then
                local d=side(i+row)
                local b=shot(s,'ball_mid_c',ink(d),i*25,205,3.2,-90)
                suspend(b,45,60+(d==1 and 0 or 39),1.85,-90+d*14)
            end
        end
    end
    if p==140 or p==164 or p==188 then
        aimed(s,'grain_b',ink(side(math.floor(p/24))),9,12,2.9)
    end
end

-- 一对镜像发射点共用瞄准快照。先射的实弹转向，迟到的倒影沿直线穿过。
local function mirrors(s,t)
    local p=t%192
    if p%48==0 then
        local d=side(math.floor(t/192))
        local x=114*d*cs(p*.7)
        local y=113+36*sn(p*2)
        s.mirror={x=x,y=y,a=aim(s,x,y),sign=d}
    end
    local m=s.mirror
    local k=p%48
    if k==0 or k==8 or k==16 then
        for j=-7,7 do
            bend(shot(s,'grain_a',ink(m.sign),m.x,m.y,2.7,m.a+10*j+.18*k),m.sign*.52,64)
        end
    elseif k==24 or k==32 then
        fan(s,'ball_small',ink(-m.sign),-m.x,m.y,2.15,180-m.a,15,10)
    end
end
function attacks.reflection(s,t)
    mirrors(s,t)
    if t%96==44 then aimed(s,'ball_mid',16,3,20,2.35) end
end

-- 两仪沿同一圆周相隔半圈，两色交替停住、放出。第二轮加入折纸鹤。
local function twin(s,b,n)
    local a=b.phase+n*1.5
    b.x,b.y=s.x+71*cs(a),s.y+71*sn(a)
    if n%8==0 then
        for j=-2,2 do
            local theta=a+90+j*17
            local drop=shot(s,'grain_b',b.color,b.x,b.y,2.4,theta)
            suspend(drop,26,b.color==16 and 41 or 65,1.85,-90+j*28+28*sn(a))
        end
    end
end
function attacks.equinox(s,t)
    local p=t%300
    if p==0 then
        for d=-1,1,2 do
            local b=shot(s,'ball_big',ink(d),s.x+d*71,s.y,0,0)
            b.phase,b.track,b.life=d==1 and 0 or 180,twin,241
        end
    end
    if p==88 or p==184 or p==244 then
        local a=aim(s,s.x,s.y)
        for j=0,27 do
            shot(s,'ball_mid_c',ink(side(j)),s.x,s.y,2.05,a+360*j/28)
        end
    end
    if t>=300 and (p==15 or p==148) then
        local d=p==15 and 1 or -1
        crane(s,d,-60*d,168)
    end
end

local function move(s,b)
    local n=b.age+1
    b.age=n
    if n>=b.life then b.dead=true;return end
    if b.track then
        b.track(s,b,n)
    else
        local k=n-(b.release or 0)
        if b.release then
            if n<=b.brake then b.v=b.initial*(b.brake+1-n)/b.brake
            elseif k<0 then b.v=0
            elseif k==0 then b.v,b.a=b.target,b.outAngle end
        end
        if b.omega and k>0 and k<=b.turnTime then b.a=b.a+b.omega end
        if b.gravity and k>0 then b.fall=(b.fall or 0)+b.gravity end
        b.x=b.x+b.v*cs(b.a)
        b.y=b.y+b.v*sn(b.a)-(b.fall or 0)
    end
    if math.abs(b.x)>224 or math.abs(b.y)>272 then b.dead=true end
end

-- 各战都从 (0,116) 起步。纸鹤在两侧停驻，轮到下一组笔画时再换边。
local motion={}
function motion.tide(t,w)
    return w*sn(t*.78),104+12*cs(t*1.42)
end
function motion.orbit(t,w)
    return w*sn(t*.92),95+21*cs(t*.92)
end
function motion.ink(t,w)
    local u=math.floor(t/120)
    local f=math.min(t%120/52,1)
    local prev=u==0 and 0 or -side(u)*w
    return prev+(side(u)*w-prev)*(.5-.5*cs(180*f)),116-19*sn(180*f)
end
-- 各战只定义发射器与 Boss 运动，弹龄、停放和退场共用一个时钟。
local emit={shot=shot,fan=fan,aimed=aimed,ring=ring,bend=bend,suspend=suspend,
    aim=aim,side=side,cs=cs,sn=sn}
local function register(folder,key)
    local patterns,position=dofile('mod/GAME/solo/'..folder..'/'..key..'.lua')(emit)
    motion[key]=position
    for id,attack in pairs(patterns) do
        assert(not attacks[id],'发射器重名 '..id)
        attacks[id]=attack
    end
end
for _,key in ipairs({'spring','summer','autumn','winter'}) do register('seasons',key) end
for _,key in ipairs({'cloud','fantasy','fable'}) do register('dreams',key) end
for _,key in ipairs({'neon','egypt','candy'}) do register('wonders',key) end
for _,key in ipairs({'aerie','volcano','retro'}) do register('frontiers',key) end
for _,key in ipairs({'steam','voyage','park'}) do register('journeys',key) end
register('river','river')
function M.new(phase)
    return {t=-1,x=0,y=116,phase=phase,attack=assert(attacks[phase.attack]),
        position=assert(motion[phase.key]),live={},spawned=0}
end
function M.step(s,px,py)
    s.t=s.t+1
    local t=s.t
    s.px,s.py=px,py
    local amplitude=s.phase.normal and 66 or 39
    s.x,s.y=s.position(t,amplitude)
    -- 本帧新建的弹保留出生点，到下一拍才运动。原地压缩时保持母弹顺序。
    local list=s.live
    local first=#list
    local kept=0
    for i=1,first do
        local b=list[i]
        if not b.dead then move(s,b) end
        if not b.dead then kept=kept+1;list[kept]=b end
    end
    s.attack(s,t)
    local total=#list
    for i=first+1,total do
        kept=kept+1
        list[kept]=list[i]
    end
    for i=kept+1,total do list[i]=nil end
    return total-first
end
return M
