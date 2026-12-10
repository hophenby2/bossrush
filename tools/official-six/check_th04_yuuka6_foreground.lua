local Y=dofile('mod/GAME/original/pc98/th04_yuuka6.lua')
local F=dofile('mod/GAME/original/pc98/th04_yuuka6_foreground.lua')
local L=dofile('mod/GAME/original/pc98/th04_lasers.lua')
local E=dofile('mod/GAME/original/pc98/th04_yuuka6_entities.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local Q=dofile('tools/official-six/check_th04_yuuka6_wire.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=n end;for i=1,10 do t[i]=assert(tonumber(t[i]))end
    local m,f,lasers,entities=Y.new(1),F.new(),L.new(),E.new();Q.read_state(m,Q.reader(t[11]));local s=m.boss;local p=Q.reader(t[12]);for i=0,15 do s.additional[i]=p:byte()end
    m.mirror_damage,s.big_frame,s.palette_tone,s.palette_changed=t[8]%256,V.wrap(t[3]),V.wrap(t[4]),t[5]%256
    p=Q.reader(t[13]);for _,e in ipairs({s.small[0],s.small[1],s.big})do
        e.alive,e.age=p:byte(),p:byte();for _,k in ipairs({'x','y','rx','ry','dx','dy'})do e[k]=p:signed()end
        local unused=p:byte();e.unused=unused<128 and unused or unused-256;e.angle_offset=p:byte()
    end
    p=Q.reader(t[14]);lasers.scratch,lasers.beams[0],lasers.beams[1]=Q.beam(p),Q.beam(p),Q.beam(p);lasers.player_hit=t[9]%256
    p=Q.reader(t[15]);for i=0,31 do entities.slots[i]=Q.entity(p)end;f.body_flash,f.mirror_flash=t[6]%256,t[7]%256
    local damage,mirror=s.damage,m.mirror_damage
    for frame=0,t[1]-1 do
        if t[10]~=0 then s.damage,m.mirror_damage=damage,mirror end;F.prepare_render(f,m,(t[2]+frame)%65536,lasers,entities)
        local additional=W.writer();for i=0,15 do additional:byte(s.additional[i])end
        local out={Q.state(m),W.hex(additional),W.explosions(s),Q.lasers(lasers),Q.entities(entities),f.body_flash,f.mirror_flash,m.mirror_damage,s.big_frame,s.palette_tone,s.palette_changed,lasers.player_hit,#f.draws}
        for _,d in ipairs(f.draws)do for _,k in ipairs({'kind','x','y','value','color','end_x','end_y','mode'})do out[#out+1]=d[k]end end
        for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;print(table.concat(out,' '))
    end
end
