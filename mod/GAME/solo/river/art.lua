-- 江天、山影与题诗位于敌弹下层。月缘、花、船、楼、鱼雁及江树的亮部全部来自实弹。
return function(B,actors,scenes,base)
local P=dofile('mod/GAME/solo/river/score.lua')
local tint,quad,disk,glow,line=B.tint,B.quad,B.disk,B.glow,B.line
local floor,min,max,abs=math.floor,math.min,math.max,math.abs
local function ink(c,a) tint('white',c,a) end
local function wash(x,y,w,h,c,a)
    ink(c,a)
    RenderRect('white',x-w/2,x+w/2,y+h/2,y-h/2)
end
local function mix(a,b,t)
    local function channel(n)
        local v=math.floor(a/n)%256
        return floor(v+(floor(b/n)%256-v)*t)
    end
    return channel(65536)*65536+channel(256)*256+channel(1)
end
local function sky(t,sunset,cloud)
    local up=mix(0x0a132c,0x241936,sunset)
    local down=mix(0x356486,0xae665a,sunset)
    for j=0,37 do
        local f=j/37
        wash(0,221-j*6,384,6.2,mix(up,down,f*f),255)
    end
    for i=1,52 do
        local x,y=(i*141.32)%384-192,41+i*83.7%183
        disk(x,y,.47+.34*(i%3),0xd4e8f6,(83+55*sin(i*61+t*1.22))*(1-cloud))
    end
end
local function range(t,j,level,haze)
    local color=({0x305070,0x1e3b56,0x11253d})[j]
    local ridge=mix(color,0x8796b4,haze*.49)
    local prev
    local drift=t*.0026*j
    ink(ridge)
    for i=0,80 do
        local x=4.8*i-192
        local u=x+drift
        local h=31+19*sin(u*1.76+87*j)+28*sin(u*.74+139*j)+9*sin(u*5.72+j*74)+4*cos(u*13+13*j)+2*sin(u*43)
        local v=max(8,level+(h+20-15*j)*(.52+abs(x)*.0025))
        if i>0 then quad(x-4.8,prev,x,v,x,6,x-4.8,6) end
        prev=v
    end
end
local function river(t,x,sunset)
    local surface=mix(0x20445c,0x48304b,sunset)
    for j=0,28 do
        local y=5-8*j
        wash(0,y,384,8.2,mix(surface,0x060f23,(j/28)^.62),255)
    end
    wash(0,9,384,1.3,0xcdc2ac,82)
    for i=1,122 do
        local a=82*i+t*.51
        local y=8-(i*117.37)%231
        local u=(73.8*i+9*sin(a))%384-192
        local v=abs(u-x)
        wash(u,y,8+i%19,.75,v<55 and 0xe9dfbc or 0x81bad5,(36+21*sin(a))*(1+y*.0026))
    end
    -- 倒影只保留横向的碎金，避免与弹珠轮廓相混。
    for i=0,44 do
        local q=i/44
        local u=x+sin(51*i+.85*t)*(8+q*24)
        local y=6-174*q*q
        wash(u,y,(30-19*q)*(1+.49*sin(34*i+.67*t)),1.1,0xffdf95,111-92*q)
    end
end
local function mist(t,haze)
    for i=1,19 do
        local x=(i*178.6+t*(.058+.005*i))%556-278
        local h=8+(i*47)%77+3*sin(.68*t+i*42)
        local c=0xc9e5e7
        local a=34+71*haze
        wash(x,h,87+i%4*23,1.4,c,a)
        wash(x-22,h+3,48+i%5*13,1,c,a*.65)
    end
end

-- 对岸的楼影压在山脊后面。窗纸的光在江面上也随之拉长。
local function pavilion(t,alpha)
    local x=122
    for j=0,2 do
        local h=21+22*j
        local w=29-6*j
        wash(x,h+9,1.68*w,21,0x0c1c36,alpha)
        for i=-1,1 do
            wash(x+i*.48*w,h+10,w*.27,11,0xf9a658,alpha*(.46+.13*sin(t*1.8+72*i+33*j)))
        end
        for d=-1,1,2 do
            local u=x+d*w
            ink(0x0d1c34,alpha)
            quad(x,h+31,u,h+22,u+d*8,h+23,x,h+17)
            line(u-7*d,h+21,u+11*d,h+25,1.6)
            wash(u+3*d,h+17,3,6,0xda7756,.68*alpha)
        end
    end
    wash(x,98,1.4,17,0x0d1c34,alpha)
    for i=1,9 do wash(x+6*sin(t+i*55),8-i*5,18-i,.9,0xe9ac79,alpha*(.36-i*.03)) end
end

