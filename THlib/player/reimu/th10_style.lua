-- 项目灵梦复用风神录A型位置、射击时序、弹速与ANM；伤害按原DPS换算。
local M={}
local shot=dofile('mod/GAME/original/players/10.lua').pl00a
M.mainShot,M.supportShot=shot.levels[5].shots[1],shot.levels[5].shots[3]
M.mainDamage=2*M.mainShot.interval/4*1.2
-- 实际射击与不发弹的观测共用直射主炮定义；不把诱导札虚构成直线射击。
function M.mainEmission(p,emit)
    for slot=1,2 do
        emit(p.x+(slot==1 and 10 or -10),p.y,M.mainShot.speed,90,M.mainDamage,
            M.mainShot.hx/2,M.mainShot.hy/2,M.mainShot.interval,slot)
    end
end
local function animation(id,pooled)
    local A=OriginalANM
    local data=A.load(10,'pl00')
    local new=pooled and A.new_pooled or A.new
    return new(10,'pl00',assert(data.ids[id]))
end
function M.prepare()
    local A=OriginalANM
    local pool=GetResourceStatus();SetResourceStatus('global')
    -- 诱导札为SHT animation2+5，命中特效为hit3+5；提前加载实际会用的精灵。
    for _,id in ipairs({7,8})do
        local vm=animation(id,false)
        for _=1,32 do
            if vm.finished then break end
            A.sprite_resource(vm);A.step(vm,1)
        end
    end
    SetResourceStatus(pool)
end
if LoadRes then LoadRes[#LoadRes+1]=M.prepare end
local function trunc(v) return v<0 and math.ceil(v) or math.floor(v) end
function M.updateSupport(p)
    local base=p.__slow_flag and 16 or 6
    for i=1,4 do
        local offset=shot.options[base+i]
        local tx,ty=p.x+offset[1],p.y-offset[2]
        if p.splock then tx,ty=p.x,p.y end
        local v=p.sp[i]
        if p._reimu_support_started then
            -- TH10每帧追踪差值的0.3，并以百分之一像素向零截断。
            local dx,dy=trunc((tx-v[1])*30)/100,trunc((ty-v[2])*30)/100
            if dx~=0 or dy~=0 then tx,ty=v[1]+dx,v[2]+dy end
        end
        v[1],v[2]=tx,ty
    end
    p._reimu_support_started=true
end
function M.init(p)
    p._reimu_support_started=nil
    M.updateSupport(p)
end
function M.newShot(o,hit) o.reimu_vm=animation(hit and 8 or 7,true) end
function M.bindCollision(o,row)
    row=row or M.supportShot
    local collision=NativeActorCollision or dofile('THlib/native_actor_collision.lua')
    collision.bindShot(o,row.hx/2,row.hy/2)
end
function M.step(o) OriginalANM.step(o.reimu_vm,1) end
function M.render(o)
    local scale=GameDrops and GameDrops.bulletScale(o) or 1
    local vm=o.reimu_vm
    OriginalANM.draw(vm,o.x,o.y,0,(o.hscale or 1)*scale,(o.vscale or 1)*scale,1,nil,nil,vm.follow and o.rot or nil)
end
function M.release(o)
    if o.reimu_vm then OriginalANM.release(o.reimu_vm);o.reimu_vm=nil end
end
return M
