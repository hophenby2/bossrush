-- 空中钟楼、火山兽与掌机。背景里的轨道和预警只读攻击状态，不在绘制回调里推进时钟。
return function(P,actors,scenes,base,art)
local tint,quad,facet,line=P.tint,P.quad,P.facet,P.line
local glow,disk,oval=P.glow,P.disk,P.oval

local function box(x,y,w,h,c,a)
    tint('white',c,a)
    RenderRect('white',x-w*.5,x+w*.5,y+h*.5,y-h*.5)
end
local function bar(x,y,u,v,w,c,a)
    tint('white',c,a)
    line(x,y,u,v,w)
end
local function spark(x,y,w,h,c,a)
    tint('white',c,a)
    quad(x-w,y,x,y+h,x+w,y,x,y-h)
end

-- 云铎的长短针绕判定中心运行，城垛下两翼逐片开合。
local function spire(x,y,h,r)
    box(x,y+h/2,2*r,h,0xffedc7)
    box(x+r*.55,y+h/2,r*.9,h,0xc48553)
    facet(0x32d6c0,x-r-2,y+h,x+r+2,y+h,x,y+h+2*r+4)
    facet(0x126189,x,y+h,x+r+2,y+h,x,y+h+2*r+4)
    box(x,y+h,2*r+4,2,0xffce63)
    box(x-1,y+h-5,2,5,0x12435f)
    disk(x,y+h+2*r+4,1.7,0xffeead)
end
function actors.aerie(x,y,t)
    glow(x,y,58,0x5ce5f2,180)
    for d=-1,1,2 do
        for i=0,3 do
            local a=25-12*i+10*sin(2.6*t-14*i)
            local X=x+d*(49-4*i)*cos(a)
            local Y=y+(49-4*i)*sin(a)
            facet(0xffe5a0,x+15*d,y+6-i*4,X,Y,x+19*d,y-5-i*4)
            facet(0x57c9ce,x+17*d,y-i*4,X,Y,x+19*d,y-5-i*4)
        end
        bar(x+16*d,y-14,x+16*d,y-25,1.4,0xf9bc43)
        spark(x+16*d,y-26,3.5,5,0x93f4fa)
        spire(x+16*d,y+4,14+d*3,4)
    end
    spire(x,y+8,18,7)
    bar(x,y+42,x,y+52,1.1,0xfcdf7d)
    facet(0xff6b51,x,y+52,x+13,y+51+2*sin(3*t),x,y+46)
    facet(0x683f41,x-25,y-5,x+25,y-5,x,y-28)
    facet(0xd58a4b,x-25,y-5,x-4,y-5,x,y-28)
    box(x,y-5,53,3,0xfcc764)
    disk(x,y,18.5,0xc47a37)
    disk(x,y,16.5,0xffde89)
    disk(x,y,14,0x143653)
    for i=1,12 do
        local a=30*i
        bar(x+10.5*cos(a),y+10.5*sin(a),x+13*cos(a),y+13*sin(a),1.4,0xffedc2)
    end
    for i=1,2 do
        local a=i==1 and 90-.2*t or 90-2.4*t
        bar(x,y,x+(6+i*2)*cos(a),y+(6+i*2)*sin(a),1.7,0xfffae6)
    end
    disk(x,y,2,0xffb835)
    spark(x,y-27+2*sin(t*2.2),5,9,0x33e1e4)
    spark(x,y-26+2*sin(t*2.2),2,5,0xe4fcff)
end

base.aerie=0x10243e
local function island(x,y,r,t)
    facet(0x2b3a57,x-r,y,x+r,y,x+.21*r,y-1.04*r)
    facet(0x41536a,x-r,y,x,y,x+.21*r,y-1.04*r)
    box(x,y,2*r,4,0x488184)
    for i=-1,1 do
        local X=x+.51*i*r
        local h=r*(i==0 and 1.34 or .66)
        box(X,y+h/2+2,r*.28,h,0x607486)
        facet(0x29818e,X-r*.22,y+2+h,X+r*.22,y+2+h,X,y+2+h+.54*r)
        for j=1,3 do box(X,y+j*h/4,2,4,0xeabc76,131) end
    end
    for j=0,2 do
        local X=x-.43*r+4*j
        bar(X,y,X,y-171,3,0x61c8d8,54)
        local u=(t*.91+j*39)%147
        bar(X,y-u,X,y-u-19,1.4,0xb3f7ff,84)
    end
