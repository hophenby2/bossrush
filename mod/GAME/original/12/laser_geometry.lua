-- 42CCA0：曲线激光每节点两个顶点，转角取最短弧的中点；宽度读取原始发射包。
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local G={}
local function side(nodes,index,sign)
    local n=nodes[index];local angle=f(n.angle+sign*math.pi/2)
    if index>1 then
        local current=V.normalize(angle);local previous=V.normalize(f(nodes[index-1].angle+sign*math.pi/2))
        local difference=previous-current
        if difference>math.pi then difference=previous-(current+2*math.pi)
        elseif -difference>math.pi then difference=previous-(current-2*math.pi)end
        difference=f(difference);angle=f(current+V.normalize(f(V.normalize(difference)*.5)))
    end
    return V.normalize(angle)
end
function G.vertices(l,v0,v1)
    local result={};local u=0;local count=#l.nodes
    for i,n in ipairs(l.nodes)do
        for sideIndex,sign in ipairs({1,-1})do
            local a=side(l.nodes,i,sign);local radius=f(l.params.width*.5)
            local x,y=f(n.x+f(math.cos(a)*radius)),f(n.y+f(math.sin(a)*radius))
            result[#result+1]={f(x+224),f(y+16),0,1,4294967295,u,sideIndex==1 and v0 or v1}
        end
        u=f(u+1/(count-1))
    end
    return result
end
function G.draw(l)
    local vm=l.vm;if not vm.visible then return end
    local s=OriginalANM.sprite_resource(vm);local tw,th=GetTextureSize(s.tex)
    if lstg.SetTextureSamplerState then lstg.SetTextureSamplerState(s.tex,'linear+wrap')end
    local v0,v1=s[3]*s.uvy/th+vm.v,(s[3]+s[5])*s.uvy/th+vm.v
    local vertices=G.vertices(l,v0,v1);local color=Color(255,255,255,255)
    local function point(n)return{n[1]-224,240-n[2],.5,(n[6]+vm.u)*tw,n[7]*th,color}end
    for i=1,#vertices-2,2 do
        RenderTexture(s.tex,vm.blend,point(vertices[i]),point(vertices[i+2]),point(vertices[i+3]),point(vertices[i+1]))
    end
end
return G
