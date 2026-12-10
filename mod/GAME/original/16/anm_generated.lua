-- TH16 AnmVm::update_special_vertices(4632F0)：环/弧及三维圆柱/环带。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local Geometry=dofile('mod/GAME/original/16/anm_geometry.lua')
local f=V.f32
local G={}
local function color(c)return c[4]*16777216+c[1]*65536+c[2]*256+c[3]end
function G.allocate(v,count,dimension)
    assert(count>=2 and count==math.floor(count),'TH16特殊动画顶点容量无效')
    v.extra_vertices={};v.extra_capacity=count;v.extra_dimension=dimension;v.extra_bytes=count*2*(dimension==3 and 24 or 28)
end
function G.update(v,context)
    local mode=bit.band(bit.rshift(v.flags_lo,25),31)
    if mode~=9 and mode~=13 and mode~=14 and mode~=24 and mode~=25 then return end
    local n=v.vars[10000];assert(n>=2 and n<=v.extra_capacity,'TH16特殊动画顶点越界')
    local uv=assert(v.uv_quad,'TH16特殊动画精灵UV缺失');local out={};local angle,step,vstep,outer,inner,y,pos,shade
    local secondary=bit.band(v.flags_lo,0x60000)~=0;local t=0
    if mode==24 or mode==25 then
        local width=v.vars[10004];angle=V.normalize(f(v.vars[10007]-f(width*.5)));step=f(width/f(n-1));vstep=f(f(v.vars[10001])/f(n-1))
        shade=color(secondary and v.color_2 or v.color_1);y=f(v.vars[10005]*.5);outer,inner=v.vars[10006],v.vars[10006]
        if mode==25 then outer,inner,y=f(inner-y),f(y+inner),0 end
    else
        local denominator=n-1;step=f((mode==9 and f(2*math.pi)or v.rotation[1])/f(denominator));vstep=f(f(v.vars[10001])/f(denominator))
        angle=mode==9 and v.rotation[3]or mode==14 and V.normalize(v.rotation[3])or V.normalize(f(v.rotation[3]-f(v.rotation[1]*.5)))
        pos=Geometry.position(v,context);local half=f(v.scale[1]*.5);outer,inner=f(v.scale[2]+half),f(v.scale[2]-half)
        if v.parent and bit.band(v.flags_hi,65536)==0 then outer,inner=f(outer*v.parent.scale[1]),f(inner*v.parent.scale[2])end
        local resolution=bit.band(bit.rshift(v.flags_hi,20),7);local scale=resolution==1 and context.screen_scale or resolution==2 and f(context.screen_scale*.5)or nil
        if scale then outer,inner=f(outer*scale),f(inner*scale)end
        shade=color(secondary and v.color_2 or v.color_1)
    end
    local count=mode==9 and n-1 or n
    for _=1,count do
        local x,z=f(math.cos(angle)*outer),f(math.sin(angle)*outer);local bx,bz=f(math.cos(angle)*inner),f(math.sin(angle)*inner)
        local u1,u2=f(v.uv_scroll_pos[1]+uv[1][1]),f(uv[2][1]+v.uv_scroll_pos[1]);local w=f(v.uv_scroll_pos[2]+t)
        if mode==24 or mode==25 then
            out[#out+1]={x,y,z,u1,w,shade};out[#out+1]={bx,f(-y),bz,u2,w,shade}
        else
            out[#out+1]={f(x+pos[1]),f(z+pos[2]),pos[3],u1,w,mode==9 and color(v.color_1)or shade}
            out[#out+1]={f(bx+pos[1]),f(bz+pos[2]),pos[3],u2,w,shade}
        end
        t=f(t+vstep);angle=V.normalize(f(angle+step))
    end
    if mode==9 then
        for i=1,2 do local a=out[i];out[#out+1]={a[1],a[2],a[3],a[4],f(v.uv_scroll_pos[2]+t),a[6]}end
    end
    v.extra_vertices=out
end
return G
