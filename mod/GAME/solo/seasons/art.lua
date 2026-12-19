-- 四季场景与关卡预览共用同一套图元。背景只用低亮度色块，亮色留给弹幕。
return function(P,actors,scenes,base)
local tint,quad,facet,line=P.tint,P.quad,P.facet,P.line
local glow,disk,oval=P.glow,P.disk,P.oval
local function ray(x,y,a,r1,r2,w)
    local u,v=cos(a),sin(a)
    line(x+u*r1,y+v*r1,x+u*r2,y+v*r2,w)
end
local function gem(x,y,a,r,w,c1,c2)
    local u,v=cos(a),sin(a)
    local X,Y=x+r*u,y+r*v
    local p,q=x+r*.56*u,y+r*.56*v
    facet(c1,x,y,X,Y,p-v*w,q+u*w)
    facet(c2,x,y,X,Y,p+v*w,q-u*w)
end
local function rim(x,y,r,c)
    tint('white',c,224)
    oval(x,y,r,r,0,48,1)
end

-- 花织。前翅与后翅分开拍动，凤尾缀着两颗花苞。
function actors.spring(x,y,t)
    glow(x,y,50,0xff72be,142)
    for d=-1,1,2 do
        local flap=sin(t*4.1)
        local u=d*(39+6*flap)
        local X,Y=x+u,y+27+7*flap
        local m,n=x+.81*u,y+1
        local a,b=x+.48*u,y-20+5*sin(t*4.1-50)
        facet(0x86255f,x,y,X,Y,m,n)
        facet(0xef639f,x,y,x+.4*u,Y-5,X,Y)
        facet(0xffc3bd,x,y,x+.4*u,Y-5,x+.24*u,y+7)
        facet(0xe74f95,x,y,m,n,a,b)
        facet(0x902c72,x,y,a,b,x+7*d,y-14)
        tint('white',0xffe9aa)
        line(x,y,X,Y,1)
        line(X,Y,m,n,1.4)
        line(m,n,a,b,1.2)
        line(a,b,x,y,.9)
        line(x,y+8,x+8*d,y+21,1.2)
        for j=1,4 do
            disk(m+.04*u*j,n+(Y-n)*j/5,1.65,0xffeeae)
        end
        disk(x+.63*u,y+10,5,0x662956)
        disk(x+.63*u,y+10,3,0xffc364)
        disk(x+.48*u,y-6,3.2,0xffc5d2)
        local X2,Y2=a+5*d*sin(4*t-77),b-14
        tint('white',0x9af5b9)
        line(a,b,X2,Y2,1)
        gem(X2,Y2,-90,7,2.4,0xfe749d,0xffe897)
    end
    gem(x,y-16,90,29,5,0xffd067,0xfff8e0)
    disk(x,y+10,4,0xffe7a0)
    glow(x,y,19,0xffdf8c,205)
end

-- 流萤。漆金提灯悬在两柄开合的折扇之间，穗带比灯身慢半拍。
function actors.summer(x,y,t)
    glow(x,y,55,0xff821d,164)
    for d=-1,1,2 do
        local u,v
        for i=0,9 do
            local a=9*i-33+7*sin(t*2)
            local X,Y=x+d*41*cos(a),y+40*sin(a)
            if u then
                facet(i%2==0 and 0x963439 or 0xd64329,x,y,u,v,X,Y)
                tint('white',0xffc961)
                line(x,y,X,Y,.75)
                line(u,v,X,Y,1.8)
            end
            u,v=X,Y
        end
        local px,py=x+21*d,y-12
        for i=1,6 do
            local X,Y=x+d*(21+3*sin(2*t-26*i))+i*.7,y-12-4*i
            tint('white',0xf8bb4a)
            line(px,py,X,Y,1.2)
            px,py=X,Y
        end
        disk(px,py,2.6,0x7ff2e9)
    end
    disk(x,y,19,0x8b2224)
    disk(x,y,16.5,0xf04725)
    rim(x,y,19,0xffdf7a)
    tint('white',0xffc964)
    oval(x,y,8,19,0,32,1)
    for d=-1,1,2 do
        line(x-10,y+d*18,x+10,y+d*18,4)
        line(x-15,y+d*10,x+15,y+d*10,1)
    end
    gem(x,y-10,90,24,7,0xffac29,0xffffa2)
    glow(x,y,25+4*sin(t*4),0xffb72e,210)
    disk(x,y,4,0xfffbe2)
    gem(x,y-19,-87+5*sin(3*t),15,3,0xee3c27,0xffbe48)
