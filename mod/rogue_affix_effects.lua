-- 词条专用对象与画面；临时对象不进入原作关卡的所有权集合。
return function(A)
local V={objects={},fences={},shifted={},targets={},giants={},hidden={}}
local Le04=A.le04
local Titles=dofile('mod/rogue_titles.lua')
local Status=AffixStatus or dofile('THlib/UI/affix_status.lua')
local scene,ink,fx='rogue_affix_scene','rogue_affix_ink','rogue_affix_effect'
local ready=false
local cancelling=dofile('THlib/bullet/cancel_state.lua')
local supportReady=false
local own=rawget
function V.prepare()
    Status.prepare()
    if supportReady then return end
    local pool=GetResourceStatus();SetResourceStatus('global')
    LoadTexture('rogue_le04_low_visibility','Resources/UI/le04_effects/low_visibility.png')
    LoadTexture('rogue_le04_support_laser','Resources/UI/le04_effects/support_laser.png')
    LoadSound('rogue_le04_support_warning','Resources/UI/le04_effects/support_warning.wav')
    LoadSound('rogue_le04_support_fire','Resources/UI/le04_effects/support_fire.wav')
    SetResourceStatus(pool);supportReady=true
end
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
    return Le04.barrierStep(b,w,age)
end
function V.laserTimeRate(run)
    if GetCurrentSuperPause and GetCurrentSuperPause()>0 or player and player.time_stop then return 0 end
    local time=NativeTime
    if time and time.owner and not time.owner.closed and time.scale<=.01 then return 0 end
    -- 全局NativeTime/timeslow已在宿主逻辑入口缩放，不能在这里再乘一次。
    -- 幕华祭把缓时保存在各攻击控制器内，宿主附加激光需要显式接入。
    local level=run.encounter and run.encounter.level
    if level~=35 and level~=37 then return 1 end
    local rate=1
    local function include(c)
        if c and not c.closed then
            local value=c.slow or 1
            -- 永夜篇用0.01表示原作时停；普通缓时最低为0.5。
            if level==37 and value==.01 then value=0 end
            rate=math.min(rate,value)
        end
    end
    for _,b in ipairs(boss_group or {}) do if IsValid(b) and not b.is_exploding then
        include(b.mhj_controller)
        local ctx=b.mhj3_card
        for _,actor in ipairs(ctx and ctx.actors or {}) do include(actor.controller) end
    end end
    return rate
end
local beamClass
function V.spawnLaser(run,s)
    V.prepare()
    if not beamClass then
        beamClass=Class(laser,{
            init=function(o,g,owner)
                local angle=math.rad(g.rot)
                laser.init(o,4,g.x-g.length*.5*math.cos(angle),g.y-g.length*.5*math.sin(angle),g.rot,
                    0,g.length,0,2*.6*g.normalScale,0,0)
                o._le04_support=g
                o._affix_run,o._affix_clock=owner,0
                o.bound=false;o._rogue_host_overlay=true;o._affix_laser=true
                PlaySound('rogue_le04_support_warning',200/255,0)
            end,
            frame=function(o)
                local rate=V.laserTimeRate(o._affix_run)
                if rate<=0 then laser.frame(o);return end
                local t=math.floor(o._affix_clock+1e-9)
                local width,colli,alive=Le04.supportFrame(t)
                if not alive then object.RawDel(o);return end
                o._affix_draw_width=width
                o.w,o.alpha,o.colli=width*.6*o._le04_support.normalScale,1,colli
                if t>=100 and not o._affix_fired then
                    o._affix_fired=true;PlaySound('rogue_le04_support_fire',120/255,0)
                end
                laser.frame(o)
                o._affix_clock=o._affix_clock+rate
            end,
            render=function(o)
                local g=o._le04_support;local half=(o._affix_draw_width or 2)*.5
                local dx,dy=g.dx*1000,g.dy*1000
                local nx,ny=g.nx*half,g.ny*half
                local white=Color(255,255,255,255)
                -- 原作通用援护伤害档30000对应第4列；保留原图、加算混合和仿射缩放。
                RenderTexture('rogue_le04_support_laser','mul+add',
                    {g.x-dx-nx,g.y-dy-ny,.5,45,0,white},{g.x-dx+nx,g.y-dy+ny,.5,60,0,white},
                    {g.x+dx+nx,g.y+dy+ny,.5,60,380,white},{g.x+dx-nx,g.y+dy-ny,.5,45,380,white})
            end,
        },true)
    end
    local clock=s.laserClock or s.combatAge
    local gen=Rand();gen:Seed((run.seed+run.current*65537+clock*97+113)%2147483647)
    keep(New(beamClass,Le04.supportGeometry(lstg.world,gen:Int(0,10000)/10000,
        gen:Int(0,10000)/10000,gen:Int(0,10000)/10000),run))
