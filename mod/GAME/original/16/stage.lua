-- TH16 Stage：对象VM先更新，再运行STD，随后叠层VM和扭曲网格。
local bit=require('bit')
local Script=dofile('mod/GAME/original/16/stage_script.lua')
local VM=dofile('mod/GAME/original/16/anm_vm.lua')
local Anm=dofile('mod/GAME/original/16/anm_manager.lua')
local Mesh=dofile('mod/GAME/original/16/mesh.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local B={signal=Script.signal}
local function facing(s)
    return{(s.outer.mesh_context.normalize or Mesh.normalize)(f(s.direction[1]+s.rocking_2[1]),f(s.direction[2]+s.rocking_2[2]),f(s.direction[3]+s.rocking_2[3]))}
end
local function publish(s,normalized)
    s.camera_position={};for i=1,3 do s.camera_position[i]=f(s.position[i]+s.rocking_1[i])end
    s.camera_facing=normalized
end
function B.camera_variable(s,id)
    assert(id>=10016 and id<=10021,'TH16相机动画变量越界')
    return id<=10018 and s.camera_position[id-10015]or s.camera_facing[id-10018]
end
function B.new(file,host)
    local data=dofile('mod/GAME/original/16/std/'..file..'.lua');local manager=assert(host.animations);local s
    Anm.load(manager,data.archive)
    local function new_vm(id,old)
        local v=Anm.copy_into(manager,data.archive,id,old);VM.run(v,assert(host.scale)(),false);return v
    end
    s=Script.state(data,{new_vm=function(_,id,old)return new_vm(id,old)end,
        mesh_create=function(mesh)
            if s.active_mesh then assert(host.release_mesh,'TH16场景网格回收未接入')(s.active_mesh)end
            mesh.context=assert(host.mesh_context,'TH16场景网格坐标未接入');s.active_mesh=mesh
            assert(host.mesh_create,'TH16场景网格动画未接入')(mesh)
        end,
        interrupt_all=function(event)B.interrupt(s,event)end})
    s.outer,s.models,s.frames=host,{},0;publish(s,facing(s))
    for _,object in ipairs(data.objects)do
        local row={source=object,vms={},running=true,drawn=false}
        for _,quad in ipairs(object.quads)do row.vms[#row.vms+1]=new_vm(quad[1])end
        s.models[#s.models+1]=row
    end
    return s
end
function B.interrupt(s,event)
    local scale=assert(s.outer.scale)()
    for _,object in ipairs(s.models)do for _,v in ipairs(object.vms)do VM.signal(v,event);VM.run(v,scale,false)end end
    for _,v in ipairs(s.overlays)do if v.data then VM.signal(v,event);VM.run(v,scale,false)end end
end
function B.update(s)
    local scale=assert(s.outer.scale)();s.position_delta={0,0,0}
    local normalized=facing(s)
    for _,object in ipairs(s.models)do
        if object.running then
            local running=0
            for _,v in ipairs(object.vms)do VM.run(v,scale,false);if v.pc>=1 then running=running+1 end end
            if running==0 then object.running=false end
        end
    end
    Script.script(s,scale)
    publish(s,normalized)
    for _,v in ipairs(s.overlays)do if v.data then VM.run(v,scale,false)end end
    Mesh.stage(s,scale,assert(s.outer.unsafe_random),assert(s.outer.spell_active)());s.frames=s.frames+1
end
function B.draw(s)
    assert(s.outer.draw_stage,'TH16场景三维绘制未接入')(s)
end
function B.stop(s)
    for _,object in ipairs(s.models)do for _,v in ipairs(object.vms)do for _,child in ipairs(v.children)do Anm.delete_tree(child)end;v.pc=-1;v.flags_lo=bit.band(v.flags_lo,bit.bnot(1))end end
    for _,v in ipairs(s.overlays)do if v.data then for _,child in ipairs(v.children)do Anm.delete_tree(child)end;v.pc=-1;v.flags_lo=bit.band(v.flags_lo,bit.bnot(1))end end
    if s.active_mesh then assert(s.outer.release_mesh)(s.active_mesh);s.active_mesh=nil end
end
return B
