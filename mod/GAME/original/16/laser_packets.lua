-- TH16四类激光的创建记录；保留18条变换及可移植的字符串引用。
local ffi,bit=require('ffi'),require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
-- typeof(record.ex)是数组引用，嵌入时会变成宿主指针；记录必须存放实际18×0x2c字节。
local Ex=ffi.typeof('struct {float r,s,m,n;int32_t a,b,c,d;uint32_t type;int32_t slot;uint32_t string_id;}[18]')
-- 原EXE的kind=2为曲线、3为光束；固定上游Laser.h的这两个枚举值相反。
local P={}
P.types={
    [0]=ffi.typeof([[struct {struct{float x,y,z;}start_pos;float ang_aim,laser_new_arg_2,laser_new_arg_1,laser_new_arg_3,laser_new_arg_4,speed;
        int32_t bullet_type,bullet_color;float distance;int32_t start_transform;uint32_t flags;$ ex;int32_t shot_sfx,shot_transform_sfx;}]],Ex),
    [1]=ffi.typeof([[struct {struct{float x,y,z;}start_pos,velocity;float ang_aim,laser_st_rotation,laser_new_arg_2,laser_new_arg_1,laser_new_arg_4,speed;
        int32_t start_time,expand_time,duration,shrink_time,shot_sfx,shot_transform_sfx,laser_st_on_arg_1;float distance;
        int32_t initial_ex_index,type,color;uint32_t flags;$ ex;}]],Ex),
    [3]=ffi.typeof([[struct {struct{float x,y,z;}start_pos;uint8_t unused_c[12];float ang_aim;uint8_t unused_1c[4];float length,laser_new_arg_4;
        int32_t id,color;float distance;int32_t timing;uint32_t flags;$ ex;}]],Ex),
    [2]=ffi.typeof([[struct {struct{float x,y,z;}start_pos;float ang_aim,laser_new_arg_4,speed;int32_t type,color,segment_count;float distance;
        uint32_t creation_flags;$ ex;int32_t shot_sfx,shot_transform_sfx,initial_ex_index;uint32_t source_nodes;float source_time;}]],Ex),
}
for kind,size in pairs({[0]=0x358,[1]=0x378,[2]=0x358,[3]=0x354})do assert(ffi.sizeof(P.types[kind])==size,'TH16激光创建布局不符')end
function P.from_enemy(a,slot,kind,id)
    assert(slot>=0 and slot<16 and slot==math.floor(slot),'TH16激光发射槽越界')
    local p=ffi.new(assert(P.types[kind]));local g=a.guns;local r,o,origin=g.records[slot],g.offsets[slot],g.origins[slot]
    local pos=origin.z>V.f32(.9)and origin or a.final_pos.pos
    p.start_pos.x,p.start_pos.y=V.f32(pos.x+o.x),V.f32(pos.y+o.y)
    p.start_pos.z=origin.z>V.f32(.9)and 0 or V.f32(pos.z+o.z)
    ffi.copy(p.ex,r.ex,18*0x2c);p.ang_aim=V.normalize(tonumber(r.ang_aim));p.laser_new_arg_4=r.laser_new_arg_4;p.distance=r.distance
    if kind==0 then
        p.bullet_type,p.bullet_color,p.flags=r.type,r.color,bit.bor(r.flags,1);p.speed=r.spd1
        p.laser_new_arg_1,p.laser_new_arg_2,p.laser_new_arg_3=r.pos.x,r.pos.y,r.pos.z;p.shot_sfx,p.shot_transform_sfx=r.shot_sfx,r.shot_transform_sfx
    elseif kind==1 then
        p.type,p.color,p.flags=r.type,r.color,bit.bor(r.flags,2);p.speed=r.spd1
        p.laser_new_arg_1,p.laser_new_arg_2=r.pos.x,r.pos.y;p.shot_sfx,p.shot_transform_sfx=r.shot_sfx,r.shot_transform_sfx
        local t=r.laser_timing;p.start_time,p.expand_time,p.duration,p.shrink_time=t.start_time,t.expand_time,t.duration,t.shrink_time
        p.laser_st_on_arg_1=assert(id)
    elseif kind==3 then p.color,p.length,p.timing,p.id=r.color,r.pos.z,r.laser_timing.start_time,assert(id)
    else
        p.type,p.color,p.segment_count,p.creation_flags,p.speed=r.type,r.color,r.laser_timing.start_time,1,r.spd1
        p.shot_sfx,p.shot_transform_sfx=r.shot_sfx,r.shot_transform_sfx
    end
    local strings={};for key,value in pairs(g.strings[slot])do strings[key]=value end
    return p,strings
end
function P.from_transform(kind,r)
    assert(kind==0 or kind==1,'TH16子弹派生激光类型越界');local p=ffi.new(P.types[kind])
    p.start_pos.x,p.start_pos.y,p.start_pos.z=r.position[1],r.position[2],r.position[3]
    p.ang_aim,p.speed,p.laser_new_arg_1,p.laser_new_arg_2,p.laser_new_arg_4,p.distance,p.flags=r.angle,r.speed,r.arg1,r.arg2,r.arg4,r.distance,r.flags
    p.shot_sfx,p.shot_transform_sfx=r.shot_sound,r.transform_sound;ffi.copy(p.ex,r.record.ex,18*0x2c)
    if kind==0 then p.bullet_type,p.bullet_color,p.laser_new_arg_3,p.start_transform=r.kind,r.color,r.arg3,r.first
    else p.type,p.color,p.initial_ex_index=r.kind,r.color,r.first;p.start_time,p.expand_time,p.duration,p.shrink_time=r.start_time,r.expand_time,r.duration,r.shrink_time end
    return p,r.strings
end
function P.command(a,v,row,world,host)
    local op=row.op
    if op>=704 and op<=710 or op==714 then
        local function I(n)return V.argument(v,row.args[n],'i',n)end
        local function F(n)return V.argument(v,row.args[n],'f',n)end
        local find=assert(host.laser_find,'TH16激光查询宿主未接入')
        local l=find(I(1))
        if op==710 then
            local budget=0
            while l do assert(l.methods.cancel)(l,0,0);l.id=0;l=find(I(1));budget=budget+1;assert(budget<=512,'TH16按ID消除激光未收敛')end
        elseif op==704 or op==705 then
            -- 原作即使ID不存在也读取两个浮点参数。
            local x,y=F(2),F(3)
            if l then
                if op==704 then l.position={x=x,y=y,z=0}
                else local raw=ffi.cast('float*',ffi.cast('uint8_t*',l.inner)+0xc);raw[0],raw[1],raw[2]=x,y,0 end
            end
        elseif l then
            if op==706 then l.length=F(2)elseif op==707 then l.width=F(2)elseif op==708 then l.angle=F(2)
            elseif op==709 then ffi.cast('float*',ffi.cast('uint8_t*',l.inner)+0x1c)[0]=F(2)
            elseif op==714 and l.kind~=1 then local value=I(2);if l.methods.set_beam_flag then l.methods.set_beam_flag(l,value)end end
        end
        return true
    end
    local kind=({[702]=0,[703]=1,[713]=3,[711]=2})[op];if not kind then return false end
    local slot=V.argument(v,row.args[1],'i',1)
    local id=(kind==1 or kind==3)and V.argument(v,row.args[2],'i',2)or nil
    local packet,strings=P.from_enemy(a,slot,kind,id)
    assert(host.laser_spawn,'TH16激光分配宿主未接入')(kind,packet,strings);return true
end
return P
