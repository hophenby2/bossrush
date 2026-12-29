-- Run against the 1.20a pilot VM. Compare the emitted item list with the
-- independent scene catalogue and check power, collection and score deltas.
local api=dofile('mod/GAME/ports/lenen/api.lua')
for game=1,2 do
    local root=('Resources/LenEn/Le%02d/'):format(game)
    for _,initial in ipairs({0,42,100,250,500}) do
        local p=api.pilot(game,0,42)
        local power=api.miss(p,192,300,initial)
        assert(power==math.max(0,initial-100))
        local first=api.shoot(p,192,400,power,false,false)
        assert(first.drops==10 and first.pickupCount==10)
        for i=0,9 do assert(first.pickups[i].kind==0) end
        local frame
        for _=1,150 do
            frame=api.shoot(p,192,60,power,false,false)
            power=frame.power
        end
        assert(frame.collected==10 and frame.pickupCount==0)
        print('miss',game,initial,power,frame.drops,frame.collected)
        api.close(p)
    end
    local r=dofile(root..'catalog.lua')[1]
    local rows=dofile(root..'road-'..r.road..'.lua')
    for _,initial in ipairs({0,500}) do
        local p=api.pilot(game,0,42)
        local m=api.road(game,r,42)
        local power,drops,kills=initial,0,0
        local current
        for tick=1,math.min(2200,r.ticks) do
            local enemies=api.step(m,180,85,0)
            for j=0,enemies.live-1 do
                local v=enemies.enemies[j]
                if v.age>70 then
                    local src=rows[v.slot+1]
                    for field=15,20 do if src[field]~=-1 then drops=drops+1 end end
                    api.drop(p,m,v.slot)
                    api.defeat(m,v.slot)
                    kills=kills+1
                end
            end
            current=api.shoot(p,180,85,power,true,true)
            assert(current.kills==kills and current.drops==drops,'drop list')
            assert(current.collected+current.pickupCount<=drops,'duplicate pickup')
            assert(current.power>=power and current.power<=500,'power')
            power=current.power
        end
        assert(current.collected>0 and power>0 and current.score>0)
        print(game,initial,kills,drops,current.collected,power,current.score,current.points)
        api.close(p)
        api.close(m)
    end
end
