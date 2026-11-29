-- 真实负体术半径阶段：模拟安卓拒绝负 a/b，检查碰撞阶段及原始有符号半径计算。
arg={'th38-signed-contact-radius'}
local f=assert(io.open('tools/check_stage.lua'));local source=f:read('*a');f:close()
assert(loadstring(source:sub(1,assert(source:find('if path == "--all" then',1,true))-1)))()
AndroidPlatform={}
local C=dofile('THlib/native_actor_collision.lua')
local function strict(o)
    local values={a=o.a or 0,b=o.b or 0}
    rawset(o,'a',nil);rawset(o,'b',nil)
    local previous=getmetatable(o) or {}
    return setmetatable(o,{
        __index=function(t,k)
            if k=='a' or k=='b' then return values[k] end
            local index=previous.__index
            if type(index)=='function' then return index(t,k) elseif index then return index[k] end
        end,
        __newindex=function(t,k,v)
            if k=='a' or k=='b' then
                assert(type(v)=='number' and v>=0,'安卓拒绝负判定半径 '..k..'='..tostring(v));values[k]=v
            elseif previous.__newindex then previous.__newindex(t,k,v)
            else rawset(t,k,v) end
        end,
    })
end
local originalNew=New
New=function(class,...) return strict(originalNew(class,...)) end
local R=dofile('mod/GAME/th38/runtime.lua')
local keys={'EXA/boss1/3','EXA/boss2/19','EXA/boss2/8','L/stage4/bossA/2','L/stage4/bossA/7',
    'L/stage4/bossB/2','L/stage4/bossB/3','L/stage4/bossB/7','L/stage5/boss2/9'}
local negative,bodies,points=0,0,0
local last
for _,key in ipairs(keys) do
    local host=strict({_live=true,x=0,y=100,hp=100000,colli=true})
    local c=R.controller(host,key)
    local actors={}
    for _,s in ipairs(c.entities) do if s.kind=='boss' then
        local o=s.native or s.main and host;local p=assert(o.native_actor_collision)
        o.colli=true;actors[#actors+1]={o,p,s.settings};bodies=bodies+1
        if s.settings.a51_1<0 then negative=negative+1;last=o end
    end end
    C.begin()
    for _,entry in ipairs(actors) do
        local o,p,e=unpack(entry);local radius=e.a51_1*.48
        assert(p.contact[1]==radius and p.contact[2]==radius,'源体术参数被取绝对值或截断')
        assert(o.a>=0 and o.b>=0,'负数仍写入宿主')
        for _,playerRadius in ipairs({.48,.72,6}) do
            local total=radius+playerRadius
            for _,distance in ipairs({0,math.max(0,total)-.0001,math.max(0,total)+.0001}) do
                distance=math.max(0,distance)
                local player={A=playerRadius,x=o.x+distance,y=o.y}
                local expected=total>0 and distance*distance<total*total
                assert(C.contact(player,o)==expected,'有符号体术边界变化：'..key..'/'..radius..'/'..playerRadius)
                -- 目前所有负值源半径均为圆；宿主零半径粗筛覆盖精确命中区域。
                if expected then assert(distance<o.a+playerRadius,'宿主粗筛漏掉真实命中') end
                points=points+1
            end
        end
    end
    C.shots()
    for _,entry in ipairs(actors) do local o,p,e=unpack(entry)
        assert(o.a==e.a51_2*.48 and o.b==e.a51_2*.48,'受弹半径被体术修复改变')
    end
    C.finish()
    R.clear(c)
end
assert(negative>0 and last,'未覆盖真实负体术阶段')
-- 同一宿主从负体术阶段切到正常阶段，不能残留粗筛外框。
last._live,last.colli=true,true
C.bind(last,19.2,19.2,'ellipse',9.6,9.6,'ellipse')
C.begin();assert(last.a==9.6 and last.b==9.6,'正常阶段残留旧的零半径外框');C.shots();C.finish()
assert(last.a==19.2 and last.b==19.2)
-- followSize 分支重新获取正尺寸后，粗筛缓存也要随之失效。
C.bind(last,19.2,19.2,'ellipse',-.48,-.48,'ellipse').followSize=true
C.begin();assert(last.a==19.2 and last.b==19.2,'跟随尺寸后残留旧粗筛外框');C.shots();C.finish()
print(('PASS 雪莲华%d个阶段、%d个Boss身体（%d个负体术）、%d个边界；安卓非负尺寸、受弹恢复及阶段重绑'):format(#keys,bodies,negative,points))