end
function scenes.aerie(t,last,s)
    glow(-62,203,313,last and 0x24a7ad or 0x3080b6,163)
    disk(-109,129,47,last and 0xbf9258 or 0x998764)
    for i=1,13 do
        local x=239-(53*i+t*.21)%478
        local y=161-i*26
        bar(x,y,x+56,y,1,0xadfaff,66)
    end
    -- 远处拱廊的尖塔在近景浮岛后方，拱洞透出天空。
    for i=-5,5 do
        local x,h=i*38,15+13*cos(53*i)
        local c=0x21415b
        box(x,-93,8,154,c)
        box(x,-42+(h+17)/2,14,h+17,c)
        facet(0x31566b,x-10,-25+h,x+10,-25+h,x,-9+h)
        box(x,-31+h,3,5,0xffca73,76)
        box(x+19,-45,39,6,c)
        for d=-1,1,2 do
            facet(c,x+3*d,-46,x+18*d,-46,x+3*d,-68)
        end
    end
    island(-146+10*sin(.32*t),32+8*sin(t*.8),35,t)
    island(139+7*sin(.28*t),76+11*sin(t*.66),43,t+81)
    for k=1,2 do
        tint('white',k==1 and 0x1c4260 or 0x132d4d)
        for j=0,8 do
            local x=(j*61-t*.096*k)%549-274
            local y=-48-k*69+19*cos(57*j)
            local u,v=x-57,y
            for i=1,11 do
                local X,Y=x-57*cos(i*180/11),y+47*sin(i*180/11)
                quad(u,v,X,Y,X,-224,u,-224)
                u,v=X,Y
            end
        end
    end
    if s and s.cables then
        for q=-1,1,2 do
            local b=s.cables[q]
            if not b.dead then
                local x,y=-168,178
                for j=1,28 do
                    local u=j/14-1
                    local X,Y=168*u,178-b.sag*(1-u*u)
                    bar(x,y,X,Y,1.4,0xffd887,154)
                    if j%2==0 then bar(X,Y,X,Y-18,1,0xffd887,99) end
                    x,y=X,Y
                end
            end
        end
    end
    if s and s.trains then
        tint('white',0x8ff2eb,88)
        for _,b in ipairs(s.trains) do
            if not b.dead then oval(0,108,119,36,b.bank,64,1.2) end
        end
    end
end

-- 玄武岩面甲的两半随呼吸张开。颚下尖齿和熔心始终指向场地下方。
function actors.volcano(x,y,t)
    local breath=1.7*sin(3*t)
    glow(x,y,63,0xff4311,189)
    for i=-4,4 do
        local h=25+11*cos(i*79+4*t)+15*cos(i*18)
        local u=x+7*i
        local X=u+5*sin(i*71+2*t)
        facet(0xf54023,u-8,y+3,u+8,y+3,X,y+h)
        facet(0xffac25,u-5,y+1,u+5,y+1,X,y+h*.71)
    end
    for d=-1,1,2 do
        local X=x+d*29
        facet(0x462538,x+12*d,y+7,X+6*d,y+9,X+12*d,y+40)
        facet(0xc35327,x+12*d,y+7,X+12*d,y+40,X,y+11)
        bar(X+12*d,y+40,X+5*d,y+10,2.3,0xffb353)
        facet(0xff5d18,x,y+28,X+6*d,y,x,y-33)
        facet(0x30152a,x,y+24,X+5*d,y,x,y-29)
        facet(0x56283d,x+2*d,y+19,X+4*d,y+14,x+22*d,y-1)
        facet(0x291827,x+7*d,y+8,X+4*d,y+14,x+20*d,y-6)
        facet(0xff470a,x+3*d,y-1,X,y+9,x+14*d,y-10)
        facet(0xffef7d,x+6*d,y-2,x+24*d,y+5,x+14*d,y-7)
        facet(0x31162b,x+13*d,y,x+17*d,y+1,x+15*d,y-5)
        local h=y-8+breath
        facet(0x672c30,x+4*d,h,X,h+7,x+15*d,h-19)
        facet(0x25162b,x+4*d,h,X+6*d,h+4,x+26*d,h-12)
        bar(X+5*d,h+4,x+26*d,h-12,2,0xff6b20)
        facet(0xffdb81,x+9*d,h-5,x+16*d,h-5,x+10*d,h-18)
        facet(0xff7f31,x+10*d,h-5,x+16*d,h-5,x+10*d,h-10)
        for i=0,2 do
            local u=(t+21*i)%64
            spark(X+d*10*sin(u*3),y+u*.79,1.6,3,0xff9b39,246-u*3)
        end
    end
    spark(x,y+12,8,13,0xa43020)
    spark(x,y+12,5,9,0xff8021)
    spark(x,y+12,2.6,6,0xffec81)
    spark(x,y-12,7,6,0x160e22)
    spark(x,y-21-breath,4,6,0xfa4818)
