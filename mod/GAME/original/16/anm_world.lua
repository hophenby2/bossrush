-- 40E490原始世界坐标与46F510后代搜索；均不加入屏幕原点或分辨率缩放。
local bit=require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local W={}
function W.position(v,depth)
    depth=(depth or 0)+1;assert(depth<=256,'TH16动画父链成环')
    local p={};for i=1,3 do p[i]=f(f(v.entity_pos[i]+v.pos[i])+v.pos_2[i])end
    if v.root and bit.band(v.flags_hi,65536)==0 then
        if bit.band(v.flags_hi,0x800000)~=0 then
            local s,c=f(math.sin(v.root.rotation[3])),f(math.cos(v.root.rotation[3]));local x,y=p[1],p[2]
            p[1],p[2]=f(f(x*c)-f(y*s)),f(f(y*c)+f(x*s))
        end
        local parent=W.position(v.root,depth);for i=1,3 do p[i]=f(p[i]+parent[i])end
    end
    return p
end
function W.search(v,script,n,depth)
    depth=(depth or 0)+1;assert(depth<=256,'TH16动画子链成环')
    for i,child in ipairs(v.children)do
        if child.id==script or script==-1 then if n==0 then return child end;n=n-1 end
        -- 原作递归返回后不带回子树消耗的nth。
        if #child.children>0 then local found=W.search(child,script,n,depth);if found then return found end end
        if v.id==-2 and i==#v.children then return child end
    end
end
return W
