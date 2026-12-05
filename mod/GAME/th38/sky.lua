-- 发行版动态天空的两次着色合为一次离屏计算；噪声图保持原RGBA及循环边界。
local S={}
local fx='th38_dynamic_sky'
local f32box=require('ffi').new('float[1]')
local function f32(v)f32box[0]=v;return tonumber(f32box[0])end
local sine={}
local function speedDelta(elapsed,length,amount)
    -- Sincos.Dsin读0.04度查表；保留C#逐次float写回，避免长转场累计偏移。
    local index=math.floor(f32(f32(f32(180*elapsed)/length)*25))
    local value=sine[index]
    if not value then
        value=f32(math.sin(f32(f32(index*f32(.04))*f32(f32(math.pi)/180))))
        sine[index]=value
    end
    return f32(f32(f32(value*amount)*f32(3.1416))/f32(2*length))
end
local function prepareTarget(o,name)
    if not CheckRes('tex',name) then CreateRenderTarget(name);o.resources[name]=GetResourceStatus() end
end
function S.prepare(o,nodes,texture)
    for i,n in ipairs(nodes)do if n.sprite and n.sprite.cloudMaterial then
        if not CheckRes('fx',fx)then
            local old=GetResourceStatus();SetResourceStatus('global');LoadFX(fx,'shader/th38_sky.hlsl');SetResourceStatus(old)
        end
        local c=n.sprite.cloudMaterial
        texture(o,c.atlas);texture(o,c.sky)
        o.skyInput='th38_sky_input_'..o.key
        prepareTarget(o,o.skyInput)
        o.skyTargets=o.skyTargets or {};o.skyTargets[i]='th38_sky_output_'..o.key..'_'..i
        prepareTarget(o,o.skyTargets[i])
    end end
end
local function state(o)
    local cfg=o.waterSpeed
    if not cfg then return end
    local s=o.skyState
    if not s or s.clock>o.story then
        s={clock=-1,speed=cfg.speed,empty=f32(.3),sharp=f32(.85),color={1,1,1,1}}
        o.skyState=s
    end
    for t=s.clock+1,math.min(o.story,14500)do
        s.renderSpeed=s.speed
        local a=t-cfg.speed_add_time
        if a>=0 and a<cfg.speed_add_long then
            s.speed=f32(s.speed+speedDelta(a,cfg.speed_add_long,cfg.speed_add))
        end
        local r=t-cfg.speed_red_time
        if r>=0 then
            local elapsed=math.min(r,cfg.speed_red_long-10000)
            s.speed=f32(s.speed-speedDelta(elapsed,cfg.speed_red_long,cfg.speed_red_zhen))
        end
        if t>=7800 and t<=8600 then s.empty=f32(s.empty-f32(.000363));s.sharp=f32(s.sharp-f32(.001063))end
        if t>=7700 and t<=8500 then
            s.color[1]=f32(s.color[1]-f32(.0009));s.color[2]=f32(s.color[2]-f32(.0009));s.color[3]=f32(s.color[3]-f32(.00075))
        end
        if t>=8550 and t<=8650 then s.empty=f32(s.empty+f32(.0029))end
        if t>=8600 and t<=8700 then
            s.color[1]=f32(s.color[1]+f32(.0072));s.color[2]=f32(s.color[2]+f32(.0072));s.color[3]=f32(s.color[3]+f32(.006))
        end
        if t>=8650 and t<=8850 then s.sharp=f32(f32(f32(-2.13e-5)*(t-8650))*(t-9050))end
        s.clock=t
    end
    return s
end
function S.render(o,nodes,texture)
    local active=false
    for _,n in ipairs(nodes)do if n.active and n.data.sprite and n.data.sprite.cloudMaterial then active=true;break end end
    if not active then return end
    S.prepare(o,o.data.nodes,texture)
    local s=state(o)
    PushRenderTarget(o.skyInput);SetViewMode('ui');RenderClear(Color(0,0,0,0));PopRenderTarget(o.skyInput)
    for i,n in ipairs(nodes)do
        local c=n.active and n.data.sprite and n.data.sprite.cloudMaterial
        if c then
            local sx,sy,color,empty,sharp=c.speedX,c.speedY,c.color,c.empty,c.sharp
            if s then
                local speed=s.renderSpeed
                sx={3,f32(-1.5-f32(speed/100)),f32(1+f32(speed/150)),0}
                sy={f32(-6-f32(speed/6)),0,0,f32(1.5-f32(speed/14))}
                if n.data.name=='SKY1'then color,empty,sharp=s.color,s.empty,s.sharp end
            end
            local target=o.skyTargets[i]
            PushRenderTarget(target);SetViewMode('ui');RenderClear(Color(0,0,0,0))
            PostEffect(fx,o.skyInput,6,'',{{o.clock/120,c.speed,empty,sharp},sx,sy,color},
                {{texture(o,c.atlas),6},{texture(o,c.sky),6}})
            PopRenderTarget(target);n.skyTexture=target
        end
    end
end
S.state=state
return S
