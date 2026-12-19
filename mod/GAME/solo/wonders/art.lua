-- 发光面罩、圣甲虫胸针和兔子糖。菜单与战斗共用造型，所有坐标以判定中心为原点。
return function(P,actors,scenes,base)
local tint,quad,facet,line=P.tint,P.quad,P.facet,P.line
local glow,disk,oval=P.glow,P.disk,P.oval
local function rect(x1,y1,x2,y2,c,a)
    tint('white',c,a)
    RenderRect('white',x1,x2,y1,y2)
end
local function stroke(x,y,X,Y,w,c,a)
    tint('white',c,a)
    line(x,y,X,Y,w)
end
local function lens(x,y,w,h,angle,c)
    local ca,sa=cos(angle),sin(angle)
    local X,Y,U,V=x-w*ca,y-w*sa,x-w*ca,y-w*sa
    tint('white',c)
    for i=1,14 do
        local u,v=-w*cos(180*i/14),h*sin(180*i/14)
        local p,q=x+u*ca,y+u*sa
        local a,b=p-v*sa,q+v*ca
        local m,n=p+v*sa,q-v*ca
        quad(X,Y,a,b,m,n,U,V)
        X,Y,U,V=a,b,m,n
    end
end
local function diamond(x,y,w,h,c,a)
    tint('white',c,a)
    quad(x-w,y,x,y+h,x+w,y,x,y-h)
end

-- 耳机的音量条与耳侧的飘带以不同频率起伏，面罩在重拍眨眼。
function actors.neon(x,y,t)
    glow(x,y,57,0xb233ff,167)
    tint('white',0x6c42eb)
    oval(x,y,29,25,0,44,4)
    for d=-1,1,2 do
        local c=d==1 and 0xff399a or 0x3ffbff
        local u=x+d*23
        local tip=u+d*(4+2*sin(3*t))
        facet(c,x+d*8,y+17,tip,y+34,x+d*25,y+3)
        facet(0x301351,x+d*12,y+16,tip-d*2,y+27,x+d*23,y+6)
        stroke(u,y-6,x+11*d,y-25,4,c)
        stroke(x+11*d,y-25,x+d*24,y-29+3*sin(t*4),2,c)
        diamond(x+d*24,y-29+3*sin(t*4),2.4,4,0xfde5ff)
        for j=1,4 do
            local h=3+8*(.5+.5*sin(5*t+j*42+d*90))
            local X=x+d*(30+j*3.5)
            stroke(X,y-h,X,y+h,2,c)
        end
        lens(x+27*d,y,5.8,12,0,c)
        lens(x+27*d,y,3.3,9,0,0x35205b)
    end
    lens(x,y,27,19,0,0x531d8b)
    lens(x,y+1.5,26,17.5,0,0xd9dcff)
    lens(x,y+2,24,15.5,0,0x100f36)
    for d=-1,1,2 do
        local c=d==1 and 0xff58b4 or 0x65fcff
        local u=x+11*d
        local blink=math.min(1,math.abs(t%150-92)/5)
        glow(u,y+3,10,c,145)
        stroke(u-4,y+1,u,y+1+5*blink,2.6,c)
        stroke(u,y+1+5*blink,u+4,y+1,2.6,c)
        stroke(x,y-3,x+d*3,y-5,1.3,c)
        stroke(x+d*3,y-5,x+d*5,y-3,1.3,c)
        for j=0,2 do
            local X=x+d*(14+j*2.3)
            stroke(X,y-3,X-d,y-5,1,c)
        end
    end
    diamond(x,y-17,5,6,0x7123bf)
    diamond(x,y-17,2.8,3.2,0xffdff7)
end

base.neon=0x0c0926
function scenes.neon(t,last)
    glow(-83,78,211,last and 0xb01c73 or 0x9025b0,163)
    for i=1,40 do
        local x=(i*157-t*.08)%384-192
        disk(x,38+181*(i*71%101)/101,.95,0x6dfaff,105+46*sin(2*t+33*i))
    end
    -- 日轮下半段留出逐渐加宽的水平暗带。
    for i=0,31 do
        local u=1-i/16
        local a=65*math.sqrt(math.max(0,1-u*u))
        if i<=14 or i%2==1 then
            local b=65*math.sqrt(math.max(0,1-(u-1/16)^2))
            local y=158-65*i/16
            tint('white',0xa47054-math.min(83,3*i)*256+3*i)
            quad(-85-a,y,-85+a,y,-85+b,y-65/16,-85-b,y-65/16)
        end
    end
    for k=1,2 do
        for i=-9,9 do
            local x=24*i+11*k
            local h=70-39*k+(i*47+13*k)%73
            local c=(i+k)%2==0 and 0x2783b1 or 0xc737b0
            rect(x-11,h,x+11,-19,k==1 and 0x24204d or 0x100c2c)
            stroke(x-11,h,x+11,h,1.4,c,153)
            if i%3==1 then stroke(x+3,h,x+3,h+15,1.2,c,162) end
            for j=1,5 do
                if h-j*9>-15 then
                    stroke(x-7,h-j*9,x+3+(j%3)*2,h-j*9,2,c,80+32*sin(3*t+13*i+29*j))
                end
            end
        end
    end
    rect(-192,-15,192,-224,0x100d2b)
    tint('white',0x525cf6,99)
    for i=-11,11 do line(0,-15,63*i,-224,1) end
    for j=0,12 do
        local y=-15-209*((j+t/42)%13/13)^2
        stroke(-192,y,192,y,1.1,0x40dfff,66)
    end
    stroke(-192,-15,192,-15,1.8,0xe84dce,153)
