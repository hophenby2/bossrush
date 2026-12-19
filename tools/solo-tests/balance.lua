-- 无头估算：调用项目灵梦的实际射击函数，在中线定点持续射击，不吃强化、不放雷。
-- 只模拟单目标、直射矩形与诱导札转向，不能代替客户端碰撞实测。
local C=dofile('mod/GAME/solo/catalog.lua')
local M=dofile('mod/GAME/solo/patterns.lua')
local style=dofile('THlib/player/reimu/th10_style.lua')
local function noop() end
local shots={}
local env=setmetatable({
    Class=function() return {} end,LoadTexture=noop,LoadImage=noop,LoadImageGroup=noop,
    SetImageState=noop,SetImageCenter=noop,LoadAnimation=noop,SetAnimationState=noop,
    LoadPS=noop,CopyImage=noop,PlaySound=noop,lstg={var={man=0}},
    New=function(class,x,y,v,a,dmg)
        shots[#shots+1]={x=x,y=y,v=v,a=a,dmg=dmg,class=class}
    end,
},{__index=_G})
local loadPlayer=assert(loadfile('THlib/player/reimu/reimu.lua'))
setfenv(loadPlayer,env)()
local reimu=env.reimu_player
local function integrate(b,x,y)
    local main=b.class==reimu.bullets.square
    local row=main and style.mainShot or style.supportShot
    if not main then
        local dx,dy=x-b.x,y-b.y
        local step=900/(math.sqrt(dx*dx+dy*dy)+1)
        local diff=(math.deg(math.atan2(dy,dx))-b.a+180)%360-180
        b.a=b.a+math.min(step,math.max(-step,diff))
    end
    b.x,b.y=b.x+b.v*math.cos(math.rad(b.a)),b.y+b.v*math.sin(math.rad(b.a))
    local dx=math.max(0,math.abs(x-b.x)-row.hx/2)
    local dy=math.max(0,math.abs(y-b.y)-row.hy/2)
    return dx*dx+dy*dy<=14*14
end
local function defeat(phase)
    shots={}
    local player={timer=0,x=0,y=-176,class=reimu,sp={{},{},{},{}}}
    style.updateSupport(player)
    local position=M.new(phase).position
    local hp=phase.hp
    for t=0,phase.seconds*60-1 do
        player.timer=t
        reimu.shoot(player)
        local tick=math.max(0,t-(phase.normal and 30 or 60))
        local x,y=position(tick,phase.normal and 66 or 39)
        local factor=math.max(0,math.min(1,(t-90)/150))
        for i=#shots,1,-1 do
            local b=shots[i]
            if integrate(b,x,y) then
                hp=hp-b.dmg*factor
                table.remove(shots,i)
            elseif math.abs(b.x)>224 or math.abs(b.y)>272 then
                table.remove(shots,i)
            end
        end
        if hp<=0 then return t/60 end
    end
    return phase.seconds
end
for _,fight in ipairs(C.fights) do
    local times={}
    for _,p in ipairs(fight.phases) do
        local t=p.survival and p.seconds or defeat(p)
        times[#times+1]=('%.1f'):format(t)
        assert(p.survival or t<p.seconds,p.name..' 超时')
    end
    print(fight.title..' 各段秒数  '..table.concat(times,'  '))
end
