-- TH12 二维精灵使用45CDF0的四角分发；模式0的像素取整和模式1的父VM旋转不可套用通用Render。
local Q=dofile('mod/GAME/original/12/anm_quad.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local S={}
local function nearest(n)
    local a=math.floor(n);local d=n-a
    return d<.5 and a or d>.5 and a+1 or a%2==0 and a or a+1
end
function S.draw(v,x,y,angle,sx,sy,alpha,tint,override,rotation)
    if (v.drawmode or 0)>3 or not v.sprite or v.generated_blob then return false end
    -- 45C900在选择备用色之前检查主色alpha；主色透明时不能被备用色重新画出来。
    if v.alpha[1]==0 then return true end
    local s=OriginalANM.sprite_resource(v)
    local scale={f(v.scale[1]*(sx or 1)),f(v.scale[2]*(sy or sx or 1))}
    local theta=rotation~=nil and f(-rotation*math.pi/180)or f(v.rotation[3]-(v.follow and(angle or 0)or 0)*math.pi/180)
    -- DrawSceneAnimationVm的模式3直接调用旋转绘制；碰撞用45CDF0的模式3分支不同。
    local mode=v.drawmode or 0
    local view={drawmode=mode==3 and 1 or mode,scale=scale,position=v.position,other_position=v.other_position,
        rotation={0,0,theta},anchor_x=v.anchor_x,anchor_y=v.anchor_y,parent=v.parent}
    local points=Q.build(view,v.sprite_width or v.primitive_width or s[4],v.primitive_height or s[5],{x,-y,0})
    -- D3D不会栅格化Inf/NaN顶点；不能把原作首帧弹出字的无限间距提交到Metal。
    for _,p in ipairs(points)do for i=1,3 do local n=p[i];if n~=n or n==math.huge or n==-math.huge then return true end end end
    local c=override and override.color or(v.secondary and v.color2 or v.color)
    local r,g,b=c[1],c[2],c[3]
    if override and override.mix then local mix=override.mix;r,g,b=math.min(255,math.floor(r*mix[1]/128)),math.min(255,math.floor(g*mix[2]/128)),math.min(255,math.floor(b*mix[3]/128))end
    if tint then r,g,b=r*tint[1]/255,g*tint[2]/255,b*tint[3]/255 end
    local a=override and override.alpha or(v.secondary and v.alpha2[1]or v.alpha[1])
    local co=Color(math.max(0,math.min(255,math.floor(a*(alpha or 1)))),math.floor(r),math.floor(g),math.floor(b))
    local tw,th=GetTextureSize(s.tex);local u,w=s[2]*s.uvx+v.u*tw,s[3]*s.uvy+v.v*th
    local du,dv=f(s[4]*s.uvx*(v.scale2 and v.scale2[1]or 1)),f(s[5]*s.uvy*(v.scale2 and v.scale2[2]or 1))
    local uv={{u,w},{u+du,w},{u,w+dv},{u+du,w+dv}}
    if lstg.SetTextureSamplerState then lstg.SetTextureSamplerState(s.tex,'linear+wrap')end
    local pixel=lstg.AndroidRenderSprite and .5 or 0
    local rows={};for i,p in ipairs(points)do
        -- 459E50仅模式0再作FRNDINT、减半像素；OpenGL/Metal像素中心补回半像素。
        local px,py=mode==0 and f(nearest(p[1])-.5+pixel)or f(p[1]+pixel),mode==0 and f(nearest(p[2])-.5+pixel)or f(p[2]+pixel)
        rows[i]={px,-py,p[3],uv[i][1],uv[i][2],co}
    end
    assert(not(override and override.clip),'TH12 二维精灵尚未绑定裁剪区域')
    local blend=override and override.blend or v.blend
    -- LuaSTG-x的LW_Render交换后两点，QuadIndices9正好生成TL/TR/BL与BR/BL/TR。
    -- 单个四角提交即保留原始TR/BL对角线，无须两个退化四边形。
    if lstg.AndroidRenderSprite then RenderTexture(s.tex,blend,rows[1],rows[2],rows[4],rows[3])
    else
        RenderTexture(s.tex,blend,rows[1],rows[2],rows[3],rows[3])
        RenderTexture(s.tex,blend,rows[2],rows[3],rows[4],rows[4])
    end
    return true
end
return S
