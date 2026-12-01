-- 词条专用对象与画面；临时对象不进入原作关卡的所有权集合。
return function(A)
local V={objects={},fences={},shifted={},targets={},giants={},hidden={}}
local Titles=dofile('mod/rogue_titles.lua')
local scene,ink,fx='rogue_affix_scene','rogue_affix_ink','rogue_affix_effect'
local ready=false
local function resources()
    if ready then return end
    local pool=GetResourceStatus();SetResourceStatus('global')
    CreateRenderTarget(scene);LoadFX(fx,'shader/rogue_affixes.hlsl')
    SetResourceStatus(pool);ready=true
end
local function keep(o) V.objects[o]=true;return o end
local function restoreGiants()
    for _,p in ipairs(V.hidden)do if IsValid(p[1])then p[1].hide=p[2]end end
    V.hidden={}
    for _,o in pairs(V.giants)do o.hide=true;o.bullets={} end
end
function V.clear()
    restoreGiants()
    for o in pairs(V.objects)do if IsValid(o)then o.hide=true;object.RawDel(o)end end
    V.objects,V.fences,V.blind,V.shifted,V.giants={}, {},nil,{},{}
end
function V.barrierStep(b,w,age)
    local limit=math.min(w.r-w.l,w.t-w.b)
    b.half=limit*(.16+.065*math.sin(age*math.pi/180))
    b.x,b.y=b.x+b.vx,b.y+b.vy
    if b.x-b.half<w.l then b.x=w.l+b.half;b.vx=math.abs(b.vx)
    elseif b.x+b.half>w.r then b.x=w.r-b.half;b.vx=-math.abs(b.vx)end
    if b.y-b.half<w.b then b.y=w.b+b.half;b.vy=math.abs(b.vy)
    elseif b.y+b.half>w.t then b.y=w.t-b.half;b.vy=-math.abs(b.vy)end
end
local beamClass
function V.spawnLaser(run,s)
    if not beamClass then
        beamClass=Class(laser,{
            init=function(o,x,y,angle,length)
                laser.init(o,4,x,y,angle,12,length-24,12,12,0,0)
                o.bound=false;o._rogue_host_overlay=true;o._affix_laser=true
            end,
            frame=function(o)
                local t=o.timer
                if t>=150 then object.RawDel(o);return end
                if t<60 then o.w,o.alpha,o.colli=1,.3,false
                elseif t<72 then local a=(t-60)/12;o.w,o.alpha,o.colli=1+11*a,.3+.7*a,false
                elseif t<135 then o.w,o.alpha,o.colli=12,1,true
                else local a=(150-t)/15;o.w,o.alpha,o.colli=12*a,a,false end
                laser.frame(o)
            end,
        },true)
    end
    local gen=Rand();gen:Seed((run.seed+run.current*65537+s.combatAge*97+113)%2147483647)
    local w=lstg.world;local length=math.sqrt((w.r-w.l)^2+(w.t-w.b)^2)*2
    local x=w.l+(w.r-w.l)*gen:Int(1500,8500)/10000
    local y=w.b+(w.t-w.b)*gen:Int(1500,8500)/10000
    local angle=gen:Int(0,179)
    keep(New(beamClass,x-length*.5*cos(angle),y-length*.5*sin(angle),angle,length))
end
function V.frame(run,s)
    if A.delay_barrier then
        s.barrier=s.barrier or {x=0,y=0,vx=.75,vy=.55,half=64}
        V.barrierStep(s.barrier,lstg.world,s.combatAge)
    end
    if A.laser_array and s.combatAge%120==1 then V.spawnLaser(run,s)end
    if A.poor_visibility and not (V.blind and IsValid(V.blind))then
        local N=dofile('mod/GAME/th31_nightblind.lua')
        V.blindClass=V.blindClass or Class(N.effect,{init=function(o)
            N.effect.init(o,0,nil,255,96);o._rogue_host_overlay=true
        end,render=function(o)
            local previous=lstg.viewmode;SetViewMode('world');N.effect.render(o)
            if previous then SetViewMode(previous)end
        end},true)
        V.blind=keep(New(V.blindClass))
    end
    for o in pairs(V.objects)do if not IsValid(o)then V.objects[o]=nil end end
