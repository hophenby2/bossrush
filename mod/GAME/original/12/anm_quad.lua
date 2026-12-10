-- TH12 AnimationGeometry/AnimationVmRotation 的二维四角；用于原始出屏检查。
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local Q={}
local zero={0,0,0}
local function center(v,offset)
    local p,e=v.position or zero,v.other_position or zero;offset=offset or zero
    return{f(offset[1]+p[1]+e[1]),f(offset[2]+p[2]+e[2]),f((offset[3]or 0)+(p[3]or 0)+(e[3]or 0))}
end
function Q.build(v,width,height,offset,parent_offset)
    local mode=v.drawmode or 0
    assert(mode>=0 and mode<=3,'TH12 非二维动画不能用于射击四角检查')
    local w,h=f(width*v.scale[1]),f(height*v.scale[2]);local parent=v.parent
    if parent then w,h=f(w*parent.scale[1]),f(h*parent.scale[2])end
    local c=center(v,offset);local ax,ay=v.anchor_x or 0,v.anchor_y or 0
    assert(ax<3 and ay<3,'TH12 四角锚点域未经确认')
    local left=ax==0 and f(-w*.5)or ax==1 and 0 or -w
    local right=ax==0 and f(w*.5)or ax==1 and w or 0
    local top=ay==0 and f(-h*.5)or ay==1 and 0 or -h
    local bottom=ay==0 and f(h*.5)or ay==1 and h or 0
    if mode==1 then
        if parent then local p=center(parent,parent_offset);c[1],c[2]=f(c[1]+p[1]),f(c[2]+p[2])end
        local theta=f(v.rotation[3]+(parent and parent.rotation[3]or 0));local co,si=f(math.cos(theta)),f(math.sin(theta))
        local rows={}
        for i,p in ipairs({{left,top},{right,top},{left,bottom},{right,bottom}})do
            rows[i]={f(c[1]+f(f(co*p[1])-f(si*p[2]))),f(c[2]+f(f(co*p[2])+f(si*p[1]))),c[3]}
        end
        return rows
    end
    left,top=f(c[1]+left),f(c[2]+top)
    if mode==0 then if ax==0 then left=math.floor(left)end;if ay==0 then top=math.floor(top)end end
    right=ax==0 and f(left+w)or f(c[1]+right);bottom=ay==0 and f(top+h)or f(c[2]+bottom)
    local rows={{left,top,c[3]},{right,top,c[3]},{left,bottom,c[3]},{right,bottom,c[3]}}
    if parent then
        local p=center(parent,parent_offset)
        for _,q in ipairs(rows)do q[1],q[2]=f(q[1]+p[1]),f(q[2]+p[2])end
    end
    return rows
end
function Q.animation(v)
    local sprite=assert(OriginalANM.sprite_info(v),'TH12 四角缺少真实精灵')
    local origin=v.native_origin or zero
    local offset={f(origin[1]+224),f(origin[2]+16),origin[3]or 0}
    return Q.build(v,v.sprite_width or v.primitive_width or sprite[4],v.primitive_height or sprite[5],offset)
end
return Q