end

-- 金边羽片以胸甲为轴扇动。两条前足托住额前的红日，躯干保持在判定中心。
function actors.egypt(x,y,t)
    local gold=0xffcd57
    glow(x,y+11,52,0xffac25,146)
    for d=-1,1,2 do
        local angle=10*sin(t*3.3)
        for i=0,6 do
            local a=angle-33+10*i
            local b=a+9
            local r=34+i*2.45
            local X,Y=x+d*(6+r*cos(a)),y+3+r*sin(a)
            local U,V=x+d*(6+(r+2)*cos(b)),y+3+(r+2)*sin(b)
            local u,v=x+8*d,y+4
            facet(gold,u,v,X,Y,U,V)
            facet(i%2==0 and 0x1aaaba or 0x2453a5,u,v,X-2*d,Y,U-2*d,V-1)
            stroke(u,v,X,Y,1,gold)
            stroke(X,Y,U,V,1.5,0xffde7a)
        end
        stroke(x+10*d,y+7,x+18*d,y+20,2.2,gold)
        stroke(x+18*d,y+20,x+10*d,y+29,2,gold)
        stroke(x+10*d,y-9,x+19*d,y-20,2.5,gold)
        stroke(x+19*d,y-20,x+16*d,y-28,2,gold)
        disk(x+16*d,y-28,2.1,0x51f4f2)
    end
    disk(x,y+26,11.5,gold)
    disk(x,y+26,9.4,0xd44c24)
    disk(x-2,y+28,6.6,0xff9e33)
    disk(x-4,y+30,2.7,0xffefa4)
    lens(x,y-3,15,21,0,gold)
    lens(x,y-3,13,19,0,0x182b62)
    for d=-1,1,2 do
        lens(x+6*d,y-6,5.7,12,-9*d,0x19c3ce)
        lens(x+5*d,y-8,4.4,10,-10*d,0x1464a3)
        stroke(x,y+5,x+12*d,y,1.6,gold)
        disk(x+5.5*d,y+10,2,0xffea8b)
    end
    stroke(x,y+4,x,y-22,1.5,gold)
    diamond(x,y-2,5,8,gold)
    diamond(x,y-2,3,5,0xf64130)
    diamond(x,y-24,3.6,6,gold)
end

base.egypt=0x20152c
function scenes.egypt(t,last,state)
    glow(91,40,328,0xcc602a,last and 164 or 130)
    disk(94,55,53,last and 0xb46132 or 0x995537)
    for i=0,12 do
        local a=15*i
        stroke(94+58*cos(a),55+58*sin(a),94+136*cos(a),55+136*sin(a),1,0xff9842,52)
    end
    for i=1,33 do
        local x=(53*i+.19*t)%388-194
        disk(x,12+209*(i*13%37)/37,1.1,0xffce72,97+44*sin(t+i*13))
    end
    rect(-192,8,192,-224,0x532d34)
    local function pyramid(x,y,h)
        facet(0x3d2236,x,y,x-h,y,x-h*.27,y+h)
        facet(0x814531,x,y,x+h,y,x-h*.27,y+h)
        facet(0xce8242,x-h*.42,y+h*.8,x-h*.016,y+h*.8,x-h*.27,y+h)
        for i=1,7 do
            local u=i*.1
            stroke(x-.27*h*u,y+h*u,x+h*(1-1.27*u),y+h*u,1,0x3d2133,96)
        end
    end
    pyramid(181,-3,92)
    pyramid(-96,-14,142)
    pyramid(47,-29,83)
    rect(-192,-28,192,-224,0x29223d)
    for i=0,51 do
        local y=-32-3.8*i
        local x=94+(8+i)*sin(i*41+1.2*t)
        stroke(x-9-i*.33,y,x+9+i*.33,y,2,0xd5693e,72+29*cos(2*t+i*33))
        local u=(i*117+t*.22)%430-234
        stroke(u,y,u+20+16*sin(i*16),y,1.5,0x5594af,64)
    end
    for d=-1,1,2 do
        local x=d*173
        local h=54+26*d
        tint('white',0x19162e)
        quad(x-8,h,x+8,h,x+14,-224,x-14,-224)
        facet(0x251b32,x-8,h,x+8,h,x,h+24)
        for j=0,6 do diamond(x,h-14-19*j,3,6,0xde8e4e,73) end
        stroke(x-8*d,h,x-14*d,-224,1.3,0x985429,140)
    end
    -- 秤杆仅作背景提示，悬链跟随真实母弹。消弹后不保留空秤盘。
    local pans=state and state.pans
    if pans then
        for d=-1,1,2 do
            local b=pans[d]
            if not b.dead then
                local x,y=b.x,b.y
                stroke(0,152,x,y+33,2,0xf0bb60,152)
                for q=-1,1,2 do
                    stroke(x,y+33,x+q*23,y-13,1,0xfbd078,151)
                    stroke(x+q*23,y-13,x+q*12,y-19,2,0xe8b055,163)
                end
                stroke(x-12,y-19,x+12,y-19,2,0xe8b055,163)
            end
        end
        if not pans[-1].dead or not pans[1].dead then diamond(0,152,6,10,0xf1b960,191) end
    end
