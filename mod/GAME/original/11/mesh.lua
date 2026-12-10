-- TH11 StageMesh.cpp/StageUpdate.cpp；网格保持原作640x480屏幕坐标和浮点截断点。
local V=dofile('mod/GAME/original/modern_vm.lua')
local bit=require('bit')
local f=V.f32
local M={}
function M.reset(m,x,y,width,height)
    local px,origin=f(x+224),f(y+16);local py=origin
    local dx,dy=f(width/(m.rows-1)),f(height/(m.columns-1));m.vertices={};m.positions={}
    for row=0,m.rows-1 do
        for column=0,m.columns-1 do
            m.positions[#m.positions+1]={px,py,0}
            m.vertices[#m.vertices+1]={px,py,0,math.max(0,f(px/640)),math.max(0,f(py/480)),0xffffffff}
            py=f(py+dy)
        end
        py=origin;px=f(px+dx)
    end
end
function M.new(rows,columns,alternate,random)
    assert(rows>=2 and columns>=2,'TH11网格至少有两行两列')
    local m={rows=rows,columns=columns,vms={}}
    for i=1,rows-1 do m.vms[i]=OriginalANM.new(11,'text',alternate and 82 or 81,nil,nil,random)end
    return m
end
local function sine(x)return f(math.sin(x))end
function M.stage(m,random32)
    local xphase,yphase=m.phase_x,m.phase_y
    if m.mode==1 then
        M.reset(m,-192,0,384,448)
        for row=0,m.rows-1 do
            local oy=f(sine(yphase)*12)
            for column=0,m.columns-1 do
                local v=m.vertices[row*m.columns+column+1];v[6]=0xc0ffffff
                if row~=0 and column~=0 and row~=m.rows-1 and column~=m.columns-1 then
                    v[1],v[2]=f(v[1]+f(sine(xphase)*12)),f(v[2]+oy)
                end
                xphase=V.normalize(f(xphase+f(.6981317400932312)))
            end
            yphase=V.normalize(f(yphase-f(1.2566370964050293)))
        end
        m.phase_x=V.normalize(f(m.phase_x+f(.04908738657832146)))
        m.phase_y=V.normalize(f(m.phase_y+f(.039269909262657166)))
    elseif m.mode==2 then
        local radius=m.radius
        if radius>m.minimum then m.radius=f(radius-2)end
        M.reset(m,-radius,f(224-radius),f(radius*2),f(radius*2))
        for _,v in ipairs(m.vertices)do
            local dx,dy=f(v[1]-224),f(v[2]-240);local squared=f(dx*dx+dy*dy);local remaining=f(radius*radius-squared)
            if remaining>=0 then
                local factor=f(remaining/(radius*radius));local magnitude=f(factor*32);local length=f(math.sqrt(squared))
                -- D3DXVec3Normalize对零向量写零。
                if length~=0 then dx,dy=f(dx/length),f(dy/length)else dx,dy=0,0 end
                dx,dy=f(dx*magnitude),f(dy*magnitude)
                dx=f(sine(xphase)*factor*8+dx);dy=f(sine(yphase)*factor*8+dy)
                v[1],v[2],v[6]=f(v[1]+dx),f(v[2]+dy),0x60ffffff
            else v[6]=0x00ffffff end
            xphase=V.normalize(f(xphase+f(1.5707963705062866)))
            yphase=V.normalize(f(yphase-f(.6981317400932312)))
        end
        m.phase_x=V.normalize(f(m.phase_x+f(.04908738657832146)))
        local random=f(assert(random32)()/4294967296)
        local delta=f(random*f(math.pi)/40+f(.039269909262657166))
        m.phase_y=V.normalize(f(m.phase_y+delta))
    end
end
function M.step_vms(m,scale)for _,v in ipairs(m.vms or {})do OriginalANM.step(v,scale or 1)end end
-- SecondaryActorUpdate：圆形场的颜色、径向推移与两组波纹使用更新前半径。
function M.actor(m,a,spell_phase)
    local radius=a.mesh_progress;local px,py=a.mesh_phase_x,a.mesh_phase_y
    if a.mesh_limit>a.mesh_progress then a.mesh_progress=f(a.mesh_progress+2)end
    local alpha=a.mesh_progress<32 and 0 or a.mesh_progress<64 and math.floor((a.mesh_progress-32)*255/32)%256 or 255
    local extent=f(radius*2+40);local p=a.world.position
    M.reset(m,f(p[1]-radius-20),f(p[2]-radius-20),extent,extent)
    local cx,cy=f(p[1]+224),f(p[2]+16);local squared_radius=radius*radius
    local memory=spell_phase==0xad
    for index,v in ipairs(m.vertices)do
        local point=m.positions[index];local dx,dy=f(point[1]-cx),f(point[2]-cy)
        local distance=f(dx*dx+dy*dy);local remaining=f(squared_radius-distance)
        if remaining>=0 then
            local factor=f(remaining/squared_radius);local color=a.mesh_color
            local b,g,r=bit.band(color,255),bit.band(bit.rshift(color,8),255),bit.band(bit.rshift(color,16),255)
            b=math.floor(255-(255-b)*factor)%256;g=math.floor(255-(255-g)*factor)%256;r=math.floor(255-factor*(255-r))%256
            local opacity=memory and math.floor(alpha*factor)%256 or 255
            v[6]=bit.bor(b,bit.lshift(g,8),bit.lshift(r,16),bit.lshift(opacity,24))
            local magnitude=f(factor*(memory and 4 or 32));local length=f(math.sqrt(distance))
            if length~=0 then dx,dy=f(dx/length),f(dy/length)else dx,dy=0,0 end
            dx,dy=f(dx*magnitude),f(dy*magnitude)
            local amplitude=memory and 1 or 8
            dx=f(sine(px)*factor*amplitude+dx);dy=f(sine(py)*factor*amplitude+dy)
            v[1],v[2]=f(v[1]+dx),f(v[2]+dy)
        else v[6]=0x00ffffff end
        px=V.normalize(f(px+f(.09817477315664291)));py=V.normalize(f(py-f(.04908738657832146)))
    end
    a.mesh_phase_x=V.normalize(f(a.mesh_phase_x+f(.19634954631328583)))
    a.mesh_phase_y=V.normalize(f(a.mesh_phase_y+f(.09817477315664291)))
end
-- target是已捕获的实际引擎纹理；像素UV从真实视口换算，支持Mac超宽屏与竖屏。
function M.draw(m,target)
    local function vertex(i)
        local v=m.vertices[i];local u,w=WorldToScreen(v[4]*640-224,240-v[5]*480)
        return {v[1]-224,240-v[2],0,u,w,Color(v[6])}
    end
    for row=0,m.rows-2 do for col=0,m.columns-2 do
        local i=row*m.columns+col+1
        RenderTexture(target,'',vertex(i),vertex(i+m.columns),vertex(i+m.columns+1),vertex(i+1))
    end end
end
return M
