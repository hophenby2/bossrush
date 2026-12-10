-- TH16 43C780/43C940相机和40A7D0场景包围盒裁剪。
local M=dofile('mod/GAME/original/16/matrix.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local C={}
function C.apply_3d(c)
    local eye,at={},{}
    for n=1,3 do eye[n]=f(c.position[n]+c.rocking_1[n]);at[n]=f(eye[n]+c.facing[n])end
    c.eye,c.at=eye,at
    c.view=M.look_at(eye,at,c.up)
    c.projection=M.perspective(c.fov,f(c.viewport[3]/c.viewport[4]),30,8000)
    local a,b=c.facing,c.up
    local x=f(f(a[2]*b[3])-f(a[3]*b[2]))
    local y=f(f(a[3]*b[1])-f(a[1]*b[3]))
    local z=f(f(a[1]*b[2])-f(a[2]*b[1]))
    c.right=M.normalize(x,y,z)
    return c
end
function C.update_2d(c)
    local v=c.viewport
    local eye={f(v[1]+f(v[3]*.5)),f(f(v[4]*.5)+v[2]),f(math.floor(v[4]/2)/f(math.tan(f(c.fov*.5))))}
    c.eye,c.at,c.up=eye,{eye[1],eye[2],0},{0,-1,0}
    c.view=M.look_at(c.eye,c.at,c.up)
    c.projection=M.perspective(c.fov,f(v[3]/v[4]),1,10000)
    return c
end
function C.from_stage(s,viewport)
    return C.apply_3d{position=s.position,rocking_1=s.rocking_1,facing=s.camera_facing,up=s.up,fov=s.fov,viewport=viewport,shake=s.shake_offset or{0,0}}
end
function C.culled(object,pos,distance,c,arcade)
    local d={}
    for n=1,3 do d[n]=f(f(object.center[n]+pos[n])-f(c.position[n]+c.rocking_1[n]))end
    if f(f(f(d[2]*d[2])+f(d[1]*d[1]))+f(d[3]*d[3]))>distance then return true end
    local x,y,z=unpack(object.center);local hx,hy,hz=f(object.size[1]*.5),f(object.size[2]*.5),f(object.size[3]*.5)
    local points={}
    for _,sx in ipairs({1,-1})do for _,sy in ipairs({1,-1})do for _,sz in ipairs({1,-1})do
        points[#points+1]={f(x+sx*hx),f(y+sy*hy),f(z+sz*hz)}
    end end end
    for _,sz in ipairs({-1,1})do for _,sy in ipairs({-1,1})do points[#points+1]={x,f(y+sy*hy),f(z+sz*hz)}end end
    points[13],points[14]={x,f(y-hy),z},{x,f(y+hy),z}
    points[15],points[16]={x,f(y-hy),f(z-f(hz*.5))},{x,f(y+hy),f(z+f(hz*.5))}
    local left,top=arcade[1],arcade[2];local right,bottom=f(left+384),f(top+448)
    local minx,miny,maxx,maxy=f(right+8),f(bottom+8),f(left-8),f(top-8)
    local world=M.translation(unpack(pos))
    for _,p in ipairs(points)do
        local q=M.project(p,c.viewport,c.projection,c.view,world)
        if q[3]>=0 and q[3]<=1 then minx,maxx=math.min(minx,q[1]),math.max(maxx,q[1]);miny,maxy=math.min(miny,q[2]),math.max(maxy,q[2])end
    end
    return not(maxx>=left and right>=minx and maxy>=top and bottom>=miny)
end
return C