end

-- 枫弦。九尾绕面具展开，面纹、耳尖和额间枫叶用同一组朱金色。
function actors.autumn(x,y,t)
    glow(x,y,54,0xff791c,163)
    for i=-4,4 do
        local a=90+28*i+5*sin(2*t+43*i)
        local r=39+4*cos(i*64+t*1.3)
        gem(x,y,a,r,7,0xd83a15,0x8e1f12)
        gem(x+.57*r*cos(a),y+.57*r*sin(a),a,.46*r,4,0xffdf6e,0xf98a28)
    end
    for d=-1,1,2 do
        local X=x+20*d
        facet(0xffe1ae,x,y-23,X,y+6,x,y+13)
        facet(0xfff6d7,x,y-23,X,y+6,x+14*d,y-10)
        facet(0xfff2c3,x+6*d,y+10,X,y+6,x+22*d,y+28)
        facet(0xa11f1f,x+11*d,y+11,x+18*d,y+8,x+20*d,y+23)
        facet(0x431b23,x+4*d,y-4,x+16*d,y+2,x+10*d,y-6)
        tint('white',0xcb301d)
        line(x+5*d,y+2,x+16*d,y+7,2)
        line(x+6*d,y-12,x+14*d,y-8,1.7)
        disk(x+10*d,y-3,1.7,0xffbc38)
    end
    gem(x,y+1,90,16,4,0xb21e16,0xf54b1b)
    facet(0x331c23,x-4,y-13,x+4,y-13,x,y-16)
    disk(x,y-23,3,0xffc547)
end

-- 凌霜。棱镜外有双层六角雪晶，枝条错向旋转。
function actors.winter(x,y,t)
    glow(x,y,52,0x57d8ff,176)
    rim(x,y,27,0x54aada)
    for i=0,5 do
        local a=60*i+.43*t
        local X,Y=x+23*cos(a),y+23*sin(a)
        tint('white',0xc6faff)
        ray(x,y,a,9,37,2.2)
        for d=-1,1,2 do ray(X,Y,a+45*d,0,11,1.8) end
        gem(X,Y,a,17,3.7,0x77ecff,0xe1fcff)
        gem(x,y,60*i-.61*t,23,4,0x4783de,0x9fecff)
    end
    disk(x,y,11,0x254aa0)
    rim(x,y,11,0xafffff)
    gem(x,y-12,90,24,7,0x74ffff,0xffffff)
    glow(x,y,19,0x73eaff,165)
end

base.spring,base.summer,base.autumn,base.winter=0x1f1129,0x071531,0x211222,0x09182c
local function horizon(y,h,c)
    tint('white',c)
    RenderRect('white',-192,192,y-h,y)
end
local function mist(t,c)
    for i=1,16 do
        local x=(i*131+t*.26)%510-305
        local y=(i*111)%348-158+4*sin(t*.4+i*47)
        tint('white',c,27)
        line(x,y,x+50+i*3,y,1.2)
    end
end
local function grove(x,y,d,t)
    for i=0,8 do
        local u,v=x+16*i*d,y+11*i+18*sin(i*24)
        local a=i%2==0 and 1 or -1
        tint('white',0x29142b)
        line(u,v,u+17*d,v+11+7*cos(i*24),9-.86*i)
        line(u,v,u+19*d,v+24*a,3)
        for j=1,6 do
            local X=u+19*d+15*cos(128*j+i*75)+1.4*sin(t*.6+i*14)
            local Y=v+24*a+j*2+13*sin(128*j+i*75)
            disk(X,Y,4+j%4,j%2==0 and 0x743451 or 0x582844)
            disk(X-2,Y+2,2.1,0xa05268)
        end
    end
