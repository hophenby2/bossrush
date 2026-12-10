-- TH12 GeneratedAnimation.cpp：33顶点扇形，独立保存半径漂移和原始随机消费。
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local G={}
local step=f(f(2*math.pi)/31)
function G.new(v)
    local random=assert(v.text_random or v.random,'TH12生成动画缺少随机源')
    local g={vertices={},radii={},changes={},drift=f(random:Float(-1,1)*f(1/120)),secondary_drift=f(random:Float(-1,1)*f(1/120))}
    local theta=-f(math.pi);local change=f(random:Float(-1,1)*f(1/15))
    g.vertices[1]={v.position[1],v.position[2],.5,.5}
    for n=1,31 do
        if theta>=f(math.pi)then theta=f(theta-f(2*math.pi))end
        local vertex={0,0,f(f(math.cos(theta)*.5)+.5),f(f(math.sin(theta)*.5)+.5)}
        local radius=f(f(random:Float(-1,1)*8)+80);g.radii[n],g.changes[n]=radius,change
        change=f(change+f(random:Float(-1,1)*f(1/30)));change=math.max(f(-1/15),math.min(f(1/15),change))
        vertex[1],vertex[2]=f(f(math.cos(theta)*radius)+v.position[1]),f(f(math.sin(theta)*radius)+v.position[2])
        g.vertices[n+1]=vertex;theta=f(theta+step)
    end
    -- 原初始化未写末顶点，首绘不能把未初始化内存当作Lua坐标；闭合到首个外圈点。
    local first=g.vertices[2];g.vertices[33]={first[1],first[2],first[3],first[4]}
    return g
end
local function shift(g,index)
    for n=1,33 do local p=g.vertices[n];if p then p[index]=f(p[index]+1)end end
end
function G.update(v)
    local g=v.generated_blob;local theta=-f(math.pi)
    local center=g.vertices[1];center[1],center[2]=v.position[1],v.position[2]
    center[3]=f(center[3]+g.drift);if center[3]<0 then shift(g,3)end
    center[4]=f(center[4]+g.drift);if center[4]<0 then shift(g,4)end
    for n=1,31 do
        local p=g.vertices[n+1];p[3]=f(p[3]+g.drift);if p[3]<0 then shift(g,3)end
        p[4]=f(p[4]+g.drift);if p[4]<0 then shift(g,4)end
        local radius=f(g.radii[n]+g.changes[n]);g.radii[n]=radius
        p[1],p[2]=f(f(math.cos(theta)*radius)+v.position[1]),f(f(math.sin(theta)*radius)+v.position[2])
        theta=f(theta+step)
    end
    local first=g.vertices[2];g.vertices[33]={first[1],first[2],first[3],first[4]}
end
function G.draw(v,x,y,s,alpha)
    local g=v.generated_blob;local tw,th=GetTextureSize(s.tex)
    if lstg.SetTextureSamplerState then lstg.SetTextureSamplerState(s.tex,'linear+wrap')end
    local c=v.color;local a=math.floor(v.alpha[1]*(alpha or 1))
    local function point(n)
        local p=assert(g.vertices[n]);return{x+p[1],y-p[2],0,p[3]*tw,p[4]*th,Color(n==1 and a or 0,c[1],c[2],c[3])}
    end
    for n=2,32 do local last=point(n+1);RenderTexture(s.tex,v.blend,point(1),point(n),last,last)end
end
return G
