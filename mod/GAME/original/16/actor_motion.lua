-- TH16 EnemyData::step_interpolators(41BB50)与update_final_pos(41C1F0)。
local ffi=require('ffi')
local bit=require('bit')
local V=dofile('mod/GAME/original/modern_vm.lua')
local P=dofile('mod/GAME/original/16/position.lua')
local I=dofile('mod/GAME/original/16/interpolation.lua')
local f=V.f32
local M={}
function M.new()
    local a={prev_final_pos=P.new(),final_pos=P.new(),abs_pos=P.new(),rel_pos=P.new(),flags_low=0,
        final_sprite_size={0,0},move_limit_center={0,0},move_limit_size={0,0},anm_direction=0}
    for _,name in ipairs({'abs_angle_i','abs_speed_i','rel_angle_i','rel_speed_i'})do a[name]=I.new(1)end
    for _,name in ipairs({'abs_radial_dist_i','rel_radial_dist_i','abs_ellipse_i','rel_ellipse_i'})do a[name]=I.new(2)end
    a.abs_pos_i,a.rel_pos_i=I.new_strange(),I.new_strange()
    return a
end
function M.finalize(a,scale)
    local absolute,relative,final=a.abs_pos,a.rel_pos,a.final_pos
    for _,axis in ipairs({'x','y','z'})do final.velocity[axis]=f(f(absolute.pos[axis]+relative.pos[axis])-final.pos[axis])end
    P.step(final,scale)
    if bit.band(a.flags_low,0x20000)~=0 then
        for n,axis in ipairs({'x','y'})do
            local half=f(a.move_limit_size[n]*.5);local low,high=f(a.move_limit_center[n]-half),f(a.move_limit_center[n]+half)
            if low>final.pos[axis]then final.pos[axis]=low elseif final.pos[axis]>high then final.pos[axis]=high end
        end
        for _,axis in ipairs({'x','y','z'})do absolute.pos[axis]=f(final.pos[axis]-relative.pos[axis])end
    end
end
function M.step(a,scale,host)
    scale=f(scale);ffi.copy(a.prev_final_pos,a.final_pos,ffi.sizeof(P.Type))
    for _,prefix in ipairs({'abs','rel'})do
        local p=a[prefix..'_pos'];local angle,speed=a[prefix..'_angle_i'],a[prefix..'_speed_i']
        local mode=bit.band(p.flags,15)
        if angle.duration~=0 and mode~=2 and mode~=3 then p.angle=V.normalize(V.normalize(I.step(angle,scale)[1]))end
        if speed.duration~=0 then p.speed=I.step(speed,scale)[1]end
    end
    for _,prefix in ipairs({'abs','rel'})do
        local radial=a[prefix..'_radial_dist_i']
        if radial.duration~=0 then
            local value=I.step(radial,scale);a[prefix..'_pos'].radial.distance,a[prefix..'_pos'].radial.speed=value[1],value[2]
        end
    end
    for _,prefix in ipairs({'abs','rel'})do
        local p,curve=a[prefix..'_pos'],a[prefix..'_pos_i']
        if curve.duration~=0 then
            local value=I.step_strange(curve,scale)
            p.velocity.x,p.velocity.y,p.velocity.z=f(value[1]-p.pos.x),f(value[2]-p.pos.y),f(value[3]-p.pos.z)
        else P.secondary(p,scale)end
    end
    P.step(a.abs_pos,scale)
    if bit.band(a.flags_low,0x4000000)~=0 then
        local delta=assert(host.camera_delta,'TH16相机位移服务未提供')()
        for n,axis in ipairs({'x','y','z'})do a.rel_pos.pos[axis]=f(a.rel_pos.pos[axis]+delta[n])end
    end
    P.step(a.rel_pos,scale);M.finalize(a,scale)
    if bit.band(a.flags_low,0x100000)~=0 then
        local vx=a.final_pos.velocity.x;local dir=vx< -f(.03)and -1 or vx>f(.03)and 1 or 0
        if a.anm_direction~=dir then
            local offset=0
            if a.anm_direction==-1 then offset=dir~=0 and 2 or 3
            elseif a.anm_direction==0 then offset=dir~=-1 and 2 or 1
            elseif a.anm_direction==1 then offset=dir==0 and 4 or 1 end
            assert(host.direction,'TH16方向动画服务未提供')(a,dir,offset);a.anm_direction=dir
        end
    end
    local vm=assert(host.main_vm,'TH16主动画查询服务未提供')(a)
    if vm then a.final_sprite_size[1]=math.abs(f(vm.scale[2]*vm.size[2]));a.final_sprite_size[2]=math.abs(f(vm.scale[1]*vm.size[1]))end
    local x,y=a.final_pos.pos.x,a.final_pos.pos.y;local half=f(a.final_sprite_size[1]*.5)
    if -192>f(x+half)or f(x-half)>192 then
        if bit.band(a.flags_low,0x10000)~=0 and bit.band(a.flags_low,4)==0 then return -1 end
    else
        half=f(a.final_sprite_size[2]*.5)
        if 0>f(y+half)or f(y-half)>448 then
            if bit.band(a.flags_low,0x10000)~=0 and bit.band(a.flags_low,8)==0 then return -1 end
        else a.flags_low=bit.bor(a.flags_low,0x10000)end
    end
    return 0
end
return M
