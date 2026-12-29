local api=dofile('mod/GAME/ports/lenen/api.lua')
for game=1,2 do
    for pilot=0,game+1 do
        local p=api.pilot(game,pilot,42)
        local shots,beams,damage=0,0,0
        for tick=0,1199 do
            local a=api.shoot(p,192+100*math.sin(tick/60),380,tick<600 and 500 or tick%501,tick%90<75,tick%200<100)
            assert(a.tick==tick+1)
            for i=0,a.count-1 do
                local b=a.shots[i]
                if b.damage>0 then
                    shots=shots+1
                    damage=damage+b.damage
                    if tick%9==0 then api.remove(p,b.slot,b.age) end
                end
            end
            for i=0,a.beams-1 do
                local b=a.lasers[i]
                if b.active~=0 and b.damage>0 then
                    beams=beams+1
                    damage=damage+b.damage
                end
            end
        end
        print(game,pilot,shots,beams,damage)
        assert(shots>0 and damage>0)
        if pilot==1 or (game==2 and pilot==2) then assert(beams>0) end
        local duration=api.bomb(p,1,5)
        local durations=game==1 and {350,220,50} or {350,220,300,50}
        assert(duration==durations[pilot+1])
        local projectiles,burst=0,0
        for _=0,duration do
            local a=api.shoot(p,192,380,500,false,true)
            projectiles=math.max(projectiles,a.beams)
            burst=burst+a.bombDamage
        end
        assert(projectiles>0 or burst>0)
        api.close(p)
    end
end
