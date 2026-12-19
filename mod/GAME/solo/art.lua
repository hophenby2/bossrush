-- 只复用公共纯色图和粒子遮罩，所有坐标均为游戏场地坐标。
local A={}
local opacity=1
local function tint(img,c,a,blend)
    SetImageState(img,blend or '',(a or 255)*opacity,math.floor(c/65536),math.floor(c/256)%256,c%256)
end
local function quad(x1,y1,x2,y2,x3,y3,x4,y4)
    Render4V('white',x1,y1,.5,x2,y2,.5,x3,y3,.5,x4,y4,.5)
end
local function facet(c,x1,y1,x2,y2,x3,y3)
    tint('white',c)
    quad(x1,y1,x2,y2,x3,y3,x3,y3)
end
local function line(x,y,X,Y,w)
    local dx,dy=X-x,Y-y
    local d=math.sqrt(dx*dx+dy*dy)
    if d<.001 then return end
    dx,dy=dx*w*.5/d,dy*w*.5/d
    quad(x-dy,y+dx,X-dy,Y+dx,X+dy,Y-dx,x+dy,y-dx)
end
local function glow(x,y,r,c,a)
    tint('parimg1',c,a,'mul+add')
    Render('parimg1',x,y,0,r/16,r/16)
end
local function disk(x,y,r,c,a)
    if r<2 then
        tint('parimg6',c,a)
        Render('parimg6',x,y,0,r/6,r/6)
        return
    end
    tint('white',c,a)
    local count=math.max(8,math.ceil(.55*r))
    local u,v=-r,0
    for i=1,count do
        local angle=180*i/count
        local p,q=-r*cos(angle),r*sin(angle)
        quad(x+u,y+v,x+p,y+q,x+p,y-q,x+u,y-v)
        u,v=p,q
    end
end
local function oval(x,y,w,h,angle,segments,width)
    local ca,sa=cos(angle),sin(angle)
    local u,v=x+w*ca,y+w*sa
    for i=1,segments do
        local a=360*i/segments
        local dx,dy=w*cos(a),h*sin(a)
        local X,Y=x+dx*ca-dy*sa,y+dx*sa+dy*ca
        line(u,v,X,Y,width)
        u,v=X,Y
    end
end
local function restore()
    for _,img in ipairs({'white','parimg1','parimg6'}) do
        SetImageState(img,'',255,255,255,255)
    end
end

-- 澜灯的伞缘收缩时触须向外摆，灯芯位于 Boss 的实际判定中心。
local function lantern(x,y,t)
    local pulse=sin(t*3.4)
    local w,h=26+2*pulse,23-1.6*pulse
    glow(x,y,49,0x26e9ff,113)
    for i=-3,3 do
        local X,Y=x+i*5,y+3
        tint('white',i%2==0 and 0x72f3ee or 0x41a5d5,212)
        for j=1,9 do
            local u=j/9
            local xx=x+i*(5+2*u)+u*6*sin(t*3-22*j+i*45)
            local yy=y+3-u*(36+11*cos(i*58)+4*sin(t*3+i*15))
            line(X,Y,xx,yy,2.1-1.55*u)
            X,Y=xx,yy
        end
        disk(X,Y,1.45,0xffde96)
    end
    for i=0,15 do
        local a,b=i*11.25,(i+1)*11.25
        local x1,y1=x+w*cos(a),y+2+h*sin(a)
        local x2,y2=x+w*cos(b),y+2+h*sin(b)
        facet(i%2==0 and 0x117baa or 0x195891,x,y-3,x1,y1,x2,y2)
        tint('white',0x8affe8)
        line(x1,y1,x2,y2,1.65)
        if i%4==0 then line(x,y-2,x1,y1,.8) end
    end
    for i=-3,3 do
        local X=x+i*w/3.5
        disk(X,y+1,4.5,0x4fdcd9)
        disk(X,y+2,3,0x167b9e)
    end
    tint('white',0xffcd78)
    for d=-1,1,2 do
        line(x,y+16,x+9*d,y,1.4)
        line(x+9*d,y,x,y-14,1.4)
    end
    glow(x,y,18,0xffc56a,220)
    disk(x,y,5.6,0xfff5cb)
    disk(x-6,y+18,2.1,0xe6ffff)
end

