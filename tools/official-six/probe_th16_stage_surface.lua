-- 冻结场景的CPU投影采样输入；从工作目录加载实际打包的STD/ANM，不调用GPU。
local chapter,frames=assert(tonumber(arg[1])),assert(tonumber(arg[2]))
local A=dofile('mod/GAME/original/16/anm_manager.lua');local Stage=dofile('mod/GAME/original/16/stage.lua')
local Random=dofile('mod/GAME/original/16/random.lua');local Camera=dofile('mod/GAME/original/16/camera.lua')
local Geometry=dofile('mod/GAME/original/16/anm_3d.lua');local Matrix=dofile('mod/GAME/original/16/matrix.lua')
local Generated=dofile('mod/GAME/original/16/anm_generated.lua');local bit=require('bit')
local context={screen_scale=1,game_origin={320,16},hud_origin={320,16}};local scene
local host={safe_random=Random.new(12345),unsafe_random=Random.new(456),scale=function()return 1 end,camera_delta=function()return scene and scene.position_delta or{0,0,0}end,
    allocate_vertices=Generated.allocate,update_vertices=function(v)Generated.update(v,context)end}
local manager=A.new(host)
scene=Stage.new(string.format('st%02d',chapter),{animations=manager,scale=host.scale,unsafe_random=host.unsafe_random,spell_active=function()return false end,
    mesh_context={origin={320,16},width=640,height=480},mesh_create=function()end,release_mesh=function()end})
for _=1,frames do Stage.update(scene);A.update(manager,false,false);A.update(manager,true,false)end
local camera=Camera.from_stage(scene,{116,4,408,472,0,1});print('SKY',unpack(scene.sky))
for layer=0,11 do
    for _,instance in ipairs(scene.data.instances)do
        local object=scene.models[instance[1]];local bounds=object.source.bounds;local pos={instance[2],instance[3],instance[4]}
        if object.source.layer==layer and not Camera.culled({center={unpack(bounds,1,3)},size={unpack(bounds,4,6)}},pos,scene.draw_distance_sq,camera,{128,16})then
            for index,quad in ipairs(object.source.quads)do
                local v=object.vms[index]
                if bit.band(v.flags_lo,3)==3 then
                    assert(bit.band(bit.rshift(v.flags_lo,25),31)==8 and bit.band(bit.rshift(v.flags_lo,5),15)==0,'采样仅支持本作不透明黑色三维纹理的普通混合')
                    assert(bit.band(v.flags_lo,0x60000)==0 and v.color_1[4]==255,'采样需要原始不透明主色')
                    for axis=1,3 do v.entity_pos[axis]=quad[axis+1]+pos[axis]end
                    for axis=1,2 do if quad[axis+4]~=0 then v.scale[axis]=quad[axis+4]/v.sprite_size[axis]end end
                    local row={'QUAD',v.data.archive,v.data.sprites[v.sprite_id][1]}
                    for _,p in ipairs(Geometry.quad(v,context))do
                        local projected=Matrix.project(p,camera.viewport,camera.projection,camera.view,Matrix.identity())
                        for _,n in ipairs(projected)do row[#row+1]=string.format('%.17g',n)end
                        row[#row+1]=string.format('%.17g',Matrix.transform(p,camera.view)[3])
                    end
                    print(unpack(row))
                end
            end
        end
    end
end
for _,v in ipairs(scene.overlays)do assert(not v.data or bit.band(v.flags_lo,1)==0,'采样不包含STD叠层')end
assert(manager.owned==0,'采样不包含托管叠层')
