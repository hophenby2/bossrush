local api=dofile('mod/GAME/ports/lenen/api.lua')
local game=assert(tonumber(arg[1]))
local rows=dofile(('Resources/LenEn/Le%02d/catalog.lua'):format(game))
local seen,errors={},0
local function probe(row)
    local p=(row.road and api.road or api.open)(game,row,42)
    local peak,beams,invalid,activated=0,0,0,0
    for tick=0,math.min(tonumber(arg[3]) or row.ticks,row.ticks)-1 do
        local a=api.step(p,32+math.abs(tick%640-320),400-math.abs(tick%160-80),row.hp or 0)
        assert(a.tick==tick+1+(row.start or 0))
        activated=a.activated
        peak,beams,invalid=math.max(peak,a.count),math.max(beams,a.beams),a.invalid
        if a.x~=a.x or a.y~=a.y then error('invalid boss position') end
    end
    api.close(p)
    if row.road and (tonumber(arg[3]) or row.ticks)>=row.ticks then
        assert(activated==row.expected,'spawn count mismatch')
    end
    return ('peak=%d lasers=%d dropped=%d spawned=%d'):format(peak,beams,invalid,activated)
end
io.stdout:setvbuf('line')
for _,row in ipairs(rows) do
    local key=row.road and row.road*10+row.slot or row.routine
    if (not arg[2] or row.stage==tonumber(arg[2])) and
       (arg[4]=='all' or (arg[4]=='roads' and row.road) or (not arg[4] and (row.rank==1 or row.rank==4) and not seen[key])) then
        seen[key]=true
        local ok,detail=pcall(probe,row)
        print(ok and 'OK' or 'FAIL',row.id,row.stage,row.slot,('%x'):format(key),detail)
        if not ok then errors=errors+1 end
    end
end
assert(next(seen) and errors==0,tostring(errors)..' cases failed')
