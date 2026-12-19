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
assert(#C.fights==7)
local reference=dofile('mod/GAME/th37/catalogue.lua').chapters[6].bosses[2].cards
assert(#reference==10)
for i,f in ipairs(C.fights) do
    assert(C.byKey[f.key]==f and #f.phases==(i<=3 and 5 or 10))
    for j,p in ipairs(f.phases) do
        assert(not ids[p.id] and p.id==920000+100*i+j and not byAttack[p.attack])
        if i<=3 then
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
print('七战 55 段全时限、分层时序、母弹消除与退场检查通过')
