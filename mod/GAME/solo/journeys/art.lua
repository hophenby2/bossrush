-- 铜鸣、星舵、绮游。机构和轨道只读本张卡的弹体，暂停时不从背景计时器推算运动。
return function(P,actors,scenes,base)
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
local function gem(x,y,w,h,c,a)
    tint('white',c,a)
    quad(x-w,y,x,y+h,x+w,y,x,y-h)
end
local function rim(x,y,r,c,w,a,n)
    tint('white',c,a)
    oval(x,y,r,r,0,n or 36,w)
end
local function spoke(x,y,a,r,R,w,c,alpha)
    local u,v=cos(a),sin(a)
    bar(x+r*u,y+r*v,x+R*u,y+R*v,w,c,alpha)
end
local function gear(x,y,r,a,c)
    rim(x,y,r*.83,c,r*.17,255,32)
    rim(x,y,r*.29,c,r*.14,255,16)
    for i=0,11 do
        spoke(x,y,a+30*i,.82*r,r,r*.22,c)
        if i%2==0 then spoke(x,y,a+30*i,.28*r,.8*r,.12*r,c) end
    end
end
local brass=0xffbb51
-- 黄铜夜枭。双目随头部转动，翅膀分片展开，帽顶的排汽口定时冒出白汽。
function actors.steam(x,y,t)
    glow(x,y,57,0xf98227,153)
    for d=-1,1,2 do
        for j=0,3 do
            local a=18-15*j+13*sin(t*2.6-18*j)
            local u=x+d*(46-3*j)*cos(a)
            local v=y+(46-3*j)*sin(a)
            facet(brass,x+d*13,y+10-j*5,u,v,x+d*18,y-6-j*6)
            facet(0x864032,x+d*15,y+6-j*5,u,v,x+d*18,y-4-j*6)
        end
        gear(x+21*d,y-7,10,d*1.5*t,brass)
        gem(x+9*d,y-23,4,8,brass)
    end
    disk(x,y-4,22,0x412839)
    rim(x,y-4,21,0xca7744,3)
    for j=0,2 do
        bar(x-7+j,y-13-3*j,x+7-j,y-13-3*j,1.4,brass)
    end
    for d=-1,1,2 do
        local u=x+12*d
        disk(u,y+4,13,0x9d4e29)
        disk(u,y+4,11.4,0xffdb83)
        disk(u,y+4,9.4,0x193241)
        local v=u+2*sin(1.9*t)
        disk(v,y+4,6.4,0x35e9d8)
        disk(v,y+4,3.7,0x112036)
        disk(v-2,y+7,1.6,0xfff8cb)
        for i=0,5 do disk(u+10.3*cos(i*60),y+4+10.3*sin(i*60),.9,0x914531) end
    end
    gem(x,y-5,5,7,brass)
    facet(0xc05b1a,x,y+2,x+5,y-5,x,y-12)
    box(x,y+25,24,17,0x37253a)
    box(x,y+33,26,3,0xcd7c39)
    box(x,y+21,24,5,0xb74a26)
    box(x,y+17,39,3,brass)
    gear(x+6,y+24,6,-t,0xffcb59)
    box(x-6,y+36,6,6,0xaa6f49)
    for j=1,3 do
        local u=(t+17*j)%51
        disk(x-6+u*.31,y+40+u*.26,2+u*.11,0xffefcf,188-3.6*u)
    end
end

