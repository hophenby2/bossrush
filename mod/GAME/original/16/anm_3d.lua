-- TH16 466390广告牌及467410三维四边形的CPU几何。
local bit=require('bit')
local M=dofile('mod/GAME/original/16/matrix.lua')
local G=dofile('mod/GAME/original/16/anm_geometry.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local D={}
local xs={{-.5,.5,-.5,.5},{0,1,0,1},{-1,0,-1,0}}
local ys={{-.5,-.5,.5,.5},{0,0,1,1},{-1,-1,0,0}}
local orders={{1,2,3},{1,3,2},{2,1,3},{2,3,1},{3,1,2},{3,2,1}}
function D.billboard(v,c)
    local angle=G.total_rotation(v)[3];local sine,cosine=f(math.sin(angle)),f(math.cos(angle))
    local position={};for n=1,3 do position[n]=f(f(v.entity_pos[n]+v.pos[n])+v.pos_2[n])end
    local world=M.translation(unpack(position));local a=M.project({0,0,0},c.viewport,c.projection,c.view,world)
    if a[3]<0 or a[3]>1 then return nil end
    local b=M.project(c.right,c.viewport,c.projection,c.view,world)
    local x,y,z=f(b[1]-a[1]),f(b[2]-a[2]),f(b[3]-a[3])
    local scale=f(f(math.sqrt(x*x+y*y+z*z))*.5)
    local width=f(f(f(v.sprite_size[1]*scale)*v.scale[1])*v.scale_2[1])
    local height=f(f(f(v.sprite_size[2]*scale)*v.scale[2])*v.scale_2[2])
    local xt=assert(xs[bit.band(bit.rshift(v.flags_lo,21),3)+1]);local yt=assert(ys[bit.band(bit.rshift(v.flags_lo,23),3)+1]);local points={}
    for n=1,4 do
        local px,py=f(xt[n]*width),f(yt[n]*height)
        points[n]={f(f(f(px*cosine)-f(py*sine))+a[1]),f(f(f(py*cosine)+f(px*sine))+a[2]),a[3]}
    end
    return points
end
function D.world(v,context)
    if bit.band(v.flags_lo,65536)==0 then
        local matrix=M.copy(assert(v.sprite_matrix,'TH16三维精灵矩阵未绑定'))
        matrix[1]=f(matrix[1]*f(v.scale_2[1]*v.scale[1]));matrix[6]=f(matrix[6]*f(v.scale_2[2]*v.scale[2]))
        v.flags_lo=bit.band(v.flags_lo,bit.bnot(8))
        local resolution=bit.band(bit.rshift(v.flags_hi,20),7)
        if resolution==1 or resolution==2 then
            local scale=resolution==1 and context.screen_scale or f(context.screen_scale*.5)
            matrix[1],matrix[6]=f(matrix[1]*scale),f(matrix[6]*scale)
        end
        local rotation=G.total_rotation(v);local order=orders[bit.band(bit.rshift(v.flags_hi,2),7)+1]
        if order then for _,axis in ipairs(order)do if rotation[axis]~=0 then matrix=M.multiply(matrix,M.rotation(axis,rotation[axis]))end end end
        v.world_matrix=matrix;v.flags_lo=bit.band(v.flags_lo,bit.bnot(4))
    end
    local world=M.copy(assert(v.world_matrix,'TH16保留世界矩阵尚未初始化'));local pos={}
    for n=1,2 do pos[n]=f(f(f(v.entity_pos[n]+v.pos[n])+v.pos_2[n])-f(f(v.anchor_offset[n]*v.scale[n])*v.scale_2[n]))end
    pos[3]=world[15];G.transform(v,pos,context)
    world[13],world[14]=pos[1],pos[2];world[15]=f(f(v.entity_pos[3]+v.pos[3])+v.pos_2[3])
    return world
end
function D.quad(v,context)
    local world=D.world(v,context);local xt=assert(xs[bit.band(bit.rshift(v.flags_lo,21),3)+1]);local yt=assert(ys[bit.band(bit.rshift(v.flags_lo,23),3)+1]);local points={}
    for n=1,4 do local p=M.transform({xt[n]*256,yt[n]*256,0},world);points[n]={p[1],p[2],p[3]}end
    return points
end
function D.strip_world(v,context)
    v.sprite_matrix=M.identity();local matrix=M.identity()
    matrix[1],matrix[6]=f(v.scale_2[1]*v.scale[1]),f(v.scale_2[2]*v.scale[2])
    for axis=1,3 do if v.rotation[axis]~=0 then matrix=M.multiply(matrix,M.rotation(axis,v.rotation[axis]))end end
    v.flags_lo=bit.band(v.flags_lo,bit.bnot(12));v.world_matrix=matrix
    local world=M.copy(matrix)
    for n=1,3 do world[n+12]=f(f(v.entity_pos[n]+v.pos[n])+v.pos_2[n])end
    if bit.band(v.flags_hi,0xc0000)~=0 and not v.parent then world[13]=f(world[13]+context.game_origin[1])end
    return world
end
function D.texture_uv(v,u,w)
    local matrix=assert(v.texture_matrix)
    return f(f(u*f(v.uv_scale[1]*matrix[1]))+f(v.uv_quad[1][1]+v.uv_scroll_pos[1])),
        f(f(w*f(v.uv_scale[2]*matrix[6]))+f(v.uv_quad[1][2]+v.uv_scroll_pos[2]))
end
return D
