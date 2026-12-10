local Y=dofile('mod/GAME/original/pc98/th04_yuuka6.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local L=dofile('mod/GAME/original/pc98/th04_lasers.lua')
local E=dofile('mod/GAME/original/pc98/th04_yuuka6_entities.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local Q=dofile('tools/official-six/check_th04_yuuka6_wire.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=n end;for i=2,13 do t[i]=assert(tonumber(t[i]))end;for i=21,30 do t[i]=assert(tonumber(t[i]))end
    local m,b,g,lasers,entities,random,c=Q.fixture(t,Y,B,F,L,E);local s=m.boss;local sp=F.spark.new()
    m.mirror_damage,m.pattern_previous,m.stage_vm_disabled,m.midboss_frames_until=t[25]%256,t[24]%256,t[26]~=0,V.wrap(t[27]);m.shot_x,m.shot_y,m.shot_rx,m.shot_ry=111,222,333,444
    s.homing_x,s.homing_y,s.hitbox_x,s.hitbox_y,s.timed_out,s.palette_zero,s.tile_column,s.invincibility=111,222,384,768,t[29]%256,{17,29,41},7,77
    s.shake_x,s.shake_y,s.slowdown,s.point_times_two,s.score_delta,s.palette_tone=17,-19,3,1,t[28],V.wrap(t[30]);s.small[0].unused,s.small[1].unused,s.big.unused=-7,19,61
    c.power=t[21]%256;c.hit=function()return t[22]%65536 end;c.ordinary_hit=function()return t[23]%65536 end
    for step=1,t[2]do
        local events,returned={},false;local function sink(...)events[#events+1]={...}end;c.bullets.frame_mod2=c.frame%2
        if t[1]=='M'then returned=Y.mirror_hittest(m,c,sink)elseif t[1]=='N'then Y.phase_next(m,t[3],V.wrap(t[22]),b,sink)
        else Y.update(m,c,b,g,sp,lasers,entities,random,sink)end
        local out=Q.output(m,b,g,lasers,entities,random)
        for _,n in ipairs({m.mirror_damage,m.pattern_previous,m.stage_vm_disabled and 1 or 0,m.midboss_frames_until,s.timed_out,s.palette_changed,s.tile_column,s.invincibility,s.background,s.shake_x,s.shake_y,s.slowdown,s.bombing_disabled,s.point_times_two,s.big_frame,s.palette_tone,
            s.score_delta,s.homing_x,s.homing_y,m.shot_x,m.shot_y,m.shot_rx,m.shot_ry,s.palette_zero[1],s.palette_zero[2],s.palette_zero[3],W.explosions(s),W.sparks(sp),sp.ring_offset,returned and 1 or 0})do out[#out+1]=n end;W.print(out,events)
        if t[1]=='S'and s.phase==254 then break end;c.frame=(c.frame+1)%65536
    end
end
