-- TH16 4438C0/4439E0/443AF0：自机矩形、圆形和有方向的激光接触。
-- 中弹状态由本作自机宿主处理；三个入口的无敌帧返回值差异保留原样。
local bit=require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local K={}
local function finish(p,only,rotated)
    if assert(p.host.dialogue)()then return 0 end
    if only~=0 then return 2 end
    if p.state==2 or p.state==3 or p.state==4 then return 0 end
    if p.iframes.current>0 then return rotated and 0 or 1 end
    assert(p.host.contact,'TH16中弹状态入口未接入')(p);return 1
end
function K.refresh(p)
    local scale=bit.band(p.flags,16)~=0 and p.player_scale or 1
    local hx,hy=f(p.hurtbox_halfsize.x*scale),f(p.hurtbox_halfsize.y*scale)
    p.hurtbox_min={x=f(p.pos.x-hx),y=f(p.pos.y-hy)}
    p.hurtbox_max={x=f(p.pos.x+hx),y=f(p.pos.y+hy)}
end
function K.circle(p,pos,radius,only)
    local dx,dy=f(p.pos.x-pos.x),f(p.pos.y-pos.y)
    local distance=f(f(dx*dx)+f(dy*dy));local hitbox=p.hitbox_radius
    if bit.band(p.flags,16)~=0 then hitbox=f(hitbox*f(p.player_scale*f(3.6)))end
    local r2=f(radius*radius)
    if distance>=f(f(hitbox*hitbox)+r2)then
        local graze=f(math.max(40,f(radius/f(2.5)))+hitbox)
        return distance>=f(f(graze*graze)+r2)and 0 or 2
    end
    return finish(p,only,false)
end
function K.rectangle(p,pos,size,only)
    local hx,hy=f(size.x*.5),f(size.y*.5);local lo,hi=p.hurtbox_min,p.hurtbox_max
    if lo.x>f(pos.x+hx)or lo.y>f(pos.y+hy)or f(pos.x-hx)>hi.x or f(pos.y-hy)>hi.y then
        if lo.x>f(pos.x+24)or lo.y>f(pos.y+24)or f(pos.x-24)>hi.x or f(pos.y-24)>hi.y then return 0 end
        return 2
    end
    return finish(p,only,false)
end
function K.rotated(p,pos,angle,width,length,only)
    local dx,dy=f(p.pos.x-pos.x),f(p.pos.y-pos.y);local s,c=f(math.sin(-angle)),f(math.cos(-angle))
    local y,x=f(f(dy*c)+f(dx*s)),f(f(dx*c)-f(dy*s));local half=p.hurtbox_halfsize
    local hw,negative=f(width*.5),f(width*-.5)
    local function outside(scale)
        local hx,hy=f(half.x*scale),f(half.y*scale)
        return f(x-hx)>length or f(y-hy)>hw or 0>f(x+hx)or negative>f(y+hy)
    end
    if outside(16)then return 0 end
    if outside(1)then return 2 end
    return finish(p,only,true)
end
return K
