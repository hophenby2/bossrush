-- TH12 StageSceneMesh/StageSceneUpdate；位置、UV和球面变形与TH11的已核对数学相同，波纹带独立。
local Shared=dofile('mod/GAME/original/11/mesh.lua')
local V=dofile('mod/GAME/original/modern_vm.lua')
local f=V.f32
local M={reset=Shared.reset,draw=Shared.draw}
function M.actor(m,a,spell_phase)return Shared.actor(m,a,spell_phase==111 and 0xad or-1)end
function M.new(rows,columns,alternate,host)
    assert(rows>=2 and columns>=2,'TH12网格至少需要两行两列')
    local m={rows=rows,columns=columns,vms={},host=assert(host)}
    for i=1,rows-1 do m.vms[i]=OriginalANM.new(12,'text',alternate and 82 or 81,nil,nil,host.random,nil,host.animation_context)end
    return m
end
function M.stage(m,random32,distorted)
    if m.mode~=1 then return Shared.stage(m,random32)end
    if distorted then return end
    M.reset(m,-192,0,384,128);local px,py=m.phase_x,m.phase_y
    for row=0,m.rows-1 do
        local sy=f(math.sin(py))
        for column=0,m.columns-1 do
            local v=m.vertices[row*m.columns+column+1];v[6]=0xc0ffffff
            local amplitude=f(24-column*24/(m.columns-1));local dx,dy=f(amplitude*f(math.sin(px))),f(amplitude*sy)
            if row~=0 and column~=0 and row~=m.rows-1 and column~=m.columns-1 then v[1],v[2]=f(v[1]+dx),f(v[2]+dy)end
            px=V.normalize(f(px+f(.6684240102767944)))
        end
        py=V.normalize(f(py-f(1.4959965944290161)))
    end
    m.phase_x=V.normalize(f(m.phase_x+f(.04908738657832146)));m.phase_y=V.normalize(f(m.phase_y+f(.039269909262657166)))
end
function M.update_animations(m,scale)
    for _,vm in ipairs(m.vms)do if not(vm.native_context and vm.native_context.register)then OriginalANM.step(vm,scale)end end
end
function M.release(m)
    for _,vm in ipairs(m.vms)do assert(m.host.release_animation,'TH12网格动画回收未接入')(vm)end
end
return M
