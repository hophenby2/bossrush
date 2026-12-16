-- TH16 469640/469BD0：无纹理圆形渐变扇及环形条带，不读取ANM精灵/UV。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local G=dofile('mod/GAME/original/16/anm_geometry.lua')
local f=V.f32;local P={}
local function copy(a)return{unpack(a)}end
function P.circle(x,y,radius,angle,count,center,edge)
    assert(count>0 and count<32766,'TH16圆形分段数无效')
    local out={{x,y,0,copy(center)}};local step=f(f(2*math.pi)/count)
    for _=0,count do
        out[#out+1]={f(f(math.cos(angle)*radius)+x),f(f(math.sin(angle)*radius)+y),0,copy(edge)}
        angle=V.normalize(f(angle+step))
    end;return out,'fan'
end
function P.ring(x,y,radius,width,angle,count,color)
    assert(count>0 and count<16383,'TH16圆环分段数无效')
    local half=f(width*.5);local inner,outer=f(radius-half),f(half+radius);local step=f(f(2*math.pi)/count);local out={}
    for _=0,count do
        for _,r in ipairs({inner,outer})do out[#out+1]={f(f(math.cos(angle)*r)+x),f(f(math.sin(angle)*r)+y),0,copy(color)}end
        angle=V.normalize(f(angle+step))
    end;return out,'strip'
end
function P.outline(x,y,radius,angle,count,color)
    assert(count>0 and count<32766,'TH16圆形轮廓分段数无效')
    local out={};local step=f(f(2*math.pi)/count)
    for _=0,count do
        out[#out+1]={f(f(math.cos(angle)*radius)+x),f(f(math.sin(angle)*radius)+y),0,copy(color)}
        angle=V.normalize(f(angle+step))
    end;return out,'line'
end
function P.rectangle(x,y,width,height,angle,left,right,ax,ay)
    local xs=assert(({{-.5,.5},{0,1},{-1,0}})[ax+1]);local ys=assert(({{-.5,.5},{0,1},{-1,0}})[ay+1])
    local c,s=f(math.cos(angle)),f(math.sin(angle));local out={}
    for _,corner in ipairs({{1,1},{2,1},{1,2},{2,2}})do
        local dx,dy=f(xs[corner[1]]*width),f(ys[corner[2]]*height)
        out[#out+1]={f(f(f(dx*c)-f(dy*s))+x),f(f(f(dx*s)+f(dy*c))+y),0,copy(corner[1]==1 and left or right)}
    end;return out,'strip'
end
function P.vertices(v,context)
    local mode=bit.band(bit.rshift(v.flags_lo,25),31)
    if not(mode>=16 and mode<=22 or mode==26 or mode==27)then return false end
    local pos=G.position(v,context);local width,height=f(v.sprite_size[1]*v.scale[1]),f(v.sprite_size[2]*v.scale[2]);local angle=v.rotation[3]
    if v.parent and bit.band(v.flags_hi,65536)==0 then width,height=f(width*v.parent.scale[1]),f(height*v.parent.scale[2]);angle=f(v.parent.rotation[3]+angle)end
    local resolution=bit.band(bit.rshift(v.flags_hi,20),7)
    if resolution==1 then width,height=f(context.screen_scale*width),f(context.screen_scale*height)
    elseif resolution==2 then width,height=f(f(context.screen_scale*.5)*width),f(f(context.screen_scale*.5)*height)end
    if mode==17 then return P.circle(pos[1],pos[2],width,angle,assert(v.vars[10000]),v.color_1,v.color_2)
    elseif mode==18 then return P.outline(pos[1],pos[2],width,angle,assert(v.vars[10000]),v.color_1)
    elseif mode==19 then return P.ring(pos[1],pos[2],width,height,angle,assert(v.vars[10000]),v.color_1)end
    local secondary=bit.band(v.flags_lo,0x60000)~=0 and v.color_2 or v.color_1
    local ax,ay=bit.band(bit.rshift(v.flags_lo,21),3),bit.band(bit.rshift(v.flags_lo,23),3)
    if mode==26 then
        local xs=assert(({{-.5,.5},{0,1},{-1,0}})[ax+1]);local c,s=f(math.cos(angle)),f(math.sin(angle));local out={}
        for n=1,2 do local d=f(xs[n]*width);out[n]={f(f(d*c)+pos[1]),f(f(d*s)+pos[2]),0,copy(n==1 and v.color_1 or secondary)}end
        return out,'line'
    end
    local right=(mode==20 or mode==22)and v.color_2 or mode==27 and secondary or v.color_1
    local out=P.rectangle(pos[1],pos[2],width,height,angle,v.color_1,right,ax,ay)
    if mode==27 then return{out[1],out[2],out[4],out[3],out[1]},'line'end
    if mode==21 or mode==22 then
        local a,b=copy(v.color_1),copy(right);a[4],b[4]=bit.rshift(a[4],1),bit.rshift(b[4],1)
        local behind=P.rectangle(pos[1],pos[2],f(width+1),f(height+1),angle,a,b,ax,ay)
        for _,p in ipairs(out)do behind[#behind+1]=p end;return behind,'border'
    end
    return out,'strip'
end
function P.draw(v,context)
    if bit.band(v.flags_lo,3)~=3 or bit.band(v.flags_hi,96)~=0 then return true end
    local points,kind=P.vertices(v,context);if points==false then return false end
    local texture=assert(context.primitive_texture,'TH16无纹理图元的白纹理服务未接入')()
    local blend=assert(context.blend)(bit.band(bit.rshift(v.flags_lo,5),15));local pixel=assert(context.pixel_center);local vertices={}
    for _,p in ipairs(points)do local x,y,z=assert(context.to_engine)(f(p[1]+pixel),f(p[2]+pixel),p[3]);local c=p[4]
        vertices[#vertices+1]={x,y,z,8,8,Color(c[4],c[1],c[2],c[3])}
    end
    if context.draw_native then return context.draw_native(texture,blend,kind,vertices)end
    if kind=='line'then
        local line={};for _,p in ipairs(vertices)do line[#line+1]={p[1],p[2],p[3],p[6]}end
        local resource=assert(FindResTexture(texture)or FindResRenderTarget(texture))
        assert(lstg.AndroidRenderLineStrip)(resource,blend,line)
    elseif kind=='border'then
        for _,i in ipairs({1,2,5,6})do RenderTexture(texture,blend,vertices[i],vertices[i+1],vertices[i+2],vertices[i+2])end
    elseif kind=='fan'then for i=2,#vertices-1 do RenderTexture(texture,blend,vertices[1],vertices[i],vertices[i+1],vertices[i+1])end
    else for i=1,#vertices-2 do RenderTexture(texture,blend,vertices[i],vertices[i+1],vertices[i+2],vertices[i+2])end end
    return true
end
return P