local function orrery(x,y,t)
    glow(x,y,44,0xc676fc,122)
    tint('white',0xb1825e)
    oval(x,y,24,24,0,40,2.4)
    for i=0,23 do
        local a=i*15+t*.4
        local r=i%3==0 and 30 or 27
        line(x+24*cos(a),y+24*sin(a),x+r*cos(a),y+r*sin(a),1)
    end
    for d=-1,1,2 do
        local angle=d*(26+14*sin(t*.7))
        tint('white',d==1 and 0xffda83 or 0xb595ff)
        oval(x,y,37,12,angle,42,1.35)
        local u,v=37*cos(t*d*2),12*sin(t*d*2)
        disk(x+u*cos(angle)-v*sin(angle),y+u*sin(angle)+v*cos(angle),3.6,d==1 and 0xffeca4 or 0xe2c2ff)
    end
    for i=0,7 do
        local a=45*i-t*.6
        local r=i%2==0 and 25 or 16
        local X,Y=x+r*cos(a),y+r*sin(a)
        for d=-1,1,2 do
            facet(d>0 and 0xffe69a or 0xca7a37,x,y,X,Y,x+8*cos(a+d*23),y+8*sin(a+d*23))
        end
    end
    disk(x,y,9,0x402974)
    glow(x,y,14,0xffca82,242)
    disk(x,y,5,0xfff8e4)
end

-- 纸鹤的明暗两翼使用不同折面，翼尖与尾羽按不同相位起伏。
local function bird(x,y,t)
    disk(x,y+4,23,0xc13f39)
    tint('white',0xffceac,190)
    oval(x,y+4,25,25,0,40,1)
    for d=-1,1,2 do
        local w=42+4*sin(t*2)
        local X,Y=x+d*w,y+20+13*sin(t*2.8)
        local p,q=x+d*21,y-7+5*sin(t*2.8)
        local bright=d<0
        facet(bright and 0xfff7e5 or 0x11101c,x,y+8,X,Y,p,q)
        facet(bright and 0xc3c4c8 or 0x393545,x,y+8,p,q,x+8*d,y-15)
        facet(bright and 0x878692 or 0x272135,x+9*d,y-7,x+d*21,y-27+3*sin(3*t),x,y-12)
        tint('white',0xffebc6,215)
        line(x,y+8,X,Y,1)
        line(X,Y,p,q,1)
        line(p,q,x,y-12,.85)
        line(x,y-4,X,Y,.6)
    end
    facet(0xfff0df,x-6,y+3,x+1,y+19,x+5,y-11)
    facet(0x242031,x+1,y+19,x+5,y-11,x+10,y+1)
    facet(0xe87b54,x+1,y+19,x-10,y+13,x+1,y+14)
    disk(x,y,4,0xfc634d)
