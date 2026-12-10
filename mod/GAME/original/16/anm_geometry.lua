-- TH16 406A70/406C40/464DD0/465C40/4660B0：父链坐标、锚点及二维四角。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local G={}
local xs={{-.5,.5,-.5,.5},{0,1,0,1},{-1,0,-1,0}}
local ys={{-.5,-.5,.5,.5},{0,0,1,1},{-1,-1,0,0}}
local function independent(v)return bit.band(v.flags_hi,65536)~=0 end
local function mode(v,shift,mask)return bit.band(bit.rshift(v.flags_hi,shift),mask)end
function G.total_rotation(v,depth)
    depth=(depth or 0)+1;assert(depth<=256,'TH16 ANM旋转父链成环')
    v.total_rotation={unpack(v.rotation)}
    if v.root and not independent(v)then
        local parent=G.total_rotation(v.root,depth)
        for n=1,3 do v.total_rotation[n]=f(v.total_rotation[n]+parent[n]);v.rotation[n]=V.normalize(v.rotation[n])end
    end
    return v.total_rotation
end
function G.transform(v,position,context,depth)
    local resolution=mode(v,20,7);local scale
    if resolution==1 or resolution==3 then scale=f(context.screen_scale)
    elseif resolution==2 or resolution==4 then scale=f(context.screen_scale*.5)end
    if scale then for n=1,3 do position[n]=f(position[n]*scale)end end
    if v.root and not independent(v)then
        if bit.band(v.flags_hi,0x800000)~=0 then
            local sine,cosine=f(math.sin(v.root.rotation[3])),f(math.cos(v.root.rotation[3]));local x,y=position[1],position[2]
            position[1],position[2]=f(f(x*cosine)-f(y*sine)),f(f(y*cosine)+f(x*sine))
        end
        local parent=G.position(v.root,context,depth)
        for n=1,3 do position[n]=f(position[n]+parent[n])end
    else
        local origin=mode(v,18,3)
        if origin~=0 then
            local base=origin==1 and context.game_origin or context.hud_origin
            position[1],position[2]=f(position[1]+f(base[1])),f(position[2]+f(base[2]))
        end
    end
    return position
end
function G.position(v,context,depth)
    depth=(depth or 0)+1;assert(depth<=256,'TH16 ANM位置父链成环')
    local position={};for n=1,3 do position[n]=f(f(v.entity_pos[n]+v.pos[n])+v.pos_2[n])end
    return G.transform(v,position,context,depth)
end
function G.corners(v,context,rotated)
    local sine,cosine
    if rotated then local angle=G.total_rotation(v)[3];sine,cosine=f(math.sin(angle)),f(math.cos(angle))end
    local ax,ay=bit.band(bit.rshift(v.flags_lo,21),3),bit.band(bit.rshift(v.flags_lo,23),3)
    local xt,yt=assert(xs[ax+1],'TH16水平锚点无效'),assert(ys[ay+1],'TH16垂直锚点无效')
    local resolution=mode(v,20,7);local screen=resolution==1 and f(context.screen_scale)or resolution==2 and f(context.screen_scale*.5)or nil
    local sx,sy=f(v.scale_2[1]*v.scale[1]),f(v.scale_2[2]*v.scale[2])
    if v.parent and not independent(v)then sx,sy=f(sx*f(v.parent.scale_2[1]*v.parent.scale[1])),f(sy*f(v.parent.scale_2[2]*v.parent.scale[2]))end
    local position=G.position(v,context);local z=f(f(v.entity_pos[3]+v.pos[3])+v.pos_2[3]);local out={}
    for n=1,4 do
        local x,y=f(f(xt[n]*v.sprite_size[1])-v.anchor_offset[1]),f(f(yt[n]*v.sprite_size[2])-v.anchor_offset[2])
        if screen then x,y=f(x*screen),f(y*screen)end;x,y=f(x*sx),f(y*sy)
        if rotated then out[n]={f(f(f(x*cosine)-f(y*sine))+position[1]),f(f(f(y*cosine)+f(x*sine))+position[2]),z}
        else out[n]={f(x+position[1]),f(y+position[2]),z}end
    end
    return out
end
local function round_even(value)
    local low=math.floor(value);local part=value-low
    if part>.5 or part==.5 and low%2~=0 then return low+1 end;return low
end
function G.screen_quad(points,offset,snap)
    local out={};for n,p in ipairs(points)do out[n]={f(p[1]+offset[1]),f(p[2]+offset[2]),p[3]}end
    if snap then
        local left,right,top,bottom=f(round_even(out[1][1])-.5),f(round_even(out[2][1])-.5),f(round_even(out[1][2])-.5),f(round_even(out[3][2])-.5)
        out[1][1],out[3][1],out[2][1],out[4][1]=left,left,right,right
        out[1][2],out[2][2],out[3][2],out[4][2]=top,top,bottom,bottom
    end
    return out
end
return G