end

base.volcano=0x210f23
function scenes.volcano(t,last,s)
    glow(-39,64,278,0xe53c16,last and 191 or 144)
    -- 远景火山口、两侧岩脊与顺坡流动的熔岩。
    for i=1,17 do
        local h=(i*37+t*.39)%173
        local x=-47+.19*h+21*cos(i*32+h*.63)
        disk(x,71+h,13+h*.19,0x44202d,134)
    end
    for d=-1,1,2 do
        local X=-45+d*27
        tint('white',d==1 and 0x38192c or 0x4f1f2c)
        quad(-45,66,X,66,X+d*185,-75,-45,-75)
        for j=0,2 do
            local y=66
            local x=X-j*d*10
            for k=1,6 do
                local u=x+d*(20-6*j+12*sin(73*k+102*j+34*d))
                local v=y-21
                bar(x,y,u,v,6,0x842122)
                bar(x,y,u,v,2.4,0xe45520,130+52*sin(t*2.1-42*k))
                x,y=u,v
            end
        end
    end
    glow(-45,65,71,0xf86115,160)
    box(-45,66,54,5,0xd13e19)
    for i=1,15 do
        local u=(t*1.3+33*i)%88
        local x=-45+13*sin(i*61)+u*.29*cos(i*11)
        local y=66+u*(1.75-.02*u)
        bar(x,y,x+1,y+5,1.6,0xff9342,193-1.7*u)
    end
    for i=1,52 do
        local u=(t*.87+i*79)%251
        local x=(i*31%384)-192+12*cos(u+i*35)
        spark(x,u-97,1,2.8,0xff8337,84+56*cos(t*2+i*29))
    end
    box(0,-148,384,152,0x361528)
    for j=0,17 do
        local h=-75-8*j
        local x=(j*71+t*.22)%447-242
        bar(x,h,x+47,h,1.7,0xf04722,102)
    end
    for i=-7,7 do
        local x=i*31
        local h=-177+19*math.abs(i)+24*sin(73*i+136)
        box(x,(h-224)*.5,32,h+224,0x170f22)
        bar(x-15,h,x-15,-224,2,0x412031)
        bar(x+9,h+12,x+9,h-58,1.3,0x2f1931)
        facet(0x3c1e32,x-16,h,x+16,h,x+8,h+16)
        bar(x-16,h,x+8,h+16,1.8,0x883329)
    end
    if not s then return end
    for _,b in ipairs(s.vents or {}) do
        if not b.dead then
            local f=math.min(1,b.age/b.ignition)
            glow(b.x,b.y,26+31*f,0xff4910,113+91*f)
            tint('white',0xffaf54,184)
            oval(b.x,b.y,39-23*f,15-9*f,0,24,1.5)
        end
    end
    for _,b in ipairs(s.live) do
        if b.tx and not b.dead then
            local r=43-30*b.age/72
            tint('white',0xffbc61,187)
            oval(b.tx,b.ty,r,r,0,32,1.4)
            for d=-1,1,2 do
                line(b.tx+d*(r-5),b.ty,b.tx+d*(r+4),b.ty,2)
                line(b.tx,b.ty+d*(r-5),b.tx,b.ty+d*(r+4),2)
            end
        end
    end
end

