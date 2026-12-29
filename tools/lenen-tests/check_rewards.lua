-- Direct 1.20a VM checks. Use "all" to include each exported attack.
local api=dofile('mod/GAME/ports/lenen/api.lua')
local specials={
    -- 430090 / 429050, keyed by stage * 100 + slot.
    {[200]=3,[301]=4,[401]=3,[500]=3,[601]=4,[702]=4,[712]=4},
    {[200]=3,[301]=4,[401]=3,[501]=3,[601]=4,[701]=4,[712]=4},
}
local ordinary={1,1,0,0,0,0,0,7,7,7,2,2,2,2,2}
local function checkDropList(frame,drops)
    local counts={}
    for _,kind in ipairs(drops) do counts[kind]=(counts[kind] or 0)+1 end
    for i=0,frame.pickupCount-1 do
        local kind=frame.pickups[i].kind
        if kind~=6 then counts[kind]=assert(counts[kind])-1 end
    end
    for _,n in pairs(counts) do assert(n==0,'incorrect phase items') end
end
for game=1,2 do
    local path=('Resources/LenEn/Le0%d/'):format(game)
    local bases=dofile(path..'rewards.lua')
    local count=0
    local first
    for _,row in ipairs(dofile(path..'catalog.lua')) do
        if not row.road and (arg[1]=='all' or row.character==0 and (row.rank==1 or row.rank==4)) then
            local p=api.pilot(game,row.character,42)
            local b=api.open(game,row,42)
            local base=row.effect>0 and assert(bases[row.id]) or 0
            if base>0 and row.rank==1 then first=first or row end
            local a=api.step(b,192,380,row.hp)
            local r=api.finish(p,b,base,false,false)
            local special=specials[game][row.stage*100+row.slot]
            local drops=special and {special} or ordinary
            assert(r.bonus==math.floor(base/10),row.id)
            assert(r.cancelDrops==a.count and r.phaseDrops==#drops,row.id)
            assert(r.drops==a.count+#drops and r.flower==0 and r.captures==0)
            local step=api.shoot(p,192,430,0,false,false)
            checkDropList(step,drops)
            assert(not pcall(api.finish,p,b,base,false,false),'double settlement')
            api.close(p)
            api.close(b)
            count=count+1
        end
    end
    if arg[1]=='all' then assert(count==(game==1 and 825 or 1132)) end
    -- Verify an ordinary capture after 400 ticks, then use the same numerical
    -- bonus routine at full value to exercise the five extend thresholds.
    local p=api.pilot(game,0,42)
    local b=api.open(game,first,42)
    for _=1,400 do api.step(b,192,380,first.hp) end
    local r=api.finish(p,b,bases[first.id],true,false)
    assert(r.bonus==135000 and r.captures==1 and r.cancelDrops>0)
    api.close(b)
    assert(not api.exchange(p))
    local power=0
    for _=1,180 do
        r=api.shoot(p,192,85,power,false,false)
        power=r.power
    end
    assert(r.collected>0 and power>0)
    assert(r.totalPoints==20 and r.points==20,'HUD counters after first capture')
    for i=1,10 do
        local a=api.open(game,first,42)
        api.step(a,192,380,first.hp)
        r=api.finish(p,a,10000000,true,true)
        api.close(a)
        local earned=0
        for _,target in ipairs({10000000,20000000,30000000,50000000,100000000}) do
            if r.score>=target then earned=earned+1 end
        end
        assert(r.lives==earned)
        assert(r.flower==(game==1 and 0 or (i+1)*343))
    end
    assert(api.exchange(p)==(game==2))
    assert(not api.exchange(p))
    for _=1,600 do
        r=api.shoot(p,192,380,power,false,false)
        power=r.power
    end
    assert(r.lives==(game==1 and 5 or 8))
    assert(r.flower==(game==1 and 0 or 773))
    print('verified',game,count,r.lives,r.flower)
    api.close(p)
end
