-- TH16 438750的曲线条带，两侧用相邻角度的最短中角，纵向UV由原始精灵给出。
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local pi,tau,half=f(math.pi),f(2*math.pi),f(math.pi/2)
local G={}
local function mid(cur,prev)
    local d
    if f(prev-cur)>pi then d=f(prev-f(cur+tau))elseif f(cur-prev)>pi then d=f(prev-f(cur-tau))else d=f(prev-cur)end
    d=V.normalize(d);d=V.normalize(f(d*.5));return V.normalize(f(d+cur))
end
function G.build(l,context)
    local vertices={};local count=tonumber(l.inner.segment_count);local u=0;local width=f(l.inner.laser_new_arg_4*.5)
    for i=0,count-1 do
        local s=l.segments[i]
        for side=0,1 do
            local a=V.normalize(f(s.angle+(side==0 and half or-half)))
            if i~=0 then a=mid(a,V.normalize(f(l.segments[i-1].angle+(side==0 and half or-half))))end
            local x,y=f(math.cos(a)*width),f(math.sin(a)*width)
            vertices[#vertices+1]={f(f(s.pos.x+x)+f(context.game_origin[1])),f(f(s.pos.y+y)+f(assert(context.arcade_y,'TH16曲线条带缺少街机区上边界'))),0,
                u,l.body.uv_quad[side==0 and 1 or 3][2],0xffffffff}
        end
        u=f(u+f(1/f(count-1)))
    end;l.vertices=vertices;return vertices
end
return G