end
function V.frame(run,s)
    if A.delay_barrier then
        s.barrier=s.barrier or {}
        V.barrierStep(s.barrier,lstg.world,run.affix_time)
    end
    if A.laser_array and s.combatAge>0 then
        s.laserBudget=(s.laserBudget or 0)+V.laserTimeRate(run)
        local steps=math.floor(s.laserBudget+1e-9)
        s.laserBudget=s.laserBudget-steps
        for _=1,steps do
            s.laserClock=(s.laserClock or 0)+1
            if Le04.supportDue(s.laserClock,A.laser_array) then V.spawnLaser(run,s) end
        end
    end
    if A.poor_visibility and A.poor_visibility>0 then
        V.prepare()
        if not (V.blind and IsValid(V.blind))then
            V.blindClass=V.blindClass or Class(object,{
                init=function(o)
                    -- 遮罩严格位于词条面板下方，避免同层对象的创建顺序遮住tag。
                    o.group,o.layer,o.bound,o.colli=GROUP.GHOST,LAYER.TOP-2,false,false
                    o._rogue_host_overlay=true;o.masks={}
                end,
                render=function(o)
                    local previous=lstg.viewmode;SetViewMode('world')
                    local w=lstg.world;local sx,sy=(w.r-w.l)/400,(w.t-w.b)/460
                    for _,m in ipairs(o.masks)do
                        local alpha=Le04.visibilityAlpha(m.age)
                        local cs,sn=math.cos(m.angle)*m.scale*512,math.sin(m.angle)*m.scale*512
                        local function vertex(x,y,u,v)
                            return {m.x+(x*cs-y*sn)*sx,m.y-(x*sn+y*cs)*sy,.5,u,v,Color(alpha,255,255,255)}
                        end
                        RenderTexture('rogue_le04_low_visibility','',vertex(-1,-1,0,0),vertex(1,-1,1024,0),
                            vertex(1,1,1024,1024),vertex(-1,1,0,1024))
                    end
                    if previous then SetViewMode(previous)end
                end,
            },true)
            V.blind=keep(New(V.blindClass))
        end
        local masks=V.blind.masks
        for i=#masks,1,-1 do local m=masks[i];m.age=m.age+1;if m.age>=10 then table.remove(masks,i)end end
        if player and IsValid(player)then
            -- 独立随机源，遮罩角度不影响原卡发弹随机序列，续玩/录像可重复。
            local gen=Rand();gen:Seed((run.seed+run.current*65537+s.combatAge*97+131)%2147483647)
            masks[#masks+1]={age=0,x=player.x,y=player.y,angle=gen:Float(0,Le04.TAU),
                scale=Le04.visibilityScale(A.poor_visibility,s.combatAge-1)}
        end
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
    local bounds={px(b.l),py(b.b),px(b.r),py(b.t)}
    -- 同一RT的Sprite顶点会被下一次PostEffect复用；整屏还原和反色必须一次完成。
    Titles.canvas(function()PostEffect(fx,scene,6,'',{bounds,{1,0,0,0}},{})end)