base.steam=0x231927
local function factory(t,last)
    glow(-89,123,255,last and 0xd95319 or 0xb04d19,136)
    disk(-102,115,53,0xb46a3a)
    for i=-6,6 do
        local x=i*32
        local h=27+(47*i)%101
        if i%3==0 then
            for j=1,4 do
                local u=(t*.28+27*j)%108
                disk(x+.61*u,h+13+.44*u,8+u*.19,0x432b34,173-u)
            end
            box(x,h-61,13,144,0x402432)
            box(x,h+8,17,6,0x5c3030)
        else
            box(x,h-102,30,172,0x442b37)
            facet(0x442b37,x-15,h-16,x+15,h-16,x+15,h-1)
            for j=1,5 do box(x,h-j*14-12,17,4,0xe19045,62+23*sin(33*i+j)) end
        end
    end
    box(0,-88,384,240,0x281928)
    gear(-147,-73,84,-t*.16,0x51303a)
    gear(142,-139,109,t*.13,0x432b35)
    gear(37,-56,36,-t*.39,0x432b35)
    box(0,-10,384,8,0x151423)
    box(0,-34,384,4,0x151423)
    for i=-8,7 do
        bar(i*24,-10,i*24+12,-34,3,0x151423)
        bar(i*24+12,-34,i*24+24,-10,3,0x151423)
    end
    for i=0,27 do
        local h=-230+(47*i+.47*t)%377
        gem(113*i%384-192,h,.9,2,0xf69355,105+37*sin(t*1.2+9*i))
    end
end
local function drawEngine(b)
    local d,x,y=b.sign,b.x,b.y
    bar(-192,y-50,192,y-50,2,0xc37955,158)
    box(x-d*29,y-20,69,22,0x5d3540)
    box(x-d*53,y-10,22,25,0x38202e)
    box(x-d*53,y-7,30,4,brass,164)
    box(x-d*52,y-14,11,8,0xffb765,177)
    box(x,y-11,9,16,0x372438)
    bar(x+d*6,y-28,x-d*68,y-28,3,0xd8914a)
    local a=-d*b.age*11
    for j=0,2 do
        local u=x-d*(9+22*j)
        disk(u,y-39,10,0x251926)
        rim(u,y-39,9,0xd99153,1.6,212,18)
        for k=0,2 do spoke(u,y-39,a+120*k,0,8,1.7,0xe58b50) end
    end
    bar(x-9*d+6*cos(a),y-39+6*sin(a),x-53*d+6*cos(a),y-39+6*sin(a),2.3,0xffd997)
end
function scenes.steam(t,last,s)
    factory(t,last)
    if not s then return end
    if s.engine and not s.engine.dead then drawEngine(s.engine) end
    if s.gears then
        for d=-1,1,2 do
            local b=s.gears[d]
            if not b.dead and b.track then
                local f=sin(math.min(40,b.age)*2.25)
                rim(b.cx,101,47*f,0xf6bd76,2,122)
                for i=0,7 do spoke(b.cx,101,b.start+45*i+b.age*b.omegaGear,8*f,47*f,2,0xf6bd76,103) end
                disk(b.cx,101,6*f,brass,176)
            end
        end
    end
    if s.gauge then
        local pointer
        for i,b in ipairs(s.gauge) do
            if not b.dead then
                pointer=pointer or b
                bar(b.x, b.y, b.x*.91,58+(b.y-58)*.91,2,0xffdfa4,157)
            end
        end
        if pointer then
            local a=math.max(0,math.min(180,(pointer.age-31)*10/6))
            bar(0,58,-pointer.sign*127*cos(a),58+115*sin(a),2.1,0xff8352,190)
            disk(0,58,5,brass)
        end
    end
    if s.weights then
        for d=-1,1,2 do
            local b=s.weights[d]
            if not b.dead then
                bar(0,189,b.x,b.y,2,0xffc785,155)
                bar(0,54,b.x,b.y,2,0xffc785,155)
            end
        end
    end
end


