-- Like Dreamer使用独立的死亡计时和逻辑坐标，在桥接层接入共用入场，保留免死雷分支。
return function(env,L)
    PlayerRespawn=PlayerRespawn or dofile('THlib/player/respawn.lua')
    local R=PlayerRespawn
    local cls=L.PlayerClass
    local settle,frame,colli=cls._settleDeath,cls.frame,cls.colli
    cls._settleDeath=function(p)
        local lives=lstg.var.lifeleft or 0
        settle(p)
        if (lstg.var.lifeleft or 0)<lives then R.commit(p) end
    end
    local read=env.KeyIsDown
    env.KeyIsDown=function(key)
        if R.locked(env.player) then return false end
        return read(key)
    end
    env.TouchInputMovement=function(p,...)
        if R.locked(p) then return end
        if TouchInputMovement then return TouchInputMovement(p,...) end
    end
    cls.frame=function(p)
        if p.lock or not L.runtime or not L.runtime.stage then return frame(p) end
        if p.__respawn and p.playerStateTimer==220 then R.enter(p) end
        local entering=p.__respawn and p.__respawn.age~=nil
        frame(p)
        R.frame(p)
        if p._miss_protect_version and p._miss_protect_version>=2 then p.protect=p.invulnerableFrames end
        if entering then
            p.ldX,p.ldY=L.Core.playerWorldPosition(p.x,p.y)
            L.runtime.cameraX=p.ldX
        end
    end
    cls.colli=function(p,...)
        if R.locked(p) then return end
        return colli(p,...)
    end
    cls[3],cls[5]=cls.frame,cls.colli
end