end
function V.beginWorld()
    if not A.barrier then return end
    resources();PushRenderTarget(scene);RenderClear(Color(255,0,0,0));return A.barrier
end
function V.endWorld(b)
    PopRenderTarget(scene)
    local w,offset=lstg.world,lstg.worldoffset or {}
    local oh,ov=offset.hscale or 1,offset.vscale or 1
    -- SetViewMode的世界投影沿用项目的交叉缩放口径，不重新解释hscale/vscale。
    local width,height=(w.r-w.l)/ov,(w.t-w.b)/oh
    local left=(offset.centerx or 0)-width/2+(offset.dx or 0)/oh
    local bottom=(offset.centery or 0)-height/2+(offset.dy or 0)/ov
    local function px(x)return (w.scrl+(x-left)/width*(w.scrr-w.scrl))/screen.width end
    local function py(y)return (w.scrb+(y-bottom)/height*(w.scrt-w.scrb))/screen.height end
    local bounds={px(b.x-b.half),py(b.y-b.half),px(b.x+b.half),py(b.y+b.half)}
    -- 同一RT的Sprite顶点会被下一次PostEffect复用；整屏还原和反色必须一次完成。
    Titles.canvas(function()PostEffect(fx,scene,6,'',{bounds,{1,0,0,0}},{})end)
    SetViewMode('world')
    SetImageState('white','',Color(230,130,235,255))
    local l,r,t,bb=b.x-b.half,b.x+b.half,b.y+b.half,b.y-b.half
    RenderRect('white',l,r,t-1,t+1);RenderRect('white',l,r,bb-1,bb+1)
    RenderRect('white',l-1,l+1,bb,t);RenderRect('white',r-1,r+1,bb,t)
end
function V.isBullet(o)
    if o._affix_giant then return true end
    if o.group==GROUP.PLAYER_BULLET or A.isLaser(o) or A.isBoss(o) or o.emitter or o.img=='img_void' then return false end
    local controller=o.controller or o.mhj and o.mhj.controller or o.asl and o.asl.c
    if controller and (controller.friendly or controller.visual or controller.effectLayer) then return false end
    if o.asl then return o.asl.kind=='bullet' end
    if o.mhj then return o.mhj.is_projectile and not (o.mhj.type and o.mhj.type<=0)
        and o.mhj.kind~='enemy' and o.mhj.kind~='decoration' end
    if o.mode=='bullet' then return not o.emitter end
    if o.emitter or o.mode=='enemy' or o.mode=='effect' then return false end
    return o.group==GROUP.ENEMY_BULLET or o.group==GROUP.ENEMY_BULLET2 or o.group==GROUP.INDES
end
local giantClass
function V.drawGiant(o)
    local s=o.asl
    local alpha,r,g,b=o._a or o.alpha or 255,o._r or o.red or 255,o._g or o.green or 255,o._b or o.blue or 255
    if s then alpha,r,g,b=s.alpha*2.55,s.red*2.55,s.green*2.55,s.blue*2.55 end
    if o.fogtime and o.class==o.imgclass and o.fogtime>0 then alpha=alpha*math.min(1,o.timer/o.fogtime) end
    local index=math.max(1,math.min(16,math.floor(o._index or o.real_index or 16)))
    local image='ball_huge'..index
    SetImageState(image,'mul+add',alpha,r,g,b)
    -- 只画原生64像素大玉；不绑定img，也不改a/b、rect、rot或任何原作状态。
    Render(image,o.x,o.y,0,1,1)