-- 星舵。船舷在波峰上起伏，三帆各自鼓起，桅杆上的信号旗跟随风向摆动。
local gold=0xffd479
function actors.voyage(x,y,t)
    glow(x,y,57,0x47defb,147)
    local h=y+2*sin(3*t)
    for i=0,12 do
        local u=(t+7*i)%42
        disk(x-39+6*i+4*sin(7*u),h-19-5*cos(i*30)+4*cos(6*u+i*73),3+u*.047,0xa3f5ff,216-4*u)
    end
    tint('white',0x10284b)
    quad(x-37,h-3,x+38,h-5,x+20,h-24,x-22,h-24)
    bar(x-38,h-4,x+38,h-6,3,gold)
    bar(x-33,h-11,x+31,h-13,2,0x2db3c8)
    for i=-2,2 do disk(x+i*10,h-17,2.2,gold) end
    bar(x-22,h-24,x+21,h-24,2,gold)
    bar(x+30,h-9,x+48,h+6,2.2,gold)
    bar(x-3,h-5,x-3,h+43,2,gold)
    for d=-1,1,2 do bar(x-3,h+35,x+d*37,h-5,1,0xffeaad) end
    for j=-1,1 do
        local u=x-3+j*21
        local w=j==0 and 12 or 7
        local v=h+(j==0 and 34 or 19)
        bar(u,h-5,u,v+1,1.4,gold)
        bar(u-w,v,u+w,v,2.4,gold)
        local a=u-w
        local z=v
        for i=1,6 do
            local c=u-w+sin(i*30)*(3+1.3*sin(3*t+j*45))-i*.6
            local q=v-(v-h-1)*i/6
            tint('white',j==0 and 0xfff5d6 or 0x83dee6)
            quad(a,z,a+2*w,z,c+2*w,q,c,q)
            a,z=c,q
        end
        bar(a,z,a+2*w,z,2,0xfbb266)
    end
    gem(x-1,h+17,6,10,0xdd5434)
    gem(x-1,h+17,9,4,0xdd5434)
    gem(x-1,h+17,3,5,0xffdf7a)
    facet(0xff5139,x-3,h+45,x-24,h+41+3*sin(5*t),x-3,h+37)
    disk(x-3,h+45,2,gold)
    for d=-1,1,2 do
        local u=x+d*29
        for j=0,2 do
            bar(u+d*j*4,h-16-j*2,u+d*(j*4+9),h-10-j*4+3*cos(t*4+j*60),1.6,0xd6fcff)
        end
    end
end

local function stars(t,c)
    for i=0,49 do
        local x,y=173*i%384-192,49+(89*i)%177
        local a=122+61*sin(t*1.7+i*53)
        if i%7==0 then
            gem(x,y,1,4,c,a)
            gem(x,y,3,1,c,a)
        else disk(x,y,1,c,a) end
    end
end
base.voyage=0x091931
local function ocean(t,last)
    glow(-102,129,228,last and 0x8a6669 or 0x477e89,157)
    stars(t,0xe4faff)
    disk(-121,148,38,0xb09068)
    disk(-110,158,35,0x1d364c)
    for j=0,3 do
        local x=(t*.16+j*118)%468-256
        bar(x,91+j*11,x+74,91+j*11,2,0x55778d,116)
    end
    for i=0,6 do
        local x=i*58-189
        facet(0x122744,x-32,16,x+45,16,x+14,34+26*cos(i*116))
    end
    -- 岬角与远灯
    facet(0x0c1f32,83,18,152,59,194,18)
    box(150,70,11,39,0x14283c)
    box(150,92,16,9,0xb4875f)
    facet(0x14283c,138,97,162,97,150,106)
    glow(150,91,35,gold,145)
    for j=0,5 do
        local h=23-42*j
        local z
        tint('white',({0x19405b,0x123451,0x102a48,0x0a243c,0x0c2135,0x081c32})[j+1])
        for i=0,24 do
            local v=h+(3+j)*sin(i*32+55*j+t*.9)+4*sin(i*64+31*j-t*1.3)
            if i>0 then quad(i*16-208,z,i*16-192,v,i*16-192,-224,i*16-208,-224) end
            z=v
        end
    end
    for i=0,69 do
        local x=i*103%384-192+6*sin(t+i*21)
        local h=17-i*157%243
        box(x,h,8+i%19,.9,0x69bdc7,42+24*sin(t*2+i*36))
        if i<27 then box(-121+12*sin(t*1.7+i*119),18-i*5,37-.9*i+8*cos(t+i*74),1.6,gold,101-3*i) end
    end
