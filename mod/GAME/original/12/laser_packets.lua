-- TH12 SecondaryActorInstructions 602/603/611的三种原始发射包。
-- 600写入的position同时保存激光长度参数，计算出生坐标不能覆盖该存储。
local ffi,bit=require('ffi'),require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local G=dofile('mod/GAME/original/12/emitters.lua')
local P={}
P.Line=ffi.typeof([[struct{float position[3],angle,limit,length,end_distance,width,speed;int16_t descriptor,variant;float offset_radius;uint32_t flags;uint8_t controls[432];int32_t sound,followup_sound;}]])
P.Infinite=ffi.typeof([[struct{float position[3],velocity[3],angle,angular_velocity,limit,length,width,speed;int32_t delay,grow,active,fade,sound,followup_sound,id;float offset_radius;int16_t descriptor,variant;uint32_t flags;uint8_t controls[432];}]])
P.Curve=ffi.typeof([[struct{float position[3],angle,width,speed;int16_t descriptor,variant;int32_t nodes;float offset_radius;uint32_t flags;uint8_t controls[432];int32_t sound,followup_sound;}]])
assert(ffi.sizeof(P.Line)==0x1e8 and ffi.sizeof(P.Infinite)==0x208 and ffi.sizeof(P.Curve)==0x1e0)
function P.build(g,v,row)
    local kind=row.op==602 and 0 or row.op==603 and 1 or row.op==611 and 2
    if not kind then return end
    local index=V.argument(v,row.args[1],'i',1);assert(index>=0 and index<8 and index==math.floor(index),'TH12激光发射槽越界')
    local r=g.records[index];local packet=ffi.new(kind==0 and P.Line or kind==1 and P.Infinite or P.Curve)
    ffi.copy(packet.controls,r.controls,432)
    packet.position[0],packet.position[1],packet.position[2]=G.origin(g,index)
    packet.descriptor,packet.variant,packet.angle,packet.speed,packet.sound,packet.followup_sound,packet.offset_radius=r.descriptor,r.variant,V.normalize(r.angle),r.speed,r.sound,r.followupSound,r.offsetRadius
    if kind==0 then packet.flags=1;packet.length,packet.limit,packet.end_distance,packet.width=r.position.x,r.position.y,r.position.z,r.value1d4
    elseif kind==1 then
        packet.delay,packet.grow,packet.active,packet.fade=r.value1e4,r.value1e8,r.value1ec,r.value1f0
        packet.length,packet.limit,packet.width=r.position.x,r.position.y,r.value1d4
        packet.flags=bit.bor(r.value1f4,2);packet.id=V.argument(v,row.args[2],'i',2)
    else packet.flags=1;packet.nodes,packet.width=r.value1e4,r.value1d4 end
    return packet,kind
end
return P
