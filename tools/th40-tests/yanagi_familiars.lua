-- 用真实MBG阶段检查：使魔绑定子发射器后仍能受弹，击破时子发射器停止。
arg[1]='th38-native-runtime'
local f=assert(io.open('tools/check_stage.lua','rb'));local s=f:read('*a');f:close()
assert(loadstring(s:sub(1,assert(s:find('if path == "--all" then',1,true))-1)))()
New=function(cls,...)
    local o={class=cls,_live=true,timer=0,ani=0,x=0,y=0,vx=0,vy=0}
    if cls.init then cls.init(o,...)end
    return o
end
local N=dofile('mod/GAME/th40/native.lua');N.load()
for name in pairs(dofile('mod/GAME/th40/sounds.lua'))do N.sounds[name]=name end
N.presentation=assert(loadfile('mod/GAME/th40/presentation.lua'))(N)
local data=dofile('mod/GAME/th40/phases.lua')
local checked,enemies,bullets=0,0,0
for _,route in ipairs({'A','B','C','D'})do
    lstg.var.th38_route=route
    for _,meta in ipairs(data.phases)do if meta.id==68021 or meta.id==68041 then
        local owner={x=0,y=100,hp=meta.hp,_live=true}
        local run=N.new(owner,meta)
        if meta.begin then meta.begin(run.host,N)end
        local seen={}
        local previous=enemies
        for frame=1,1200 do
            N.tick(owner,meta)
            for _,o in ipairs(run.enemies)do
                local parent=o.parent
                if o.emitter and parent and IsValid(parent) and not parent.th38_removed and not seen[parent] then
                    if parent.mode=='enemy' and parent.age>=9 then
                        assert(parent.group==GROUP.ENEMY and not parent.invincible,'挂发射器的使魔被移出受弹组：'..meta.id..':'..route)
                        assert(parent.colli,'使魔出生保护结束后仍未开放判定')
                        seen[parent]=true;enemies=enemies+1
                        -- 这里只检查死亡后的绑定生命周期；实际受弹另由Sub原生碰撞检查。
                        parent.hp=0
                        N.update(o)
                        assert(o.th38_removed,'使魔击破后子发射器仍继续工作')
                    elseif parent.mode=='bullet' then
                        assert(parent.invincible and parent.group==GROUP.INDES,'挂发射器弹体的原作不可消弹规则改变')
                        seen[parent]=true;bullets=bullets+1
                    end
                end
            end
        end
        if meta.id==68021 then assert(enemies>previous,'柳下妖蝉路线未覆盖真实绑定使魔：'..route)end
        N.stop(owner);checked=checked+1
    end end
end
assert(enemies>0,'未覆盖柳下妖蝉的真实绑定使魔')
assert(bullets>0,'未覆盖真实绑定弹体')
print(string.format('使魔受弹分组/死亡解绑检查通过：%d阶段路线，%d只绑定使魔，%d颗绑定弹体。',checked,enemies,bullets))
