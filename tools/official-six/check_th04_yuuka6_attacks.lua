local Y=dofile('mod/GAME/original/pc98/th04_yuuka6.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local B=dofile('mod/GAME/original/pc98/th04_bullets.lua')
local F=dofile('mod/GAME/original/pc98/th04_effects.lua')
local L=dofile('mod/GAME/original/pc98/th04_lasers.lua')
local E=dofile('mod/GAME/original/pc98/th04_yuuka6_entities.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local Q=dofile('tools/official-six/check_th04_yuuka6_wire.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=n end;for i=2,13 do t[i]=assert(tonumber(t[i]))end
    local m,b,g,lasers,entities=Y.new(1),B.new(),F.gather.new(),L.new(),E.new();Q.read_state(m,Q.reader(t[14]));m.boss.circle_color=13
    local p=Q.reader(t[15]);for i=0,15 do m.boss.additional[i]=p:byte()end
    b.scratch,b.clear_time,b.zap_frame=Q.bullet(Q.reader(t[16])),t[10],t[11]
    for i=0,439 do b.entities[i].flag=(t[7]==1 or(t[7]==2 and i%2==1))and 1 or 0 end
    g.scratch=Q.shape(Q.reader(t[17]));p=Q.reader(t[18]);for i=0,15 do g.entities[i]=Q.gather(p)end
    p=Q.reader(t[19]);lasers.scratch,lasers.beams[0],lasers.beams[1]=Q.beam(p),Q.beam(p),Q.beam(p);lasers.player_hit=t[9]
    p=Q.reader(t[20]);for i=0,31 do entities.slots[i]=Q.entity(p)end
    local bytes={};for i=0,255 do bytes[i+1]=((255-i)*73+19)%256 end;local random=V.random(bytes);for i=1,t[8]do random:next16()end
    local c={frame=t[6],bullets={rank=t[4],performance=t[5],player_x=t[12],player_y=t[13]}}
    for step=1,t[2]do
        local events={};local function sink(...)events[#events+1]={...}end;c.bullets.frame_mod2=c.frame%2
        if t[1]=='G'then Y.gathering(m,t[3],g,b.scratch,sink)else Y.attack(m,t[3],c,b,g,lasers,entities,random,sink)end
        local additional=W.writer();for i=0,15 do additional:byte(m.boss.additional[i])end
        local out={Q.state(m),W.hex(additional),m.boss.circle_color,lasers.player_hit,random.cursor,b.clear_time,b.zap_frame,b.special_parameter,b.special_angle,W.bullet(b.scratch),W.bullets(b),W.shape(g.scratch),W.gathers(g),Q.lasers(lasers),Q.entities(entities)}
        W.print(out,events);if t[1]=='L'then m.boss.phase_frame=V.wrap(m.boss.phase_frame+1)end;c.frame=(c.frame+1)%65536
    end
end
