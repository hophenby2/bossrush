-- 只推进独立攻击时钟，按完整时限检查发射、运动、消弹和退场。
local C=dofile('mod/GAME/solo/catalog.lua')
local M=dofile('mod/GAME/solo/patterns.lua')
local ids,byAttack={},{}
local function run(p)
    local s=M.new(p)
    local peak=0
    for t=0,p.seconds*60-1 do
        local count=M.step(s,96*math.sin(t*.021),-164+22*math.cos(t*.03))
        assert(s.t==t and math.abs(s.x)<100 and s.y>60 and s.y<170,p.name)
        if t==0 then assert(count>0 and s.x==0 and s.y==116) end
        peak=math.max(peak,#s.live)
        for i,b in ipairs(s.live) do
            assert(not b.dead and (b.age==0)==(i>#s.live-count),'新生弹的顺序或首帧错误')
            assert(b.age<b.life and math.abs(b.x)<=224 and math.abs(b.y)<=272,p.name)
            assert(b.v>=0 and b.a==b.a and b.color>=1 and b.color<=16,p.name)
            if b.release then
                assert(b.release%1==0 and b.release>b.brake and b.release<b.life,p.name)
                if b.age==b.release then assert(b.v==b.target,p.name) end
            end
        end
    end
    -- 停止 Boss 发弹，让场内母弹自行结束，检查派生弹也能全部退场。
    s.attack=function() end
    for i=1,1080 do
        if #s.live==0 then break end
        M.step(s,0,-176)
    end
    assert(#s.live==0 and peak>0,p.name)
    return peak
end
assert(#C.fights==20)
local reference=dofile('mod/GAME/th37/catalogue.lua').chapters[6].bosses[2].cards
assert(#reference==10)
for i,f in ipairs(C.fights) do
    assert(C.byKey[f.key]==f and #f.phases==(f.key=='river' and 1 or i<=3 and 5 or 10))
    for j,p in ipairs(f.phases) do
        assert(not ids[p.id] and p.id==920000+100*i+j and not byAttack[p.attack])
        if f.key=='river' then
            assert(f.bodiless and p.id==922001 and p.survival and not p.normal and p.seconds==127)
        elseif i<=3 then
            assert((not not p.normal)==(j==1 or j==3))
        else
            assert(p.normal==not reference[j].spell and p.seconds==reference[j].seconds)
            assert(p.survival==(reference[j].flag=='TIME'))
        end
        ids[p.id],byAttack[p.attack]=true,p
        print(('%s  %s  峰值 %d'):format(p.id,p.name,run(p)))
    end
end
local function sample(key,t)
    local s=M.new(byAttack[key])
    for _=0,t do M.step(s,0,-176) end
    return s
end
-- 水母年龄 10 帧拉出触须，12 帧开伞。在开伞前消弹，下一帧不能再有伞缘。
local jelly=sample('medusa',11)
assert(#jelly.live==3 and jelly.live[1].track)
jelly.live[1].dead=true
assert(M.step(jelly,0,-176)==0 and #jelly.live==2)
assert(#sample('medusa',12).live==16)
-- 星链先后放出，最后亮起的主星先行。
local chart=sample('chart',125)
local stars={}
for _,b in ipairs(chart.live) do
    if b.style=='star_big' then stars[#stars+1]=b end
end
assert(#stars==7 and stars[1].v==0 and stars[7].v==1.8)
-- 同一时刻产生的两色弹相差 24 帧重启。
local twin=sample('equinox',49)
local dark,light=0,0
for _,b in ipairs(twin.live) do
    if b.age==41 and b.color==15 and b.v==0 then dark=dark+1 end
    if b.age==41 and b.color==16 and b.v==1.85 then light=light+1 end
end
assert(dark==5 and light==5)
-- 三张末符的追加层均在第二轮才出现。
local function births(key,t,predicate)
    local n=0
    for _,b in ipairs(sample(key,t).live) do
        if b.age==0 and predicate(b) then n=n+1 end
    end
    return n
end
for _,test in ipairs({
    {'moonsea',50,312,28,function(b) return b.style=='ball_small' end},
    {'nova',54,336,1,function(b) return b.style=='star_big' end},
    {'equinox',15,300,15,function(b) return b.i~=nil end},
}) do
    local key,t,cycle,n,filter=unpack(test)
    assert(births(key,t,filter)==0 and births(key,t+cycle,filter)==n,key)
end
-- 每场末符以 360 帧为一轮。前两轮、第三至四轮、第五轮起依次增层。
for _,test in ipairs({
    {'vernal',46,1,176,72},
    {'festival',30,18,0,12},
    {'equinoxFall',35,17,125,9},
    {'solstice',12,11,44,7},
    {'skylight',15,11,84,40},
    {'awakening',71,2,162,12},
    {'epilogue',55,2,162,14},
    {'blackout',78,1,174,68},
    {'barque',109,27,152,2},
    {'jar',49,3,128,74},
    {'daybreak',56,2,205,96},
    {'mantle',76,1,104,26},
    {'continueGame',74,1,152,19},
    {'industry',72,36,156,64},
    {'homeport',44,25,156,72},
    {'closing',55,1,193,24},
}) do
    local key,p,n,q,m=unpack(test)
    local function count(t) return births(key,t,function() return true end) end
    assert(count(720+p)-count(p)==n,key..' 第二层')
    assert(count(1440+q)-count(720+q)==m,key..' 第三层')
end
local firework=sample('salute',63)
firework.live[1].dead=true
assert(M.step(firework,0,-176)==0,'消弹后烟花仍然炸开')
assert(#sample('salute',64).live==60,'烟花爆点错误')
-- 天鲸在弹龄 5 帧成对留泡，提前清除母弹也要取消本帧派生。
local whale=sample('whale',4)
whale.live[1].dead=true
assert(M.step(whale,0,-176)==0 and #whale.live==0)
local bubble=sample('whale',57)
assert(bubble.live[2].age==52 and bubble.live[2].v==0)
M.step(bubble,0,-176)
assert(bubble.live[2].v==1.9)
-- 首粒砂从原点水平射出，48 帧抵达最远处，80 帧退至最大半径的三分之一。
local sand=sample('rewind',48)
local grain=sand.live[1]
assert(math.abs(grain.x-48*2.44)<1e-6 and grain.a==180)
for i=49,80 do M.step(sand,0,-176) end
assert(math.abs(grain.x-16*2.44)<1e-6 and not grain.track and grain.v==2.13 and grain.a==54)
-- 玩具兵一拍横走、下跳，下一拍换向回到原来的列。
local army=sample('toys',0)
local soldier=army.live[1]
local x,y=soldier.x,soldier.y
for i=1,18 do M.step(army,0,-176) end
assert(math.abs(soldier.x-x-18*2.35)<1e-6 and soldier.y==y)
for i=19,66 do M.step(army,0,-176) end
assert(math.abs(soldier.x-x)<1e-6 and math.abs(soldier.y-y+30*2.94)<1e-6)
-- 立方体八个顶点、十二条棱，每条棱五个内点。所有点在同一帧脱离。
local cube=sample('voxel',107)
local vertices,edges=0,0
for _,b in ipairs(cube.live) do
    if b.age==107 then
        assert(b.track)
        if b.style=='star_big' then vertices=vertices+1 else edges=edges+1 end
    end
end
assert(vertices==8 and edges==60)
M.step(cube,0,-176)
for _,b in ipairs(cube.live) do
    if b.age==108 then assert(not b.track and b.v>0 and b.gravity==.018) end
end
-- 消掉红秤盘，下一帧不能派生心形弹，另一侧仍按拍子落羽。
local scales=sample('scales',14)
scales.pans[1].dead=true
assert(M.step(scales,0,-176)==0 and not scales.pans[-1].dead)
for i=16,23 do M.step(scales,0,-176) end
assert(M.step(scales,0,-176)==7)
-- 三消时每颗糖独立派生。中间一颗提前消除，两侧保留六片碎星。
local row=sample('match',43)
row.live[2].dead=true
assert(M.step(row,0,-176)==6)
local gel=sample('jelly',0)
local center=gel.live[8]
local rebounds=0
while not center.dead do
    local dy=center.dy
    M.step(gel,0,-176)
    if dy<0 and center.dy>0 then rebounds=rebounds+1 end
end
assert(rebounds==2 and center.y< -272)
-- 彩窗跟随钟楼展开。第 91 帧只有十二个外尖脱离，内圈保持到第 143 帧。
local glass=sample('roseglass',90)
local function attached()
    local count=0
    for _,b in ipairs(glass.live) do
        if b.track then
            count=count+1
            local r=math.sqrt((b.x-glass.x)^2+(b.y-glass.y)^2)
            assert(math.abs(r-b.radius)<1e-6,'彩窗与钟楼偏心')
        end
    end
    return count
end
assert(attached()==96)
M.step(glass,0,-176)
assert(attached()==84)
for i=92,142 do M.step(glass,0,-176) end
assert(attached()==12)
M.step(glass,0,-176)
assert(attached()==0)
-- 飞石第 72 帧在预告位置碎裂，提前消除后不留碎片。
local rock=sample('obsidian',71)
local parent=rock.live[1]
assert(M.step(rock,0,-176)==24 and parent.dead)
for _,b in ipairs(rock.live) do
    if b.age==0 then assert(b.x==parent.tx and b.y==parent.ty) end
end
rock=sample('obsidian',71)
rock.live[1].dead=true
assert(M.step(rock,0,-176)==0)
-- 两球同时碰到最外侧砖列。少一块砖就少三颗星，消掉一颗球则另一侧独立结算。
local wall=sample('breakwall',17)
assert(M.step(wall,0,-176)==18)
wall=sample('breakwall',17)
wall.live[3].dead=true
assert(M.step(wall,0,-176)==15)
wall=sample('breakwall',17)
wall.live[1].dead=true
assert(M.step(wall,0,-176)==9)
local gates=sample('warp',47)
gates.live[1].dead=true
assert(M.step(gates,0,-176)==4)
for _,b in ipairs(gates.live) do
    if b.age==0 then assert(b.x==-153 and b.y==148 and b.color==8) end
end
-- 双齿轮每五帧各解开一齿。压力表的单个刻度和专列烟囱都能单独消掉。
local gears=sample('gears',93)
for t=93,129 do
    if t>93 then M.step(gears,0,-176) end
    local locked=0
    for _,b in ipairs(gears.live) do if b.track then locked=locked+1 end end
    assert(locked==64-8*math.floor((t-89)/5))
end
local gauge=sample('pressure',30)
gauge.gauge[1].dead=true
assert(M.step(gauge,0,-176)==0)
for i=32,36 do M.step(gauge,0,-176) end
assert(M.step(gauge,0,-176)==5)
local train=sample('express',29)
assert(M.step(train,0,-176)==8)
train=sample('express',29)
train.engine.dead=true
assert(M.step(train,0,-176)==0)
-- 灯塔仅沿六帧前的预告角发射。消掉右塔后不应再出现右侧的三粒。
local lights=sample('lighthouse',1)
local heading=lights.lamps[-1].light
for i=2,6 do M.step(lights,0,-176) end
lights.lamps[1].dead=true
assert(M.step(lights,0,-176)==3)
local middle=lights.live[#lights.live-1]
assert(middle.x==-164 and middle.a==heading and middle.a~=lights.lamps[-1].light)
lights=sample('lighthouse',169)
assert(lights.lamps[1].light)
M.step(lights,0,-176)
assert(not lights.lamps[1].light)
for i=171,174 do M.step(lights,0,-176) end
assert(M.step(lights,0,-176)==6)
-- 最低点的吊舱和回环顶点的头车各自发扇。碰碰车要在两车同时到达时才发星环。
for _,gone in ipairs({false,true}) do
    local wheel=sample('ferris',23)
    wheel.gondolas[10].dead=gone
    assert(M.step(wheel,0,-176)==(gone and 0 or 9))
    local ride=sample('coaster',119)
    ride.cars[1].dead=gone
    assert(M.step(ride,0,-176)==(gone and 0 or 11))
    local cars=sample('bumper',47)
    cars.bumper[1].dead=gone
    assert(M.step(cars,0,-176)==(gone and 1 or 30))
    assert((cars.bumper[-1].track~=nil)==gone)
end
print('十九战及长符共 176 段全时限、分层时序、母弹消除与退场检查通过')
