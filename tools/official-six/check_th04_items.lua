local I=dofile('mod/GAME/original/pc98/th04_items.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local ef={'base_points','awarded_points','yellow_point_number','shot_level_changed','bullets_cleared','hud_bombs_changed','hud_lives_changed','hud_point_items_changed','hud_dream_changed','extend_sound','playperf_raised'}
local pool,score,sequence,random
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local op,out=t[1],{}
    local function add(...)for i=1,select('#',...)do local n=select(i,...);out[#out+1]=type(n)=='boolean'and(n and 1 or 0)or n end end
    local function state(s)for _,k in ipairs(I.score_fields)do add(s[k])end end
    local function effect(e)for _,k in ipairs(ef)do add(e[k])end end
    if op=='N'then
        pool,score,sequence=I.new(),I.score(),{cycle=t[2]};local bytes={};for i=0,255 do bytes[i+1]=((255-i)*73+19)%256 end;random=V.random(bytes)
        for i=1,t[3]do random:next16()end
    elseif op=='S'then for i,k in ipairs(I.score_fields)do score[k]=t[i+1]end
    elseif op=='C'then effect(I.collect(score,t[2],t[3],t[4]~=0))
    elseif op=='D'then add(I.miss(score,t[2]).playperf_lowered)
    elseif op=='O'then add(I.overlaps(t[2],t[3],t[4],t[5]))
    elseif op=='A'then add(I.add(pool,t[2],t[3],t[4]))
    elseif op=='E'then add(I.add_enemy_drop(pool,t[2],t[3],sequence))
    elseif op=='M'then local r=I.add_miss(pool,random,t[2],t[3],t[4]);add(r.count,r.big_power_slot,r.discarded_distinct_slot,r.ring_samples_consumed)
        for _,e in ipairs(r.spawns)do add(e.pool_index,e.drop_slot,e.type,e.vx,e.vy)end
    elseif op=='R'then I.reset_stage(pool)
    elseif op=='G'then local kind=I.drop_next(sequence);add(kind==nil and -1 or kind)
    elseif op=='U'then
        local callbacks={};local old=out;out=callbacks
        local events=I.update(pool,score,t[2],t[3],t[4]~=0,t[5],function(e,s)add(1);effect(e);state(s)end,function(sound)add(2,sound)end)
        out=old;for i=0,31 do local e=events[i]or{collected=false,missed=false,x=0,y=0};add(e.collected,e.missed,e.x,e.y);effect(e.collection or I.collection());add(e.miss and e.miss.playperf_lowered or 0)end
        add(#callbacks);for _,n in ipairs(callbacks)do add(n)end
    elseif op=='P'then local points=I.splash_dots(pool.splashes);add(#points);for _,p in ipairs(points)do add(p.x,p.y)end
    else error(op)end
    add(pool.spawned,sequence.cycle,random.cursor);state(score)
    for i=0,31 do local e=pool.entities[i];for _,k in ipairs({'flag','x','y','px','py','vx','vy','type','pulled_to_player','unused','unknown','pattern'})do add(e[k])end end
    add(pool.splashes.cursor);for i=0,7 do local e=pool.splashes.entities[i];for _,k in ipairs({'flag','time','x','y','radius','previous_radius'})do add(e[k])end end
    for i,n in ipairs(out)do out[i]=string.format('%.0f',n)end;print(table.concat(out,' '))
end
