-- D3DX9行向量矩阵：字段按float32存储，供TH16三维ANM和相机使用。
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local M={}
function M.identity()return{1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1}end
-- 矩阵固定16项，避免变长返回切断调用方的JIT轨迹。
function M.copy(a)return{a[1],a[2],a[3],a[4],a[5],a[6],a[7],a[8],a[9],a[10],a[11],a[12],a[13],a[14],a[15],a[16]}end
function M.multiply(a,b)
    local out={}
    for r=0,3 do for c=1,4 do
        out[r*4+c]=f(a[r*4+1]*b[c]+a[r*4+2]*b[c+4]+a[r*4+3]*b[c+8]+a[r*4+4]*b[c+12])
    end end;return out
end
function M.rotation(axis,angle)
    local c,s=f(math.cos(angle)),f(math.sin(angle));local out=M.identity()
    if axis==1 then out[6],out[7],out[10],out[11]=c,s,-s,c
    elseif axis==2 then out[1],out[3],out[9],out[11]=c,-s,s,c
    elseif axis==3 then out[1],out[2],out[5],out[6]=c,s,-s,c
    else error('TH16矩阵旋转轴无效')end;return out
end
function M.translation(x,y,z)local out=M.identity();out[13],out[14],out[15]=f(x),f(y),f(z);return out end
function M.normalize(x,y,z)
    local length=math.sqrt(x*x+y*y+z*z)
    if length==0 then return{0,0,0}end
    return{f(x/length),f(y/length),f(z/length)}
end
function M.cross(a,b)return{f(a[2]*b[3]-a[3]*b[2]),f(a[3]*b[1]-a[1]*b[3]),f(a[1]*b[2]-a[2]*b[1])}end
local function dot(a,b)return f(a[1]*b[1]+a[2]*b[2]+a[3]*b[3])end
function M.look_at(eye,at,up)
    local z=M.normalize(f(at[1]-eye[1]),f(at[2]-eye[2]),f(at[3]-eye[3]))
    local x=M.cross(up,z);x=M.normalize(x[1],x[2],x[3]);local y=M.cross(z,x)
    return{x[1],y[1],z[1],0,x[2],y[2],z[2],0,x[3],y[3],z[3],0,-dot(x,eye),-dot(y,eye),-dot(z,eye),1}
end
function M.perspective(fov,aspect,near,far)
    local y=f(1/math.tan(f(fov*.5)));local z=f(far/f(far-near))
    return{f(y/aspect),0,0,0,0,y,0,0,0,0,z,1,0,0,f(-near*z),0}
end
function M.transform(p,m)
    local out={}
    for c=1,4 do out[c]=f(p[1]*m[c]+p[2]*m[c+4]+p[3]*m[c+8]+(p[4]or 1)*m[c+12])end
    return out
end
function M.project(p,viewport,projection,view,world)
    local matrix=M.multiply(M.multiply(world,view),projection);local t=M.transform(p,matrix)
    local x,y,z=f(t[1]/t[4]),f(t[2]/t[4]),f(t[3]/t[4])
    return{f(viewport[1]+(1+x)*viewport[3]*.5),f(viewport[2]+(1-y)*viewport[4]*.5),f(viewport[5]+z*(viewport[6]-viewport[5]))}
end
return M