end
function V.isBullet(o,includeFriendly,includeCancelling,knownGroup)
    if own(o,'_affix_giant') then return not includeFriendly end
    -- 引擎对象的缺省字段会进入GetAttr。这里只读实例自定义标记，避免逐弹反复跨Lua/C。
    -- group复用ObjList组号或读取引擎属性，img仍读引擎；变形、退场和弹池复用后每次重新分类。
    local mhj,asl=own(o,'mhj'),own(o,'asl')
    local group,kind,mode=knownGroup or o.group,own(o,'kind'),own(o,'mode')
    local emitter=own(o,'emitter')
    -- 原生弹池的壳体在AfterFrame前仍可能留在弹组，但其逻辑弹体已经退役。
    if own(o,'_sourcePoolBody') and not mhj then return false end
    if group==GROUP.PLAYER_BULLET and not includeFriendly or group==GROUP.LASER or own(o,'IsLaser')
        or kind=='laser' or kind=='beam' or kind=='curve' or mode=='laser' or mode=='ray' or mode=='bend'
        or asl and (asl.kind=='beam' or asl.kind=='curve' or asl.affixLaser)
        or mhj and (mhj.kind=='laser' or mhj.kind=='beam' or mhj.kind=='curve' or mhj.affixLaser)
        or own(o,'IsBoss') or own(o,'_bosssys') or asl and asl.kind=='boss'
        or emitter or o.img=='img_void' then return false end
    local controller=own(o,'controller') or mhj and mhj.controller or asl and asl.c
    if controller and (not includeFriendly and controller.friendly or controller.visual or controller.effectLayer) then return false end
    -- 大玉只替换仍在飞行的弹体；黑化则继续捕获它自己的退场动画。
    if not includeCancelling and cancelling(o,true) then return false end
    if own(o,'_original_despawning') then
        local style=own(o,'imgclass')
        return includeCancelling and style and style.native_game~=nil
    end
    if asl then return asl.kind=='bullet' end
    if mhj then return mhj.is_projectile and not (mhj.type and mhj.type<=0)
        and mhj.kind~='enemy' and mhj.kind~='decoration' end
    if mode=='bullet' then return not emitter end
    if emitter or mode=='enemy' or mode=='effect' then return false end
    return group==GROUP.GHOST and own(o,'_affix_enemy_bullet')==true
        or group==GROUP.ENEMY_BULLET or group==GROUP.ENEMY_BULLET2 or group==GROUP.INDES
        or includeFriendly and group==GROUP.PLAYER_BULLET
end
local giantClass
function V.drawGiant(o)
    local s=o.asl
    local alpha=o._a or o.alpha or 255
    if s then alpha=s.alpha*2.55 end
    if o.fogtime and o.class==o.imgclass and o.fogtime>0 then alpha=alpha*math.min(1,o.timer/o.fogtime) end
    -- 宿主COLOR.BLUE对应原脚本COLOR_BLUE；保留透明度，不叠乘原弹的RGB染色。
    local image='ball_huge'..COLOR.BLUE
    SetImageState(image,'mul+add',alpha,255,255,255)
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
        if not o.hide and not own(o,'_affix_giant') and V.isBullet(o,false,false,group)then bullets[#bullets+1]=o end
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
                if not (A.black_bullets or A.white_bullets) then return end
                if o.enter then PushRenderTarget(o.target);RenderClear(Color(0,0,0,0))
                else PopRenderTarget(o.target);Titles.canvas(function()PostEffect(fx,o.target,6,'',{{0,0,0,0},{2,A.white_bullets and 1 or 0,0,0}},{})end)end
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
    if not (A.black_bullets or A.white_bullets) then return end
    resources()
    local bullets,other,levels={}, {},{}
    -- 按真实图层分段捕获，Boss、自机、道具及HUD保持原色与原绘制先后。
    for group=0,15 do for _,o in ObjList(group)do
        if not o.hide and not own(o,'_affix_fence') then
            if V.isBullet(o,false,true,group) or own(o,'_affix_enemy_mist') or own(o,'_affix_enemy_cancel') then bullets[#bullets+1]=o else other[o.layer]=true end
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