end

-- 两侧糖纸随耳朵反拍，脸颊和蝴蝶结用奶油色描边。
function actors.candy(x,y,t)
    glow(x,y,55,0xff80a6,154)
    for d=-1,1,2 do
        local h=5*sin(3*t+57*d)
        local u=x+42*d
        local v=y-5+h
        for i=-1,1 do
            facet(i==0 and 0xff608c or 0xffbac7,x+17*d,y-2,u-4*d,v+10*i-6,u+2*d,v+10*i+6)
            stroke(x+17*d,y-2,u-4*d,v+10*i-6,1,0xffe69f)
        end
        lens(x+27*d,y-4,4,9,-15*d,0xffbc41)
        local a=-d*(19+h)
        lens(x+12*d,y+21+h*.4,8.4,19,a,0xffedcb)
        lens(x+12*d,y+21+h*.4,4.5,14,a,0xff8b9a)
    end
    lens(x,y-1,26,22,0,0xcc516c)
    lens(x,y,25,21,0,0xffedcd)
    lens(x,y+3,23,17,0,0xfffae9)
    for d=-1,1,2 do
        local u=x+10*d
        lens(u,y+1,3.6,5.1,0,0x502339)
        disk(u-1,y+3,1.5,0xffffff)
        lens(x+16*d,y-6,4,2.4,0,0xff9a9f)
        stroke(x,y-3,x+2*d,y-6,1.3,0x762f49)
        stroke(x+2*d,y-6,x+5*d,y-4,1.3,0x762f49)
        facet(0xd52361,x,y-21,x+d*14,y-14,x+d*14,y-29)
        facet(0xff769c,x,y-21,x+d*13,y-16,x+d*13,y-24)
    end
    disk(x,y-21,4.3,0xffc148)
    disk(x-1,y-20,1.7,0xfffae0)
    for j=-2,2 do
        local a=t*2+j*50
        local u,v=x+6*j,y+13+2*cos(a)
        stroke(u-1.8,v-1,u+1.8,v+1,2.3,j%2==0 and 0xff6281 or 0x3dbcc2)
    end
end

base.candy=0x291435
local function lolly(x,y,r,d,t)
    stroke(x,y,x,-224,6,0x7b4458)
    for j=1,6 do
        stroke(x-3,y-18*j,x+3,y-18*j+5,4,0xb46769)
    end
    disk(x,y,r+2,0x8b505f)
    disk(x,y,r,d==1 and 0x7b3452 or 0x344563)
    local X,Y=x,y
    tint('white',d==1 and 0xb46473 or 0x53738a)
    for i=1,54 do
        local a=d*(i*13+.32*t)
        local u,v=x+i*r/57*cos(a),y+i*r/57*sin(a)
        line(X,Y,u,v,r*.18)
        X,Y=u,v
    end
end
function scenes.candy(t,last)
    glow(-43,92,268,last and 0xbd4068 or 0x7e3373,160)
    for i=0,51 do
        local x=(i*77+12*sin(t+17*i))%384-192
        local y=(i*123-t*.33)%448-224
        local a=i*30+t
        stroke(x,y,x+5*cos(a),y+5*sin(a),2.2,i%2==0 and 0xef7994 or 0xffc474,74)
    end
    lolly(-145,45,37,-1,t)
    lolly(147,86,33,1,t)
    lolly(86,-31,23,-1,t)
    -- 交叠的巧克力丘，轮廓覆盖一层粉色糖霜。
    for k=1,2 do
        for j=0,6 do
            local x=j*71-222+26*k
            local y=-3-92*k+29*sin(46*j+89*k+.23*t)
            local c=k==1 and 0x45233d or 0x31182c
            disk(x,y,58,0x7b3854)
            disk(x,y-8,58,c)
            rect(x-39,y-8,x+39,-224,c)
            for i=-2,2 do
                local u=x+15*i
                local v=y+math.sqrt(58^2-225*i*i)-4
                disk(u,v,1.6,0xffb872,148)
            end
        end
    end
end
end
