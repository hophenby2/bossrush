-- 云海鲸、梦眼和会飞的故事书。主体和选关页共用同一套世界坐标图元。
return function(P,actors,scenes,base)
local tint,quad,facet,line=P.tint,P.quad,P.facet,P.line
local glow,disk,oval=P.glow,P.disk,P.oval
local function crystal(x,y,a,r,w,light,dark)
    local u,v=cos(a),sin(a)
    local X,Y=x+r*u,y+r*v
    local p,q=x+r*.45*u,y+r*.45*v
    facet(light,x,y,X,Y,p-w*v,q+w*u)
    facet(dark,x,y,X,Y,p+w*v,q-w*u)
end
local function star(x,y,r,c)
    for i=0,3 do crystal(x,y,90*i,i%2==0 and r*.76 or r,r*.18,c,0xffb850) end
end

-- 鲸尾上下摆，胸鳍逆向划动，沿背脊排布金色星斑。
function actors.cloud(x,y,t)
    local tail=10*sin(3*t)
    glow(x,y,56,0x70dbff,153)
    for d=-1,1,2 do
        local X,Y=x+35+14*d,y+10+tail+9*d
        facet(0x68bfff,x+24,y+tail,X,Y,x+35,y+tail-7)
        facet(0x2368a9,x+30,y+tail-3,X,Y,x+31,y+tail+7)
        tint('white',0xe8f9ff)
        line(x+31,y+tail+7,X,Y,1.2)
    end
    local X,top,mid,bottom
    for i=0,20 do
        local u=i/20
        local px=x-36+69*u
        local a=18*math.sqrt(math.max(0,1-(u*2-1)^2))*(1.35-u)
        local py=y+tail*u*u+2*sin(u*180)
        if i>0 then
            tint('white',0x377bc2)
            quad(X,top,px,py+a,px,py-.18*a,X,mid)
            tint('white',0xccf4fc)
            quad(X,mid,px,py-.18*a,px,py-a,X,bottom)
            tint('white',0x8eeeff)
            line(X,top,px,py+a,1.5)
        end
        X,top,mid,bottom=px,py+a,py-.18*a,py-a
    end
    crystal(x-2,y,-50+14*sin(3*t+125),29,7,0x8be7ff,0x2866b7)
    disk(x-22,y+3,3.7,0x142957)
    disk(x-23,y+4,1.5,0xfff7c8)
    for i=0,4 do star(x-13+i*7,y+11-i*1.4,2.8,0xffe599) end
    for i=0,2 do
        local u=(t+17*i)%53
        local p,q=x-16+6*sin(3*u+13*i),y+18+u*.43
        tint('white',0xa6f8ff,214-4*u)
        oval(p,q,2.8,2.8,0,10,1)
    end
end

-- 浮动的菱形镜片从不同轴线合拢，眼睑仅在眨眼时闭合。
function actors.fantasy(x,y,t)
    glow(x,y,58,0xf082ff,157)
    for d=-1,1,2 do
        tint('white',d==1 and 0xffc45a or 0xb696ff,220)
        oval(x,y,43,17,d*(28+12*sin(.86*t)),44,1)
    end
    for i=0,7 do
        local a=45*i+t*.43
        local X,Y=x+23*cos(a),y+23*sin(a)
        crystal(X,Y,a,19+4*cos(2*t+90*i),6,0xf9e3ff,i%2==0 and 0xaa4be2 or 0x418be3)
    end
    disk(x,y,22,0x341950)
    tint('white',0xffc964)
    oval(x,y,22,22,0,36,1.6)
    local open=math.min(1,math.abs(t%186-93)/7)
    for d=-1,1,2 do
        facet(0xfcefff,x-21,y,x+21,y,x,y+d*12*open)
        tint('white',0xfca4e7)
        line(x-21,y,x,y+d*12*open,2)
        line(x+21,y,x,y+d*12*open,2)
    end
    if open>.65 then
        local u=x+4*sin(1.51*t)
        disk(u,y,8.7,0x9f3cdc)
        disk(u,y,5.4,0x221338)
        star(u,y,5,0xa6fcff)
        disk(u-4,y+4,1.6,0xffffff)
    end
end