-- 老式掌机的液晶面孔和按键逐帧变化，边角只使用整数步阶。
function actors.retro(x,y,t)
    glow(x,y,53,0x405fff,151)
    for d=-1,1,2 do
        local u=x+21*d
        box(u,y-11,13,35,0x251742)
        box(u,y-10,10,31,d==1 and 0xea457c or 0x30c6eb)
        box(u,y-26,7,8,0x8e62ac)
        box(u,y-32,4,4+5*math.abs(sin(t*7)),0xffbe46)
        local lift=math.floor(4*sin(4*t))
        for i=0,2 do
            local X=u+d*(8+i*5)
            local Y=y+2+3*i+lift
            box(X,Y,6,16-4*i,0x82dfff)
            box(X,Y-5+2*i,6,5,0x4087d4)
        end
    end
    local j=math.floor(4*sin(2*t))
    bar(x+11,y+20,x+11+j,y+32,3,0xffda8e)
    box(x+11+j,y+34,9,7,0xff395d)
    box(x+10+j,y+36,4,2,0xffc3a6)
    box(x,y,44,49,0x3e2675)
    box(x,y+1,48,39,0x3e2675)
    box(x,y+2,40,44,0xc59be9)
    box(x,y+3,44,36,0xeacafa)
    box(x,y+3,38,40,0xffefdb)
    box(x,y+7,38,23,0x65388d)
    box(x,y+8,34,20,0x140e34)
    local blink=t%149>141
    for d=-1,1,2 do
        box(x+d*8,y+10,4,blink and 2 or 7,0x48ffde)
        box(x+d*5,y+6,2,3,0x48ffde)
        box(x+d*12,y+5,4,2,0xff70b1)
    end
    box(x,y+4,9,2,0x48ffde)
    box(x-10,y-11,11,4,0x342348)
    box(x-10,y-11,4,11,0x342348)
    box(x+8,y-13,5,5,0xed2965)
    box(x+15,y-10,5,5,0x425be1)
    box(x+(t%36<18 and 8 or 15),y-(t%36<18 and 12 or 9),3,2,0xffb1e9)
end

local colors={[2]=0xff4567,[4]=0xf16aff,[6]=0x707aff,[8]=0x24dcff,[10]=0x55ef67,[12]=0xffed42,[14]=0xff923e,[16]=0xf4f7ff}
function art.tile(x,y,color,alpha)
    box(x,y,12,12,0x160f32,alpha)
    box(x,y,10,10,colors[color],alpha)
    box(x,y+4,10,1.6,0xffffff,alpha*.9)
    box(x-4,y,1.6,8,0xffffff,alpha*.63)
    box(x,y-4,10,2,0x2c103e,alpha*.54)
    box(x+2,y+1,3,3,0xfffcca,alpha*.75)
    tint('white',0xffffff)
end
base.retro=0x100e2d
local function portal(x,y,c,t)
    for j=0,3 do
        local a=t*2+90*j
        box(x+18*cos(a),y+18*sin(a),4,4,c,170)
    end
    for d=-1,1,2 do
        box(x+13*d,y,2,18,c,171)
        box(x+10*d,y-10,4,4,c,157)
        box(x+10*d,y+10,4,4,c,157)
    end
    box(x,y+12,16,2,c,180)
    box(x,y-12,16,2,c,180)
end
function scenes.retro(t,last,s)
    glow(94,138,219,0x6541c5,last and 154 or 96)
    for i=1,62 do
        local x=math.floor((i*149)%384)-192
        local y=math.floor((41*i-t*(.16+.045*(i%4)))%448)-224
        local a=97+48*cos(3*t+37*i)
        box(x,y,2,2,0x83b6ff,a)
        if i%5==0 then box(x,y,6,2,0x83b6ff,a);box(x,y,2,6,0x83b6ff,a) end
    end
    -- 像素行星的环带在球面前后分两层。
    for k=-1,1,2 do
        for i=0,23 do
            local a=(i*7.5+5)*(k==1 and -1 or 1)
            local u,v=72*cos(a),16*sin(a)
            box(99+math.floor(.94*u-.34*v),122+math.floor(.34*u+.94*v),10,6,0x744688)
        end
        if k==-1 then
            for i=-7,7 do
                local w=6*math.floor(math.sqrt(64-i*i))
                box(99,122+6*i,2*w,6,i>0 and 0x4d5299 or 0x332979)
                if i%3==1 then box(99,122+6*i,2*w,4,0x663889) end
            end
        end
    end
    for k=1,2 do
        local c=k==1 and 0x292459 or 0x1a173d
        for i=0,26 do
            local x=(i*16-math.floor(t*.078*k))%432-216
            local h=math.floor(3*sin(i*26)+2*cos(i*53)+math.abs(i-13)*.28)*9-61*k-63
            box(x,(h-224)/2,16,h+224,c)
            box(x,h,16,3,k==1 and 0x453093 or 0x23516b)
        end
    end
    if not s then return end
    local b=s.rally
    if b and not b.dead then
        for d=-1,1,2 do
            box(173*d,b.y,5,55,d>0 and 0xf276b5 or 0x55d5ee,185)
            box(170*d,b.y,2,49,0xdcecff,172)
        end
    end
    if s.phase.attack=='warp' then
        for d=-1,1,2 do
            local c=d>0 and 0x36dbff or 0xff62c9
            portal(153*d,37,c,t)
            portal(-153*d,148,c,-t)
        end
    end
end
end
