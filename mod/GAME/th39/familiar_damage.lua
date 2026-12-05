-- Familiar.DecreasingHp：使魔自身承伤，非独立使魔可将输入伤害的一半传给原主人。
return function(R)
    function R.familiarFlag(config,index)
        local value=config[index]
        return value==true or type(value)=='string' and value:match('^%s*true%s*$')~=nil
    end
    function R.familiarMaster(o)
        local s=o.mhj
        local host=s and s.controller and s.controller.host
        return host~=o and host and IsValid(host) and host or nil
    end
    function R.damageFamiliar(o,amount,transfer)
        local handler=GetDamageHandler(o)
        if handler then handler(o,amount,transfer) end
    end
    return Class(enemy,{
        take_damage=function(o,amount,transfer)
            if o.native_actor_collision and o.native_actor_collision.noDamage then return end
            if o.protect or RogueAffixes and RogueAffixes.invulnerable(o) then return end
            enemy.take_damage(o,amount)
            if transfer==nil then transfer=o._mhj_familiar_transfer~=false end
            if not transfer or R.familiarFlag(o.mhj.familiarConfig,4) then return end
            local host=R.familiarMaster(o)
            if not host then return end
            -- 使用输入伤害，不能因使魔残血少而截断转伤；同一调用链已换算过原作单位。
            -- 原作机体走灯笼的共用受伤上限；宿主机体沿用现有的伤害单位与阶段倍率。
            if R.sourceMasterDamage then R.sourceMasterDamage(host,amount*.5)
            else Damage(host,amount*.5) end
        end,
        colli=function(o,shot)
            local previous=o._mhj_familiar_transfer
            o._mhj_familiar_transfer=not shot._drop_bomb
            enemybase.colli(o,shot)
            o._mhj_familiar_transfer=previous
        end,
    })
end
