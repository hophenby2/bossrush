-- TH04 port64/yuuka6.cpp，N0zoM1z0 MIT：八种动画与六面移动，时钟由调用方推进。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local C=dofile('mod/GAME/original/pc98/th04_boss_common.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local L=dofile('mod/GAME/original/pc98/th04_lasers.lua')
local E=dofile('mod/GAME/original/pc98/th04_yuuka6_entities.lua')
local Y={}
local animations={
    {{{1,128},{7,130},{13,132},{19,134}},25,2},{{{1,134},{7,132},{13,130},{19,128}},25,1},
    {{{1,134},{7,136},{13,152},{19,138}},25,3},{{{1,134},{7,136},{13,150}},19,4},
    {{{1,150},{4,152},{7,154},{10,156},{13,158},{16,160},{19,162},{22,164},{25,166},{28,168},{31,170},{34,172},{37,134}},40,2},
    {{{1,174},{8,176},{15,178},{22,180},{29,0}},36,0},{{{1,180},{8,178},{15,176},{22,174},{29,128}},36,1},{{{1,128},{7,142},{13,144}},19,8}}
local fly_angles={{0x60,0x00,0x70,0xe0,0x80},{0x20,0x70,0x90,0xf0,0x10}}
function Y.new(rank,previous)
    assert(rank>=0 and rank<4,'幽香六面需要普通难度');local s=previous and C.copy(previous)or C.snapshot()
    s.phase,s.mode,s.patterns_or_bonus,s.phase_frame,s.damage,s.vx,s.vy=0,0,0,0,0,0,0;s.small[0].alive,s.small[1].alive,s.timed_out=0,0,1
    s.x,s.y,s.px,s.py,s.sprite,s.hitbox_x,s.hitbox_y=3072,1280,3072,1280,128,384,768
    s.additional[0],s.additional[1]=({48,64,80,96})[rank+1],({1,1,2,4})[rank+1]
    return{boss=s,sprite_flag=0,fly_path=0,aux_flag=0,unused_animation=0,animation_frame=0,mirror_x=0,mirror_y=0,mirror_state=0,mirror_damage=0,
        pattern_previous=0,midboss_frames_until=0,stage_vm_disabled=false,shot_x=0,shot_y=0,shot_rx=0,shot_ry=0}
end
function Y.animate(m,animation)
    local sequence=assert(animations[animation+1],'幽香六面动画未知')
    if animation==0 then m.sprite_flag=1 elseif animation==1 then m.sprite_flag=2 end
    m.animation_frame=V.wrap(m.animation_frame+1)
    for _,cel in ipairs(sequence[1])do if m.animation_frame==cel[1]then m.boss.sprite=cel[2]end end
    if m.animation_frame~=sequence[2]then return false end;m.animation_frame,m.sprite_flag=0,sequence[3];return true
end
function Y.move_towards(m,x,y)
    local s=m.boss
    if s.phase_frame<64 then if m.sprite_flag~=0 then Y.animate(m,5)end elseif m.sprite_flag==0 then Y.animate(m,6)end
    if s.phase_frame==64 then s.x,s.y=x,y;if m.mirror_state~=0 then m.mirror_state,m.mirror_x,m.mirror_y=2,V.wrap(6144-x),y end
    elseif s.phase_frame==128 then s.phase_frame,s.patterns_or_bonus=0,(s.patterns_or_bonus+1)%256;return true end;return false
end
function Y.phase2_fly(m)
    local s=m.boss;local node=s.patterns_or_bonus%6
    if node==5 then return Y.move_towards(m,3072,1280)end
    if s.phase_frame==1 then assert(m.fly_path<2,'幽香六面飞行路径未知');s.vx,s.vy=V.polar(fly_angles[m.fly_path+1][node+1],8)
    elseif s.phase_frame==112 then s.phase_frame,s.patterns_or_bonus=0,(s.patterns_or_bonus+1)%256;return true end
    s.x,s.y=V.wrap(s.x+s.vx),V.wrap(s.y+s.vy);return false
end
function Y.horizontal_wave(m)
    local s=m.boss;if s.phase_frame==1 then s.vx,s.angle=32,0 end;s.x=V.wrap(s.x+s.vx)
    if s.x<=768 or s.x>=5376 then s.vx=V.wrap(-s.vx)end;local _,dy=V.polar(s.angle,768);s.y,s.angle=V.wrap(1280+dy),(s.angle+2)%256
end
function Y.move_to_center(m)
    local s=m.boss;if m.sprite_flag==0 then Y.animate(m,6);return false end;m.aux_flag=0
    if s.x<3072 then s.x=V.wrap(s.x+16)elseif s.x>=3088 then s.x=V.wrap(s.x-16)else return true end;return false
end
dofile('mod/GAME/original/pc98/th04_yuuka6_attacks.lua')(Y,V,B,F,L,C,E)
dofile('mod/GAME/original/pc98/th04_yuuka6_core.lua')(Y,V,B,F,L,C,E)
return Y