-- 岸边只铺暗色树影。近景用留白和小片花瓣区分春夜、霜夜与残春。
local function bough(t,d,h,c,a)
    local x=d*194
    for j=0,8 do
        local u=x-d*j*11
        local v=h+41*sin(j*8)+j*3
        ink(0x070f22,a)
        line(u,v,u-d*12,h+41*sin((j+1)*8)+(j+1)*3,10-j)
        if j%2==0 then
            local q=j%4==0 and 1 or -1
            line(u,v,u-d*25,v+q*16,3)
            line(u-d*18,v+q*12,u-d*25,v+q*28,1.1)
            for i=1,9 do
                local angle=i*137+j*48+.3*t
                local z=4+i*1.55
                local px,py=u-d*25+z*cos(angle),v+q*22+z*sin(angle)*.74
                disk(px,py,1.3+(i%3)*.47,c,a*(.32+.21*sin(angle+j)))
            end
        end
    end
end

local function verse(k,p)
    -- 每句七字，从右向左读。换联时两行先后入画，落款下的小印随联次移动。
    local x=(k<=7 or k==10 or k==11 or k==12) and -155 or 177
    local lines=P.lines[k]
    local f=min(1,p/24,(P.span-p)/32)
    wash(x-10,128,43,148,0x061024,87*f)
    ink(0xe7d1a2,131*f)
    line(x+9,192,x+9,56,.62)
    for col=1,2 do
        local text=lines[col]
        for j=1,7 do
            local a=max(0,min(f,(p-4*j-27*(col-1))/21))
            if a>0 then
                local u=x-20*(col-1)
                local y=185-16.4*(j-1)+3*(1-a)
                local ch=text:sub(j*3-2,j*3)
                RenderTTF2('sc_menu',ch,u+.8,y-.8,.99,Color(177*a,7,15,35),'centerpoint')
                RenderTTF2('sc_menu',ch,u,y,.99,Color(229*a,254,238,204),'centerpoint')
            end
        end
    end
    -- 朱印内用三行六列的小点标出当前一联。
    wash(x-19,59,16,10,0xa73834,222*f)
    for i=0,17 do
        wash(x-25.25+2.5*(i%6),61.6-floor(i/6)*2.6,1.6,1.7,0xffefbb,(i<k and 230 or 55)*f)
    end
end

base.river=0x07132c
function scenes.river(_,_,state)
    local t=state and state.t or -1
    local k,p=P.clock(t)
    local x,y,r=P.moon(t)
    local dawn=max(0,(t/P.duration-.72)/.28)
    local dusk=min(1,dawn+max(0,1-t/830)*.68)
    local haze=min(1,max(0,1-abs(t/P.span-16.68)*1.42)+max(0,1-abs(t/P.span-3.57)*1.81))
    sky(t,dusk,haze)
    local light=1
    if state and state.rim then
        local live=0
        for _,b in ipairs(state.rim) do
            if b.track and not b.dead then live=live+1 end
        end
        light=.19+.81*live/#state.rim
    end
    glow(x,y,r*4.7,0xffdfad,125*light)
    disk(x,y,r-2,0xe2bf78,148*light)
    disk(x,y+2,r-5,0xffeab2,96*light)
    local still=max(0,1-abs(t/P.span-4.5)*1.76)
    for j=1,3 do range(t,j,16-85*still,haze) end
    river(t,x,dusk)
    local village=min(1,max(0,2.4-abs(t/P.span-10.8)))
    if village>0 then pavilion(t,village*182) end
    mist(t,haze)
    if k==9 then bough(t,-1,-84,0xff6748,202*sin(180*p/P.span)) end
    local petals=max(0,1-abs(t/P.span-2.55)*1.63,1-abs(t/P.span-14.65)*.96,1-abs(t/P.span-17.9)*1.03)
    if petals>0 then
        bough(t,1,-90,0xf8a8ae,186*petals)
        bough(t,-1,-187,0xf8a8ae,152*petals)
    end
    if t>=0 then verse(k,p) end
end

-- 仅用于选关缩略图，实战场地内不绘制 Boss。
function actors.river(x,y,t)
    glow(x+20,y+34,92,0xfed58b,157)
    disk(x+20,y+34,36,0xeac489)
    for i=0,29 do
        local a=i*12+t*.24
        disk(x+20+37*cos(a),y+34+37*sin(a),2.6,i%3==0 and 0xffcf67 or 0xfffdea)
    end
    ink(0x203657)
    quad(x-83,y-8,x-50,y+34,x+12,y-10,x-62,y-12)
    quad(x+15,y-12,x+72,y+20,x+86,y-15,x+24,y-15)
    for j=0,12 do wash(x+20+sin(j*91+t)*11,y-16-j*4,31-j,1.35,0xffcd87,192-j*12) end
    ink(0xc3e8e5)
    line(x-65,y-28,x-25,y-28,3)
    line(x-65,y-28,x-74,y-21,2)
    line(x-25,y-28,x-17,y-21,2)
    line(x-42,y-26,x-42,y+17,1.4)
    quad(x-42,y+15,x-42,y-16,x-22,y-15,x-35,y+9)
    disk(x-55,y-21,3.2,0xffb464)
end
end