end
function V.beforeGiants()
    if not A.giant_bullets then return end
    if not giantClass then
        giantClass=Class(object,{
            init=function(o,layer)
                o.group,o.layer,o.bound,o.colli=GROUP.GHOST,layer,false,false
                o._rogue_host_overlay,o._affix_giant=true,true;o.bullets={}
            end,
            render=function(o)
                local previous=lstg.viewmode;SetViewMode('world')
                for _,b in ipairs(o.bullets)do if IsValid(b)then V.drawGiant(b)end end
                if previous then SetViewMode(previous)end
            end,
        },true)
    end
    local bullets={}
    for group=0,15 do for _,o in ObjList(group)do
        if not o.hide and not o._affix_giant and V.isBullet(o)then bullets[#bullets+1]=o end
    end end
    -- 每个实际图层只增加一个绘制对象；原弹仅在ObjRender期间隐藏，碰撞与更新完全照旧。
    for _,b in ipairs(bullets)do
        local o=V.giants[b.layer]
        if not o or not IsValid(o)then o=keep(New(giantClass,b.layer));V.giants[b.layer]=o end
        o.hide=false;o.bullets[#o.bullets+1]=b
        V.hidden[#V.hidden+1]={b,b.hide};b.hide=true
    end
end
local fenceClass
local function pair(index)
    if not fenceClass then
        fenceClass=Class(object,{
            init=function(o,enter,target)
                o.group,o.bound,o.colli=GROUP.GHOST,false,false
                o._rogue_host_overlay,o._affix_fence,o.enter=true,true,enter
                o.target=target
            end,
            render=function(o)
                if not A.black_bullets then return end
                if o.enter then PushRenderTarget(o.target);RenderClear(Color(0,0,0,0))
                else PopRenderTarget(o.target);Titles.canvas(function()PostEffect(fx,o.target,6,'',{{0,0,0,0},{2,0,0,0}},{})end)end
            end,
        },true)
    end
    local p=V.fences[index]
    if not p or not IsValid(p[1])or not IsValid(p[2])then
        local target=ink..index
        if not V.targets[index]then
            local pool=GetResourceStatus();SetResourceStatus('global');CreateRenderTarget(target);SetResourceStatus(pool)
            V.targets[index]=true
        end
        -- LuaSTG-x的目标在同一显示帧内只能入栈一次；不同弹层不能共用同一个目标。
        V.fences[index]={keep(New(fenceClass,true,target)),keep(New(fenceClass,false,target))}
    end
    return V.fences[index]
end
function V.beforeDraw()
    V.beforeGiants()
    if not A.black_bullets then return end
    resources()
    local bullets,other,levels={}, {},{}
    -- 按真实图层分段捕获，Boss、自机、道具及HUD保持原色与原绘制先后。
    for group=0,15 do for _,o in ObjList(group)do
        if not o.hide and not o._affix_fence then
            if V.isBullet(o)then bullets[#bullets+1]=o else other[o.layer]=true end
        end
    end end
    for _,o in ipairs(bullets)do
        local layer=o.layer
        if other[layer]then
            V.shifted[#V.shifted+1]={o,layer}
            repeat layer=layer-.01 until not other[layer]
            o.layer=layer
        end
        levels[layer]=true
    end
    local order={};for layer in pairs(levels)do order[#order+1]=layer end
    for layer in pairs(other)do order[#order+1]=layer end;table.sort(order)
    local ranges,current={},nil
    for index,layer in ipairs(order)do
        if other[layer]then current=nil
        elseif levels[layer]then
            -- 弹雾自身以0.00001区分图层，不能用固定epsilon插入边界。
            if not current then
                current={order[index-1] and (order[index-1]+layer)/2 or layer-1,0}
                ranges[#ranges+1]=current
            end
            current[2]=order[index+1] and (order[index+1]+layer)/2 or layer+1
        end
    end
    for i,r in ipairs(ranges)do local p=pair(i);p[1].layer,p[2].layer=r[1],r[2];p[1].hide,p[2].hide=false,false end
    for i=#ranges+1,#V.fences do V.fences[i][1].hide,V.fences[i][2].hide=true,true end
end
function V.afterDraw()
    for _,p in ipairs(V.shifted)do if IsValid(p[1])then p[1].layer=p[2]end end
    V.shifted={}
    for _,p in ipairs(V.fences)do p[1].hide,p[2].hide=true,true end
    restoreGiants()
end
return V
end