end
function scenes.spring(t,last)
    glow(5,149,271,0xb75585,last and 177 or 117)
    disk(35,117,53,last and 0x9d5268 or 0x78455f)
    grove(-208,53,1,t)
    grove(202,1,-1,t)
    mist(t,0xf7bdda)
    for i=1,36 do
        local y=242-(i*57+t*(.24+.05*(i%4)))%478
        local x=(i*83+t*.19)%420-210+12*sin(t*.89+i*62)
        tint('white',0xf997ad,75)
        ray(x,y,t*.72+i*65,-2,2,1.7)
    end
end

local function firework(x,y,t,r,c)
    local q=t/160
    local a=(1-(1-q)^3)*r
    tint('white',c,96*(1-q))
    for i=1,24 do
        ray(x,y-q*q*32,15*i,a*.78,a,1.2)
    end
end
function scenes.summer(t,last)
    glow(14,57,231,0x314aba,114)
    firework(95,99,t%160,71,0xffab41)
    firework(-97,143,(t+83)%160,69,0xff536e)
    if last then firework(0,150,(t+42)%160,87,0x8affcf) end
    horizon(6,230,0x08132b)
    for i=0,26 do
        local x=(i*51+t*.11)%424-212
        local y=-7-i*8
        tint('white',i%3==0 and 0xbd6049 or 0x2f5791,73)
        line(x,y,x+12+9*sin(t*2+i*37),y,1.2)
    end
    for d=-1,1,2 do
        for i=0,7 do
            local x,y=d*(186-24*i),187-36*sin(21*i)
            tint('white',0x4c3450)
            if i<7 then line(x,y,x-24*d,187-36*sin(21*(i+1)),1.5) end
            glow(x,y-11,18,0xff6116,60)
            disk(x,y-11,6,0x903836)
            tint('white',0xf39148,128)
            line(x-4,y-9,x+4,y-9,1)
            line(x-4,y-13,x+4,y-13,1)
        end
    end
end

local function ridge(y,c,k)
    tint('white',c)
    local prev
    for i=0,32 do
        local x=i*12-192
        local h=y+16*sin(i*19+k*61)+11*cos(43*i-37*k)+5*sin(i*95)
        if prev then quad(x-12,prev,x,h,x,-224,x-12,-224) end
        prev=h
    end
end
function scenes.autumn(t,last)
    glow(-65,135,307,0xb84218,last and 184 or 138)
    disk(-80,111,55,last and 0xc4692c or 0x9f5929)
    ridge(62,0x55262a,1)
    ridge(19,0x3e1e28,3)
    ridge(-26,0x231521,5)
    mist(t,0xffab67)
    for i=1,34 do
        local x=i*12-209
        local y=-187+24*sin(i*32)
        local dx=12*sin(t*.85+i*13)
        tint('white',0x533039)
        line(x,-224,x+dx,y,1)
        line(x+dx,y,x+dx+6,y+10,3.2)
    end
    for i=1,18 do
        local x=(71*i+t*.48)%428-214
        local y=216-(37*i+t*.33)%450+9*sin(t*.63+i*41)
        tint('white',0xce5b24,99)
        ray(x,y,t*1.17+i*40,-3,3,2)
    end
end
function scenes.winter(t,last)
    glow(64,157,256,0x25628d,154)
    for i=-32,32 do
        local x=6*i
        local y=138+32*sin(i*7+t*.61)+21*sin(i*11-t*.42)
        tint('white',i%3==0 and 0x89a7fa or 0x38f5d4,(last and 49 or 31)+12*cos(i*63))
        quad(x,y,x+6,y+4,x+48,228,x+42,228)
    end
    for i=1,3 do
        local x=-141+79*i
        local y=127+43*cos(i*74)
        facet(0x244262,x-113,y-149,x,y,x+103,y-149)
        facet(0x162c4c,x-36,y-149,x,y,x+103,y-149)
        facet(0x456581,x-23,y-30,x,y,x+14,y-21)
    end
    ridge(10,0x132643,3)
    ridge(-50,0x0d1e35,1)
    for i=1,54 do
        local x=(i*113)%384-192+12*sin(t*.7+i*63)
        local y=224-(i*43+t*(i%3+1)*.27)%448
        disk(x,y,1.6,0xcdeaf4,74)
    end
end
end
