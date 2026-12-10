-- Stage::draw_layer：保留STD层、实例顺序、16点裁剪及共享嵌入VM的变换。
local bit=require('bit')
local Camera=dofile('mod/GAME/original/16/camera.lua')
local Sprite=dofile('mod/GAME/original/16/anm_sprite.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local R={}
function R.layer(s,layer,context)
    context.camera=Camera.from_stage(s,assert(context.stage_viewport));context.sky=s.sky
    for index,v in ipairs(s.overlays)do
        if v.data and s.overlay_layers[index]==layer then context.fog_enabled=false;assert(Sprite.draw(v,context),'TH16 STD叠层绘制模式尚未接入')end
    end
    local stats={drawn=0,culled=0,quads=0}
    for index,instance in ipairs(s.data.instances)do
        local object=assert(s.models[instance[1]])
        if object.source.layer==layer then
            local src=object.source;local bounds=src.bounds;local position={instance[2],instance[3],instance[4]}
            if Camera.culled({center={unpack(bounds,1,3)},size={unpack(bounds,4,6)}},position,s.draw_distance_sq,context.camera,assert(context.arcade_origin))then
                stats.culled=stats.culled+1;s.instance_visible=s.instance_visible or{};s.instance_visible[index]=false
            else
                stats.drawn=stats.drawn+1;object.drawn=true;s.instance_visible=s.instance_visible or{};s.instance_visible[index]=true
                for q,quad in ipairs(src.quads)do
                    local v=object.vms[q];local mode=bit.band(bit.rshift(v.flags_lo,25),31)
                    if mode>=4 then
                        for n=1,3 do v.entity_pos[n]=f(quad[n+1]+position[n])end
                        for n=1,2 do if quad[n+4]~=0 then v.scale[n]=f(quad[n+4]/v.sprite_size[n]);v.flags_lo=bit.bor(v.flags_lo,8)end end
                    end
                    context.fog_enabled=mode==8 or mode==24
                    assert(Sprite.draw(v,context),'TH16 STD三维绘制模式尚未接入：'..mode)
                    stats.quads=stats.quads+1
                end
            end
        end
    end
    return stats
end
return R