-- 书封形成翼面，书页绕脊依次翻过，书签末端系着小铃铛。
function actors.fable(x,y,t)
    glow(x,y,53,0xffaf44,133)
    for d=-1,1,2 do
        local X=x+37*d
        local Y=y+12+5*sin(2.88*t)
        tint('white',0x96213c)
        quad(x,y-15,x,y+8,X+4*d,Y+2,X+5*d,Y-25)
        tint('white',0xffce5e)
        line(x,y-15,X+5*d,Y-25,2.5)
        line(X+5*d,Y-25,X+4*d,Y+2,2.5)
        for i=0,2 do
            local h=Y+i*3+3*sin(t*3+40*i)
            tint('white',i==2 and 0xfff1c9 or 0xcc9360)
            quad(x,y-11+i,x,y+8+i,X,h,X,h-22)
            tint('white',0xb5794d)
            line(x,y-10+i,X,h-22,1)
        end
        tint('white',0xbf9253)
        for i=1,4 do line(x+6*d,y+9-i*3.4,x+30*d,Y+5-i*3.4,.9) end
        for i=0,2 do
            local u=x+d*(6+10*i)
            facet(0xffbb35,u,y+18,u+6*d,y+25+i%2*6,u+9*d,y+17)
        end
        star(x+20*d,y+32+4*sin(t*2+d*36),4,0xffeba8)
    end
    local u=23*cos(t*3.2)
    tint('white',0xfffbe5)
    quad(x,y-8,x,y+10,x+u,y+15+12*sin(t*3.2)^2,x+u,y+2)
    crystal(x,y+10,90,23,7,0xffeb99,0xffb730)
    crystal(x,y+13,90,14,4,0xff4362,0xbf2040)
    local v=x+4*sin(2.4*t)
    tint('white',0xe5434d)
    line(x,y-7,v,y-26,4)
    disk(v,y-28,4.8,0xffbd39)
    disk(v-1.2,y-26.5,1.9,0xfff7be)
end

base.cloud,base.fantasy,base.fable=0x0c203a,0x130f2e,0x22142d
local function stars(t,c,n)
    for i=1,n do
        local x=i*113%384-192
        local y=(i*47-t*(.09+.04*(i%4)))%448-224
        disk(x,y,.86+.32*(i%3),c,110+58*sin(i*37+1.8*t))
    end
end
function scenes.cloud(t,last)
    glow(-61,213,284,0x5b95bc,163)
    disk(-109,136,44,last and 0xcbac77 or 0x9a8a79)
    for k=1,4 do
        local c=({0x294769,0x1a3758,0x152d49,0x0c203a})[k]
        local h=112-84*k
        tint('white',c)
        for i=0,12 do
            local X=(i*39+t*.081*k)%507-253
            local Y=h+13*sin(i*43+k*54)+19*cos(i*61)
            -- 只画云顶，上沿直接填到场底，避免相邻云层之间露出矩形接缝。
            local r=36+7*sin(i*27)
            local u,v=X-r,Y
            for j=1,10 do
                local a=18*j
                local x,y=X-r*cos(a),Y+r*sin(a)
                quad(u,v,x,y,x,-224,u,-224)
                u,v=x,y
            end
        end
    end
    for i=0,17 do
        local x=(i*73-t*.36)%480-253
        local y=211-i*24
        tint('white',0x8ddaff,31)
        line(x,y,x+36+18*cos(i*21),y,1.5)
    end
end

function scenes.fantasy(t,last)
    glow(-92,94,214,0x66248e,144)
    glow(123,-115,220,0x243b93,99)
    stars(t,0xacb6fd,63)
    -- 三重转动的七角星，中间一圈反向转动。
    for k=1,3 do
        local r=58*k+13*sin(.76*t+61*k)
        local rate=k==2 and -.11 or .08
        tint('white',k==2 and 0x9785ff or 0xe9a8ef,last and 47 or 31)
        oval(0,46,r,r,0,76,.9)
        for j=0,6 do
            local a=360*j/7+rate*t
            local b=a+720/7
            line(r*cos(a),46+r*sin(a),r*cos(b),46+r*sin(b),1)
        end
    end
end

function scenes.fable(t,last)
    glow(83,131,239,0x97376d,last and 178 or 133)
    disk(96,115,61,last and 0xb98457 or 0x956051)
    disk(77,128,54,0x46223f)
    stars(t,0xf0c77b,72)
    for k=1,2 do
        local c=k==1 and 0x402441 or 0x291a37
        for i=-6,6 do
            local x=38*i+21*k
            local h=96-81*k+33*sin(31*i+114*k)+21*cos(i*98)
            tint('white',c)
            RenderRect('white',x-17,x+17,h,-224)
            facet(c,x-22,h,x+22,h,x,h+43)
            tint('white',0xffb35f,71)
            for j=-1,1 do line(x+9*j,h-11,x+9*j,h-21,3) end
        end
    end
    tint('white',0x1a142b)
    RenderRect('white',-192,192,-122,-224)
    for i=0,13 do
        local x=-195+30*i
        facet(0x1a142b,x-32,-127,x+32,-127,x,-90+22*sin(i*76))
    end
end
end
