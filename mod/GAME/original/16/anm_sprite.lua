-- TH16 465280/468490二维精灵：D3D像素中心、独立UV、父色/全局色及四色顶点。
local bit=require('bit')
local G=dofile('mod/GAME/original/16/anm_geometry.lua')
local Primitives=dofile('mod/GAME/original/16/anm_primitives.lua')
local D=dofile('mod/GAME/original/16/anm_3d.lua')
local Matrix=dofile('mod/GAME/original/16/matrix.lua')
local Jagged=dofile('mod/GAME/original/16/anm_jagged.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local S={}
-- 此处仅复制三维位置或四色分量；固定字段让LuaJIT能内联并消除临时表。
local function copy(a)return{a[1],a[2],a[3],a[4]}end
local function color_mul(color,tint)
    local out={};for n=1,4 do out[n]=math.min(255,bit.rshift(color[n]*tint[n],7))end;return out
end
function S.colors(v,tint)
    local mode=bit.band(bit.rshift(v.flags_lo,17),3)
    if mode<2 then
        local color=copy(mode==0 and v.color_1 or v.color_2)
        if bit.band(v.flags_hi,0x2000000)~=0 and v.parent then color=color_mul(color,v.parent.mixed_inherited_color)end
        v.mixed_inherited_color=copy(color)
        if tint then color=color_mul(color,tint)end
        return{copy(color),copy(color),copy(color),copy(color)}
    end
    local a,b=copy(v.color_1),copy(v.color_2);if tint then a,b=color_mul(a,tint),color_mul(b,tint)end
    return mode==2 and{copy(a),copy(b),copy(a),copy(b)}or{copy(a),copy(a),copy(b),copy(b)}
end
function S.uv(v)
    local q=assert(v.uv_quad,'TH16精灵尚未绑定UV');local x,y=v.uv_scroll_pos[1],v.uv_scroll_pos[2]
    local sx,sy=v.uv_scale[1],v.uv_scale[2]
    return{
        {f(x+q[1][1]),f(q[1][2]+y)},
        {f(f(f(q[2][1]-q[1][1])*sx)+f(x+q[1][1])),f(q[2][2]+y)},
        {f(q[3][1]+x),f(f(f(q[3][2]-q[1][2])*sy)+f(y+q[1][2]))},
        {f(f(f(q[4][1]-q[3][1])*sx)+f(x+q[3][1])),f(f(f(q[4][2]-q[2][2])*sy)+f(y+q[2][2]))}}
end
function S.quad(v,context)
    local mode=bit.band(bit.rshift(v.flags_lo,25),31)
    if mode>4 then return false end
    if bit.band(v.flags_lo,3)~=3 or bit.band(v.flags_hi,96)~=0 or v.color_1[4]==0 and v.color_2[4]==0 then return nil end
    local corners=mode==4 and D.billboard(v,assert(context.camera,'TH16广告牌相机未提供'))or mode<=3 and G.corners(v,context,mode==1 or mode==3)
    if not corners then return nil end
    local points=G.screen_quad(corners,assert(context.camera_offset),mode==0)
    v.last_rendered_quad={};for n,p in ipairs(points)do v.last_rendered_quad[n]=copy(p)end
    -- 没有精灵的控制节点会在中断时重新置VISIBLE；原始零尺寸四角无覆盖像素。
    -- 保留last_rendered_quad，提前结束零面积提交，不能为控制节点编造UV/纹理。
    if v.sprite_size[1]==0 or v.sprite_size[2]==0 then return nil end
    local uv=S.uv(v);local viewport=assert(context.viewport);local left,right,top,bottom=math.huge,-math.huge,math.huge,-math.huge
    for _,p in ipairs(points)do left,right=math.min(left,p[1]),math.max(right,p[1]);top,bottom=math.min(top,p[2]),math.max(bottom,p[2])end
    if right<viewport[1]or bottom<viewport[2]or left>viewport[1]+viewport[3]or top>viewport[2]+viewport[4]then return nil end
    local colors=S.colors(v,context.tint);local out={}
    for n,p in ipairs(points)do out[n]={p[1],p[2],p[3],uv[n][1],uv[n][2],colors[n]}end
    return out
end
function S.draw(v,context)
    if v.on_draw==3 then Jagged.draw(v,context)end
    local mode=bit.band(bit.rshift(v.flags_lo,25),31)
    if mode>=16 and mode<=22 or mode==26 or mode==27 then return Primitives.draw(v,context)end
    if mode==9 or mode==12 or mode==13 or mode==14 then return S.draw_strip(v,assert(v.extra_vertices),context)end
    if mode==8 or mode==15 or mode==24 or mode==25 then return S.draw_3d(v,context,mode==15 or context.fog_enabled)end
    local quad=S.quad(v,context);if quad==false then return false elseif not quad then return true end
    local texture,width,height=assert(context.texture,'TH16纹理服务未提供')(v)
    assert(context.sampler,'TH16采样状态服务未提供')(texture,bit.band(v.flags_hi,2048)~=0,bit.band(v.flags_hi,3),bit.band(bit.rshift(v.flags_lo,30),3))
    local blend=assert(context.blend,'TH16混合状态服务未提供')(bit.band(bit.rshift(v.flags_lo,5),15))
    local pixel=assert(context.pixel_center);local vertices={}
    for n,p in ipairs(quad)do
        local x,y,z=assert(context.to_engine)(f(p[1]+pixel),f(p[2]+pixel),p[3]);local c=p[6]
        local u,w=p[4],p[5];if context.map_uv then u,w=context.map_uv(v,u,w,width,height)end
        vertices[n]={x,y,z,u*width,w*height,Color(c[4],c[1],c[2],c[3])}
    end
    if context.draw_native then return context.draw_native(texture,blend,'strip',vertices)end
    if lstg.AndroidRenderSprite then RenderTexture(texture,blend,vertices[1],vertices[2],vertices[4],vertices[3])
    else
        RenderTexture(texture,blend,vertices[1],vertices[2],vertices[3],vertices[3])
        RenderTexture(texture,blend,vertices[2],vertices[3],vertices[4],vertices[4])
    end
    return true
end
function S.draw_3d(v,context,fog)
    local render=bit.band(bit.rshift(v.flags_lo,25),31);local strip=render==24 or render==25
    if bit.band(v.flags_lo,3)~=3 or not strip and v.color_1[4]==0 then return true end
    local points,uv,shades={},{},{}
    if strip then
        local world=D.strip_world(v,context)
        for n,p in ipairs(assert(v.extra_vertices))do
            local point=Matrix.transform({p[1],p[2],p[3]},world);points[n]={point[1],point[2],point[3]};uv[n]={D.texture_uv(v,p[4],p[5])}
            local c=p[6];shades[n]={bit.band(bit.rshift(c,16),255),bit.band(bit.rshift(c,8),255),bit.band(c,255),bit.band(bit.rshift(c,24),255)}
        end
    else points=D.quad(v,context);uv=S.uv(v)end
    local texture,width,height=assert(context.texture)(v)
    assert(context.sampler)(texture,bit.band(v.flags_hi,2048)~=0,bit.band(v.flags_hi,3),bit.band(bit.rshift(v.flags_lo,30),3))
    local mode=bit.band(bit.rshift(v.flags_lo,5),15);local blend=assert(context.blend)(mode,fog and assert(context.sky)or nil)
    local color=copy(bit.band(v.flags_lo,0x60000)~=0 and v.color_2 or v.color_1)
    if context.tint then color=color_mul(color,context.tint)end
    local vertices={};for n,p in ipairs(points)do local c=strip and shades[n]or color;vertices[n]={p[1],p[2],p[3],uv[n][1]*width,uv[n][2]*height,Color(c[4],c[1],c[2],c[3])}end
    local write=bit.band(v.flags_lo,0x2000)==0
    if context.depth_write_override~=nil then write=write and context.depth_write_override end
    assert(context.begin_3d,'TH16三维透视后端未提供')(context.camera,write)
    if context.draw_native then context.draw_native(texture,blend,'strip',vertices)
    else for n=1,#vertices-2 do RenderTexture(texture,blend,vertices[n],vertices[n+1],vertices[n+2],vertices[n+2])end end
    assert(context.end_3d,'TH16三维透视恢复未提供')()
    return true
end
function S.draw_strip(v,vertices,context)
    if bit.band(v.flags_lo,3)~=3 or v.color_1[4]==0 then return true end
    local texture,width,height=assert(context.texture)(v)
    assert(context.sampler)(texture,bit.band(v.flags_hi,2048)~=0,bit.band(v.flags_hi,3),bit.band(bit.rshift(v.flags_lo,30),3))
    local blend=assert(context.blend)(bit.band(bit.rshift(v.flags_lo,5),15));local points={};local pixel=assert(context.pixel_center)
    for i,p in ipairs(vertices)do
        local x,y,z=assert(context.to_engine)(f(p[1]+pixel),f(p[2]+pixel),p[3]);local color=p[6]
        points[i]={x,y,z,p[4]*width,p[5]*height,Color(bit.band(bit.rshift(color,24),255),bit.band(bit.rshift(color,16),255),bit.band(bit.rshift(color,8),255),bit.band(color,255))}
    end
    if context.draw_native then return context.draw_native(texture,blend,'strip',points)end
    for i=1,#points-2 do RenderTexture(texture,blend,points[i],points[i+1],points[i+2],points[i+2])end
    return true
end
return S
