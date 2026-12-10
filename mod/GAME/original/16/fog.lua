-- TH16 Fog：屏幕采样的主VM和十六条带；真正的捕获绘制由引擎宿主提供。
local bit=require('bit')
local Anm=dofile('mod/GAME/original/16/anm_manager.lua')
local Mesh=dofile('mod/GAME/original/16/mesh.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local F={}
function F.attach(mesh,animations,draw)
    assert(not mesh.main_vm,'TH16网格动画重复挂接');mesh.animations,mesh.draw=assert(animations),assert(draw)
    local main=Anm.create(animations,'text',59,nil,0,34,false)
    main.flags_lo=bit.band(main.flags_lo,bit.bnot(bit.lshift(31,25)));main.on_draw=4;main.fog=mesh;mesh.main_vm=main
    mesh.strip_vms={}
    for i=1,mesh.rows-1 do
        local v=Anm.create(animations,'text',59,nil,0,34,false)
        v.flags_lo=bit.bor(bit.band(v.flags_lo,bit.bnot(bit.lshift(0x13,25)+bit.lshift(15,5))),bit.lshift(12,25))
        v.flags_hi=bit.band(v.flags_hi,bit.bnot(0xc0000))
        v.vars[10000]=mesh.columns;v.fog_strip=mesh;v.extra_vertices={};mesh.strip_vms[i]=v
    end
end
function F.publish(mesh)
    local strips=Mesh.strips(mesh)
    for i,v in ipairs(mesh.strip_vms)do v.extra_vertices=strips[i]end
end
function F.release(mesh)
    if mesh.main_vm then Anm.delete_tree(mesh.main_vm);mesh.main_vm=nil end
    for _,v in ipairs(mesh.strip_vms or{})do Anm.delete_tree(v)end;mesh.strip_vms={}
end
function F.draw_main(v)
    local mesh=assert(v.fog);if not mesh.vertices[1]then return end
    F.publish(mesh);assert(mesh.draw)(mesh)
end
function F.set_enemy(a,radius,color,host)
    F.clear_enemy(a);a.fog={radius=f(radius),current_radius=16,color=color,wave_angle_x=0,wave_angle_y=0}
    if radius>0 then
        local m=Mesh.new(17,17,assert(host.mesh_context));a.fog.mesh=m
        assert(host.mesh_create,'TH16敌机扭曲创建服务未接入')(m)
    end
end
function F.clear_enemy(a)
    if a.fog and a.fog.mesh then F.release(a.fog.mesh)end;a.fog=nil
end
return F
