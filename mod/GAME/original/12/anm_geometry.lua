-- TH12 ScenePrimitiveRectangles / Circles；保留条带顶点色与外圈半透明边缘。
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local G={}
function G.rectangle(x,y,width,height,angle,first,second)
    local sine,cosine=angle==0 and 0 or f(math.sin(angle)),angle==0 and 1 or f(math.cos(angle))
    local w,h=f(width*.5),f(height*.5)
    return{{f(x+f(f(w*cosine)-f(h*sine))),f(f(f(cosine*h)+f(sine*w))+y),first},
        {f(x-f(f(sine*h)+f(cosine*w))),f(y+f(f(cosine*h)-f(sine*w))),second or first},
        {f(f(f(sine*h)+f(cosine*w))+x),f(f(f(sine*w)-f(cosine*h))+y),first},
        {f(f(f(sine*h)-f(cosine*w))+x),f(y-f(f(sine*w)+f(cosine*h))),second or first}}
end
function G.circle(x,y,radius,angle,count,center,edge)
    assert(count>0 and count==math.floor(count),'TH12圆形原语顶点数无效')
    local rows={{x,y,center}};local step=f(f(2*math.pi)/count)
    for _=1,count+1 do
        rows[#rows+1]={f(f(math.cos(angle)*radius)+x),f(y+f(math.sin(angle)*radius)),edge}
        angle=V.normalize(f(angle+step))
    end
    return rows
end
local function color(c,a,factor)return Color(math.floor(a*(factor or 1)),c[1],c[2],c[3])end
function G.draw(v,x,y,alpha)
    local mode=v.drawmode
    if not(mode and mode>=14 and mode<=20 and mode~=17)then return false end
    local px,py=x+v.position[1],v.position[2]
    local theta=v.rotation[3];local width=v.primitive_width*v.scale[1]
    local height=(v.primitive_height or 0)*v.scale[2]
    if v.parent then
        local p=v.parent;px,py=px+p.position[1],py+p.position[2]
        width,height,theta=width*p.scale[1],height*p.scale[2],theta+p.rotation[3]
    end
    local tex,u,w,tw,th=GetImageTextureRegion('white');u,w=u+tw*.5,w+th*.5
    local a1,a2=v.alpha[1],v.alpha2[1]
    local function point(p)return{p[1],y-p[2],0,u,w,p[3]}end
    local function triangle(a,b,c)RenderTexture(tex,v.blend,point(a),point(b),point(c),point(c))end
    if mode==14 or mode>=18 then
        local function rect(width,height,first,second)
            local p=G.rectangle(px,py,width,height,theta,first,second)
            triangle(p[1],p[2],p[3]);triangle(p[2],p[3],p[4])
        end
        if mode==19 or mode==20 then
            rect(width+1,height+1,color(v.color,math.floor(a1/2),alpha),mode==20 and color(v.color2,math.floor(a2/2),alpha)or nil)
        end
        rect(width,height,color(v.color,a1,alpha),(mode==18 or mode==20)and color(v.color2,a2,alpha)or nil)
    else
        local p=G.circle(px,py,width,theta,v.vars[10000],color(v.color,a1,alpha),color(v.color2,a2,alpha))
        if mode==15 then for n=2,#p-1 do triangle(p[1],p[n],p[n+1])end
        else
            for n=2,#p-1 do
                local a,b=p[n],p[n+1];local dx,dy=b[1]-a[1],b[2]-a[2];local length=math.sqrt(dx*dx+dy*dy)
                if length>0 then
                    local ox,oy=-dy/length*.5,dx/length*.5;local co=color(v.color,a1,alpha)
                    local q={{a[1]-ox,a[2]-oy,co},{a[1]+ox,a[2]+oy,co},{b[1]-ox,b[2]-oy,co},{b[1]+ox,b[2]+oy,co}}
                    triangle(q[1],q[2],q[3]);triangle(q[2],q[3],q[4])
                end
            end
        end
    end
    return true
end
return G
