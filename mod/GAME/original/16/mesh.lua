-- TH16 Fog::set_rect(418DF0)与StageInner::step_fog(40C4A0)。
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local T=dofile('mod/GAME/original/16/timer.lua')
local R=dofile('mod/GAME/original/16/random.lua')
local f=V.f32
local M={}
function M.new(rows,columns,context)
    assert(rows>=2 and columns>=2);assert(context and context.origin and context.width and context.height)
    return{rows=rows,columns=columns,context=context,vertices={},positions={}}
end
function M.reset(m,x,y,width,height)
    local c=m.context;local dx,dy=f(width/f(m.rows-1)),f(height/f(m.columns-1))
    local px,origin=f(f(c.origin[1])+x),f(f(c.origin[2])+y);local py=origin;m.vertices,m.positions={},{}
    for i=0,m.rows-1 do
        for j=0,m.columns-1 do
            local u,v=f(px/f(c.width)),f(py/f(c.height));local index=i*m.columns+j+1
            m.positions[index]={px,py,0};m.vertices[index]={px,py,0,math.max(0,u),math.max(0,v),0xffffffff}
            py=f(py+dy)
        end
        py=origin;px=f(px+dx)
    end
end
function M.normalize(x,y,z)
    -- D3DXVec3Normalize的便携float32边界；保留TH16传入的巨大Z分量。
    local length=f(math.sqrt(f(f(f(x*x)+f(y*y))+f(z*z))))
    if length==0 then return 0,0,0 end
    return f(x/length),f(y/length),f(z/length)
