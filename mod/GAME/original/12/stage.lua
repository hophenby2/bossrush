-- TH12的STD场景：对象动画先更新，再执行本作镜头脚本和场景网格。
local Script=dofile('mod/GAME/original/12/stage_script.lua')
local Mesh=dofile('mod/GAME/original/12/mesh.lua')
local B={signal=Script.signal,script=Script.script,state=Script.state}
local function copy(v)local out={};for i,n in ipairs(v)do out[i]=n end;return out end
function B.new(file,host)
    local data=dofile('mod/GAME/original/12/std/'..file..'.lua');local s
    local scriptHost={new_vm=function(id)return OriginalANM.new(12,data.archive,id,nil,nil,host.random,nil,host.animation_context)end,
        mesh_create=function(mesh)
            if s.active_mesh then Mesh.release(s.active_mesh)end
            local created=Mesh.new(mesh.rows,mesh.columns,false,assert(host.mesh_host,'TH12场景网格宿主未接入'))
            mesh.vms,mesh.host=created.vms,created.host;s.active_mesh=mesh
        end}
    s=Script.state(data,scriptHost);s.outer=assert(host);s.models,s.instances={},{}
    for _,model in ipairs(data.objects)do
        local row={source=model,vms={},radius=math.sqrt(model.bounds[4]^2+model.bounds[5]^2+model.bounds[6]^2)/2}
        for _,q in ipairs(model.quads)do row.vms[#row.vms+1]=scriptHost.new_vm(q.script or q[1])end
        s.models[#s.models+1]=row
    end
    for i,row in ipairs(data.instances)do local instance=copy(row);instance.source_order=i;s.instances[i]=instance end
    table.sort(s.instances,function(a,b)local x,y=s.models[a[1]].source.layer,s.models[b[1]].source.layer;return x==y and a.source_order<b.source_order or x<y end)
    return s
end
function B.update(s,scale)
    scale=scale or 1;s.update_offset={0,0,0}
    for _,row in ipairs(s.models)do for _,vm in ipairs(row.vms)do OriginalANM.step(vm,scale)end end
    Script.script(s,scale)
    for _,vm in pairs(s.overlays)do OriginalANM.step(vm,scale)end
    if s.mesh then Mesh.stage(s.mesh,assert(s.outer.random32),s.outer.distorted and s.outer.distorted());Mesh.update_animations(s.mesh,scale)end
end
function B.render(s)
    if not B.geometry then B.geometry=dofile('mod/sequence_background.lua')end
    if not s.mesh or not s.mesh.vertices then B.geometry.render(s);return end
    local target='original12_stage_capture';if not CheckRes('tex',target)then CreateRenderTarget(target)end
    PushRenderTarget(target);RenderClear(Color(0));B.geometry.render(s);PopRenderTarget();SetViewMode('world')
    local function vertex(x,y)local u,v=WorldToScreen(x,y);return{x,y,0,u,v,Color(0xffffffff)}end
    RenderTexture(target,'',vertex(-192,224),vertex(192,224),vertex(192,-224),vertex(-192,-224));Mesh.draw(s.mesh,target)
end
return B