end
function scenes.voyage(t,last,s)
    ocean(t,last)
    if not s then return end
    for d=-1,1,2 do
        local b=s.anchors and s.anchors[d]
        if b and not b.dead and b.track then
            tint('white',0xa1dce8,171)
            for h=b.y+9,230,10 do oval(b.x,h,2.9,6,0,8,1.4) end
        end
        b=s.lamps and s.lamps[d]
        if b and not b.dead then
            local a,x,y=b.light,b.x,b.y
            tint('white',0x193953,210)
            quad(x-8,y,x+8,y,x+17,19,x-17,19)
            bar(x-15,y-12,x+15,y-12,3,gold,160)
            for j=1,3 do bar(x-10,y-25*j,x+10,y-25*j+6,5,0x638698,144) end
            if a then
                tint('white',0xffed9d,47)
                quad(x,y,x+526*cos(a-3),y+526*sin(a-3),x+526*cos(a+3),y+526*sin(a+3),x,y)
                spoke(x,y,a,0,526,1.4,0xffe08f,159)
            end
            glow(x,y,50,gold,148)
        end
        b=s.stars and s.stars[d]
        if b and not b.dead then
            bar(0,206,b.x,b.y,2,gold,175)
            disk(0,206,4,gold,210)
        end
    end
end

-- 绮游。小海豹托住转动的皮球，球心和鼻尖一起左右摆动。
local cream,pink,cyan=0xfff3d8,0xff5483,0x50efe0
function actors.park(x,y,t)
    glow(x,y,61,0xff5384,122)
    for d=-1,1,2 do
        local a=16+28*sin(4*t+60*d)
        local u,v=x+38*d*cos(a),y-21+28*sin(a)
        bar(x+12*d,y-23,u,v,9,0x90dcf5)
        disk(u,v,5,0xb8e9ff)
        bar(x,y-29,x+19*d,y-36+d*4*sin(t*4),10,0x90dcf5)
    end
    disk(x,y-20,16,0x90dcf5)
    disk(x,y-21,12,cream)
    for j=-4,4 do
        disk(x+5*j,y-18+j*j*.39,5,j%2==0 and pink or cream)
    end
    gem(x,y-20,5,7,gold)
    local u=x+4*sin(t*3)
    disk(u,y+2,20,0x95dcf6)
    disk(u,y+2,18,cream)
    for d=-1,1,2 do
        local z=u+d*9
        disk(z,y+4,3.2,0x2c1a43)
        disk(z-1,y+5,1.2,0xffffff)
        disk(u+13*d,y-2,3.1,0xff9297)
        for j=0,2 do bar(u+d*9,y-3-j*2,u+d*25,y-1-j*5,.9,cream) end
        bar(u,y+2,u+d*4,y-4,1.4,0x352447)
        bar(u+d*4,y-4,u+d*7,y-2,1.4,0x352447)
    end
    disk(u,y+11,5,pink)
    disk(u-1,y+13,1.5,0xffffff)
    local v=y+29
    disk(u,v,13.7,cream)
    for i=0,7 do
        local a=i*45+t*2
        tint('white',i%2==0 and pink or cyan)
        quad(u,v,u+13*cos(a),v+13*sin(a),u+13*cos(a+22.5),v+13*sin(a+22.5),u+13*cos(a+45),v+13*sin(a+45))
    end
    for i=0,4 do
        local a=90+i*72-t
        facet(gold,u+8*cos(a),v+8*sin(a),u+4*cos(a-90),v+4*sin(a-90),u+4*cos(a+90),v+4*sin(a+90))
    end
end

base.park=0x211536
local function tent(x,y,w)
    local top=y+w*.67
    bar(x,top,x,top+22,1.7,0x95769d)
    facet(0xa84368,x,top+23,x+19,top+18,x,top+12)
    for i=-4,3 do
        local u=x+i*w/4
        local v=y+math.abs(i+.5)*3
        facet(i%2==0 and 0x873462 or 0x513558,u,v,u+w/4,v,x,top)
        box(u+w/8,v-44,w/4,88,i%2==0 and 0x52244f or 0x38204b)
        disk(u+w/8,v,2,gold,156)
    end