end
local actors={tide=lantern,orbit=orrery,ink=bird}
-- 每组依次列出角色和相对选关中心的偏移。新增阵容只需在表首追加。
local lineups={
    {{'river',0,0}},
    {{'steam',0,52},{'voyage',-49,-38},{'park',48,-39}},
    {{'aerie',0,49},{'volcano',-48,-37},{'retro',48,-37}},
    {{'neon',0,54},{'egypt',-50,-36},{'candy',49,-37}},
    {{'cloud',0,57},{'fantasy',-51,-33},{'fable',48,-38}},
    {{'spring',-49,41},{'summer',46,40},{'autumn',-47,-45},{'winter',48,-44}},
    {{'orbit',0,65},{'tide',-54,-28},{'ink',47,-39}},
}
function A.preview(x,y,t,alpha,w,h)
    opacity=alpha
    tint('white',0x0a0e24,246)
    RenderRect('white',x-w,x+w,y-h,y+h)
    glow(x,y+52,96,0x51428a,152)
    glow(x-46,y-44,81,0x105e83,161)
    glow(x+49,y-44,80,0x8a3040,119)
    for i=1,48 do
        local a=i*137+t*.08
        local r=36+i%13*5
        disk(x+r*cos(a),y+1.29*r*sin(a),1.4,0xe4dfff,97+53*sin(12*i+t*2))
    end
    tint('white',0xceaf8b,153)
    oval(x,y,93,93,0,72,.8)
    oval(x,y,97,97,0,72,.5)
    for i=1,24 do
        local a=i*15+t*.13
        disk(x+95*cos(a),y+95*sin(a),i%4==0 and 2 or 1.2,0xffdfaf,194)
    end
    local q=t%240
    opacity=alpha*math.min(1,(240-q)/18,q/18)
    for _,slot in ipairs(lineups[1+math.floor(t/240)%#lineups]) do
        actors[slot[1]](x+slot[2],y+slot[3],t)
    end
    opacity=1
    restore()
end
function A.boss(key,x,y,t,hit)
    actors[key](x,y,t)
    if hit then glow(x,y,28,0xfff4d6,110) end
    restore()
end

-- 冰排与棱镜沿用方弹的判定尺寸，用有高光的折面区分三种冰晶。
function A.ice(x,y,a,alpha,color)
    local u,v=cos(a),sin(a)
    local X,Y=x+8*u,y+8*v
    local p,q=x-8*u,y-8*v
    local r,s=x-6*v,y+6*u
    local h,k=x+6*v,y-6*u
    opacity=alpha/255
    facet(color==6 and 0x6d92ff or 0x5fe5ff,X,Y,r,s,p,q)
    facet(color==6 and 0x365bc8 or 0x2286df,X,Y,h,k,p,q)
    facet(0xf6ffff,X,Y,x,y,r,s)
    tint('white',color==16 and 0xffffff or 0xc6faff)
    line(X,Y,h,k,1)
    line(h,k,p,q,1)
    line(p,q,r,s,1)
    opacity=1
    SetImageState('white','',255,255,255,255)
end

local function sea(t,last)
    glow(-45,235,343,0x117d98,last and 176 or 140)
    for i=-3,3 do
        local x=68*i+18*sin(t*.32+i*56)
        local offset=-65+36*sin(t*.24+i*69)
        tint('white',0x37b8d7,12)
        quad(x,224,x+12,224,x+offset+44,-224,x+offset,-224)
    end
    for i=1,52 do
        local x=(i*117)%384-192+10*sin(i*130+t*.62)
        local y=(i*89+t*(.14+.08*(i%3)))%462-231
        disk(x,y,.75+(i%4)*.22,0x8aeaea,72)
    end
    for i=1,12 do
        local x=(i*37+t*.39)%436-218
        local y=-82+18*sin(t*.6+i*27)+10*cos(71*i)
        tint('white',0x020f21,170)
        quad(x-9,y,x,y+3,x+10,y,x,y-3)
        quad(x-6,y,x-13,y+3,x-13,y-3,x-6,y)
    end
    if last then
        disk(4,165,39,0x326482)
        glow(4,165,80,0x7bceee,64)
    end
end
local function sky(t,last)
    glow(-140,125,205,0x622f85,last and 140 or 86)
    glow(156,-128,230,0x184187,88)
    for i=1,104 do
        local x=(i*137.39)%384-192
        local y=(i*71.3-t*(.045+.04*(i%3)))%448-224
        disk(x,y,i%9==0 and 1.5 or .76,0xd3dfff,104+55*sin(i*17+t*2))
    end
    local x,y=106,75
    glow(x,y,102,0x6555cc,119)
    disk(x,y,65,0x423564)
    disk(x+6,y-3,64,0x161329)
    tint('white',0xa896de,96)
    oval(x,y,95,14,19+3*sin(t*.34),64,1.6)
    if last then
        tint('white',0xb4905d,64)
        oval(0,100,147,147,0,78,1)
        oval(0,100,155,155,0,78,.7)
    end
end
local function mountains(t,last)
    local y=103+9*sin(.29*t)
    disk(-66,y,52,last and 0x80343a or 0x575366)
    disk(-66,y,48,0x272431)
    for k=1,4 do
        local u=0
        tint('white',({0x383544,0x2b2937,0x201e2b,0x171621})[k])
        for i=0,32 do
            local x=-192+i*12
            local z=143-72*k+32*sin(i*21+83*k)+15*sin(i*56+k*43)+6*cos(i*171)
            if i>0 then quad(x-12,u,x,z,x,-224,x-12,-224) end
            u=z
        end
    end
    for i=1,22 do
        local x=(t*.3+i*157)%490-266
        local h=(93*i)%380-200+5*sin(t*.47+90*i)
        tint('white',0xb7a9b4,24)
        line(x,h,x+32+i%4*8,h,1)
    end
end
local scenes={tide=sea,orbit=sky,ink=mountains}
local base={tide=0x04152a,orbit=0x09081b,ink=0x191824}
local primitives={
    tint=tint,quad=quad,facet=facet,line=line,glow=glow,disk=disk,oval=oval,
}
dofile('mod/GAME/solo/seasons/art.lua')(primitives,actors,scenes,base)
dofile('mod/GAME/solo/dreams/art.lua')(primitives,actors,scenes,base)
dofile('mod/GAME/solo/wonders/art.lua')(primitives,actors,scenes,base)
dofile('mod/GAME/solo/frontiers/art.lua')(primitives,actors,scenes,base,A)
dofile('mod/GAME/solo/journeys/art.lua')(primitives,actors,scenes,base)
dofile('mod/GAME/solo/river/art.lua')(primitives,actors,scenes,base)
function A.background(key,t,last,state)
    tint('white',base[key])
    RenderRect('white',-192,192,-224,224)
    scenes[key](t,last,state)
    restore()
end
return A
