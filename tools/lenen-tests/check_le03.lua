-- Le03 1.21a. Test both halves of a team without injected shots or movement.
local api=dofile('mod/GAME/ports/lenen/api.lua')
local root='Resources/LenEn/Le03/'
local rows=dofile(root..'catalog.lua')
local bases=dofile(root..'rewards.lua')
local stages,seen,attacks,roads={}, {},0,0
local last
for _,row in ipairs(rows) do
    assert(not seen[row.id]);seen[row.id]=true
    stages[row.stage]=true
    if row.road then roads=roads+1
    else
        attacks=attacks+1
        if row.changes then
            assert(row.stage==6 and row.slot==7 and #row.changes==4)
            last=last or row
        end
    end
end
assert(#stages==8 and attacks==1128 and roads==184 and last)
for team=0,3 do
    local p=api.pilot(3,team,42)
    local function fire(member)
        local peak=0
        for i=1,240 do
            local s=api.shoot(p,192,380,500,i%80~=0,i>120)
            assert(s.member==member and s.reservePower==500 and s.power==500)
            assert(s.reserveX==s.reserveX and s.reserveY==s.reserveY)
            peak=math.max(peak,s.count+s.beams)
        end
        assert(peak>0)
        return peak
    end
    local front=fire(0)
    assert(not pcall(api.flash,p))
    for _=1,80 do api.graze(p) end
    assert(api.flash(p)==1)
    local back=fire(1)
    local ticks=api.bomb(p,1,3)
    assert(ticks>0)
    for _=1,ticks+2 do assert(api.shoot(p,192,380,500,false,true).member==0) end
    local remaining=api.miss(p,192,380,500)
    local s=api.shoot(p,192,380,remaining,false,false)
    assert(s.member==1 and s.reservePower==400 and s.drops==10)
    print('team',team,front,back,ticks)
    api.close(p)
end
local b=api.open(3,last,42)
local phase=-1
for tick=1,last.ticks do
    local s=api.step(b,192,380,last.hp)
    assert(s.titleIndex==phase or s.titleIndex==phase+1)
    phase=s.titleIndex
end
assert(phase==4)
api.close(b)
local n=0
for _,row in ipairs(rows) do
    if not row.road and (arg[1]=='all' or row.character==0 and (row.rank==1 or row.rank==4)) then
        local actor=api.pilot(3,row.character,42)
        local phaseVM=api.open(3,row,42)
        local v=api.step(phaseVM,192,380,row.hp)
        local score=row.effect>0 and assert(bases[row.id]) or 0
        local a=api.finish(actor,phaseVM,score,false,false)
        -- 42d4d5 divides by ten, then 4deebc and 4deeeb both credit the
        -- amount when the pilot has zero souls (base plus multiplier).
        assert(a.bonus==2*math.floor(score/10),row.id)
        assert(a.phaseDrops>0 and a.cancelDrops==v.count,row.id)
        assert(a.drops==a.phaseDrops+a.cancelDrops,row.id)
        assert(not pcall(api.finish,actor,phaseVM,score,false,false))
        api.close(actor);api.close(phaseVM)
        n=n+1
    end
end
print('checked',n,'attacks',roads,'roads',phase+1,'titles')