end
function M.strips(m)
    local out={}
    for i=0,m.rows-2 do
        local strip={};out[i+1]=strip
        for j=0,m.columns-1 do
            for _,index in ipairs({i*m.columns+j+1,(i+1)*m.columns+j+1})do
                local src=m.vertices[index];strip[#strip+1]={src[1],src[2],src[3],src[4],src[5],src[6]}
            end
        end
    end
    return out
end
local function sine(x)return f(math.sin(x))end
function M.stage(s,scale,unsafe_random,spell_active)
    local m=s.mesh;if not m then return end
    local px,py=s.wave_angle_a,s.wave_angle_b
    if s.fog_kind==1 then
        if spell_active then T.tick(s.fog_timer,scale);return end
        M.reset(m,-192,320,384,128)
        local amplitude=s.fog_timer.fraction<60 and f(f(s.fog_timer.fraction*6)/60)or 6
        for i=0,m.rows-1 do
            for j=0,m.columns-1 do
                local v=m.vertices[i*m.columns+j+1];v[6]=0x80ffffff
                local t=f(f(f(j)*amplitude)/f(m.columns-1));local dx,dy=f(sine(px)*t),f(sine(py)*t)
                if i~=0 and j~=0 and i~=m.rows-1 and j~=m.columns-1 then v[1],v[2]=f(v[1]+dx),f(v[2]+dy)end
                px=V.normalize(f(px+f(.66842401)))
            end
            py=V.normalize(f(py-f(f(f(math.pi)*10)/21)))
        end
        s.wave_angle_a=V.normalize(f(s.wave_angle_a+f(f(math.pi)/64)))
        s.wave_angle_b=V.normalize(f(s.wave_angle_b+f(f(math.pi)/80)))
    elseif s.fog_kind==2 then
        local radius=s.distortion_radius;local squared=f(radius*radius)
        if radius>s.distortion_min_radius then s.distortion_radius=f(radius-2)end
        M.reset(m,f(-radius),f(224-radius),f(radius+radius),f(radius+radius))
        for n,v in ipairs(m.vertices)do
            local point=m.positions[n];local dx,dy,dz=f(point[1]-224),f(point[2]-240),f(point[3]-squared)
            local remaining=f(squared-f(f(dx*dx)+f(dy*dy)))
            if remaining>=0 then
                local factor=f(remaining/squared);v[6]=0x60ffffff;local magnitude=f(factor*32)
                local nx,ny=(m.context.normalize or M.normalize)(dx,dy,dz)
                dx,dy=f(nx*magnitude),f(ny*magnitude)
                dx=f(dx+f(f(sine(px)*factor)*8));dy=f(dy+f(f(sine(py)*factor)*8))
                v[1],v[2],v[3]=f(v[1]+dx),f(v[2]+dy),0;point[3]=0
            else v[6]=0x00ffffff end
            px=V.normalize(f(px+f(f(math.pi)/2)));py=V.normalize(f(py-f(f(f(math.pi)*2)/9)))
        end
        s.wave_angle_a=V.normalize(f(s.wave_angle_a+f(f(math.pi)/64)))
        local random=R.float01(assert(unsafe_random))
        s.wave_angle_b=V.normalize(f(f(f(f(random*f(math.pi))/40)+f(f(math.pi)/80))+s.wave_angle_b))
    end
    T.tick(s.fog_timer,scale)
end
function M.enemy(a,scale)
    local fog=a.fog;if not fog or not fog.mesh then return end
    local m=fog.mesh;local c=m.context;local radius=fog.current_radius;local px,py=fog.wave_angle_x,fog.wave_angle_y
    if fog.radius>radius then fog.current_radius=f(f(scale*2)+radius)end
    local pos=a.final_pos.pos
    M.reset(m,f(f(pos.x-radius)-20),f(f(pos.y-radius)-20),f(f(radius+radius)+40),f(f(radius+radius)+40))
    local center_x,center_y=f(f(f(c.width)*.5)+pos.x),f(f(c.origin[2])+pos.y);local squared=f(radius*radius)
    local left,top=assert(c.arcade_x,'TH16敌机网格需要游戏区左边界'),c.origin[2]
    for n,v in ipairs(m.vertices)do
        local p=m.positions[n];local dx,dy,dz=f(p[1]-center_x),f(p[2]-center_y),f(p[3]-pos.z)
        local remainder=f(squared-f(f(dx*dx)+f(dy*dy)))
        if remainder>=0 then
            local t=f(remainder/squared);local color=0xff000000
            for shift=0,16,8 do
                local value=bit.band(bit.rshift(fog.color,shift),255)
                color=color+math.floor(f(255-f(f(255-value)*t)))*2^shift
            end
            v[6]=color;local magnitude=f(t*32);local nx,ny=(c.normalize or M.normalize)(dx,dy,dz)
            dx=f(f(nx*magnitude)+f(f(sine(px)*t)*8));dy=f(f(ny*magnitude)+f(f(sine(py)*t)*8))
            v[1],v[2],v[3],p[3]=f(v[1]+dx),f(v[2]+dy),0,0
        else v[6]=bit.band(v[6],0xffffff)end
        px=V.normalize(f(px+f(f(math.pi)/32)));py=V.normalize(f(py-f(f(math.pi)/64)))
        if p[1]<=left then v[1],p[1]=left+1,left+1 elseif p[1]>=left+384 then v[1],p[1]=left+383,left+383 end
        if p[2]<=top then v[2],p[2]=top+1,top+1 elseif p[2]>=top+448 then v[2],p[2]=top+447,top+447 end
        v[4],v[5]=math.max(0,f(p[1]/f(c.width))),math.max(0,f(p[2]/f(c.height)))
    end
    fog.wave_angle_x=V.normalize(f(f(scale*f(f(math.pi)/16))+fog.wave_angle_x))
    fog.wave_angle_y=V.normalize(f(f(scale*f(f(math.pi)/32))+fog.wave_angle_y))
end
function M.draw(m,target)
    local c=m.context
    local function vertex(index)
        local v=m.vertices[index]
        local u,w=WorldToScreen(v[4]*c.width-c.origin[1],240-v[5]*c.height)
        return{v[1]-c.origin[1],240-v[2],v[3],u,w,Color(v[6])}
    end
    for i=0,m.rows-2 do for j=0,m.columns-2 do
        local index=i*m.columns+j+1
        local a,b,d,e=vertex(index),vertex(index+m.columns),vertex(index+1),vertex(index+m.columns+1)
        if lstg.AndroidRenderSprite then RenderTexture(target,'',a,b,e,d)
        else RenderTexture(target,'',a,b,d,d);RenderTexture(target,'',b,d,e,e)end
    end end
end
return M
