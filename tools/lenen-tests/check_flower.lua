-- Boundary tests for Le02 stage six. Generate the exact cloud-flower values
-- through native enemy and spell events without writing the gauge directly.
local api=dofile('mod/GAME/ports/lenen/api.lua')
local rows=dofile('Resources/LenEn/Le02/catalog.lua')
local bases=dofile('Resources/LenEn/Le02/rewards.lua')
local road,spell
for _,row in ipairs(rows) do
    if row.id==550358 then road=row end
    if row.id==550331 then spell=row end
end
local function check(target,stock)
    local pilot=api.pilot(2,0,42)
    local spells=target%10==9 and 3 or 0
    for _=1,spells do
        local phase=api.open(2,spell,42)
        api.step(phase,192,390,spell.hp)
        api.finish(pilot,phase,bases[spell.id],true,false)
        api.close(phase)
    end
    local kills=(target-spells*343)/10
    while kills>0 do
        local wave=api.road(2,road,42)
        local before=kills
        for _=1,road.ticks do
            local frame=api.step(wave,192,390,0)
            for i=0,frame.live-1 do
                local enemy=frame.enemies[i]
                api.drop(pilot,wave,enemy.slot)
                api.defeat(wave,enemy.slot)
                kills=kills-1
                if kills==0 then break end
            end
            if kills==0 then break end
        end
        assert(kills<before)
        api.close(wave)
    end
    local first=api.shoot(pilot,192,390,0,false,false)
    assert(first.flower==target)
    assert(api.exchange(pilot)==(stock>0))
    assert(not api.exchange(pilot))
    local power=first.power
    for tick=1,600 do
        local a=api.shoot(pilot,192,390,power,false,false)
        power=a.power
        local spent=math.min(stock,math.max(0,math.floor((tick-100)/60)+1))
        local gained=math.min(stock,math.max(0,math.floor((tick-200)/60)+1))
        assert(a.flower==target-1000*spent,tick)
        assert(a.lives==gained,tick)
    end
    api.close(pilot)
    print(target,stock)
end
check(2999,0)
check(3000,3)
check(3999,3)
check(4000,4)
check(4999,4)
check(5000,5)