end
local function midway(t,last)
    glow(0,65,282,last and 0xde466e or 0x843e79,167)
    stars(t,0xffd2d4)
    tent(-122,-8,76)
    tent(147,7,57)
    tent(48,-34,85)
    for j=0,2 do
        local u,v
        for i=0,32 do
            local x=-192+12*i
            local h=182-j*22+29*cos(10*i+j*54)
            if u then bar(u,v,x,h,1.3,0x533363) end
            if i%2==0 then
                disk(x,h-2,1.9,({gold,cyan,pink})[(i+j)%3+1],123+64*sin(3*t+27*i))
            end
            u,v=x,h
        end
    end
    box(0,-151,384,146,0x191330)
    local u,v
    for i=0,48 do
        local x=-192+i*8
        local h=-84+30*sin(i*8)+27*sin(i*18+48)
        if u then
            bar(u,v,x,h,3,0x553052)
            bar(u,v-8,x,h-8,2,0x553052)
        end
        if i%4==0 then
            bar(x,h-6,x,-224,4,0x342043)
            bar(x,h-17,x+32,-217,2,0x342043)
        end
        disk(x,h,1.1,i%2==0 and cyan or pink,70+46*sin(i*17-t*3))
        u,v=x,h
    end
end
local function active(list)
    if list then
        for _,b in ipairs(list) do if not b.dead then return true end end
    end
end
function scenes.park(t,last,s)
    midway(t,last)
    if not s then return end
    if active(s.gondolas) then
        for d=-1,1,2 do bar(0,96,d*67,-47,5,0x995579) end
        rim(0,96,99,0xffc076,2.2,165,64)
        rim(0,96,92,0xff8cb2,1.6,131,64)
        for _,b in ipairs(s.gondolas) do
            if not b.dead then bar(0,96,b.x,b.y,2,0xffc076,146) end
        end
        disk(0,96,10,pink,210)
        gem(0,96,5,9,gold)
    end
    if active(s.horses) then
        tint('white',0xb579af,164)
        oval(0,104,142,42,0,64,1.6)
        for j=-5,4 do
            local u=j*30
            tint('white',j%2==0 and 0xf65179 or 0xffba74,124)
            quad(u,172,u+30,172,0,208,0,208)
        end
        for _,b in ipairs(s.horses) do
            if not b.dead then bar(b.x,b.base-30,b.x,172,2,gold,156) end
        end
    end
    if active(s.cars) then
        local u,v
        for n=0,240,4 do
            local x,y=s.railPoint(n,s.cars[1].sign)
            if u then
                bar(u,v,x,y,3.6,0x96526e)
                bar(u,v,x,y,1.1,0xffd47c,208)
            end
            if n%8==0 then disk(x,y,2,0xffc298,186) end
            u,v=x,y
        end
    end
    if s.phase.attack=='trampoline' then
        for _,b in ipairs(s.live) do
            if b.trampoline and b.age<=54 and not b.dead then
                local h=math.min(56,b.y)-10
                for d=-1,1,2 do
                    bar(b.x,h,b.x+30*d,46,2.5,cyan,179)
                    bar(b.x+30*d,46,b.x+30*d,22,3,0x9d577e)
                end
            end
        end
    end
    if s.towers then
        for j=-3,3 do
            for _,b in ipairs(s.towers[j]) do
                if b.track and not b.dead then
                    local x=j*51
                    bar(x,28,x,184,4,0xa1619e,151)
                    bar(x-21,b.y-6,x+21,b.y-6,2.5,cyan,193)
                    for k=-1,1 do
                        local lit=b.start-b.age>60*(k+1)
                        disk(x+8*k,184,3,lit and gold or 0x52345c)
                    end
                    break
                end
            end
        end
    end
end
end
