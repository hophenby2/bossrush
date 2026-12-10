local G=dofile('mod/GAME/original/pc98/th04_gengetsu.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local Q=dofile('tools/official-six/check_th04_yuuka6_wire.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local m=G.new();local s=m.boss;local c,b,g,sp,random,at=W.fixture(t,s);s.hitbox_x,s.hitbox_y=384,768
    m.wave_target,m.wave_amplitude,m.flash,m.bomb_invincibility,s.palette_tone=V.wrap(t[at]),t[at+1]%256,t[at+2]%256,t[at+3]%256,V.wrap(t[at+4])
    c.bombing=t[at+5]~=0;local selector=t[at+6];c.bullets.player_x,c.bullets.player_y=V.wrap(t[at+7]),V.wrap(t[at+8]);c.bullets.turbo=c.bullets.rank==4
    for i=0,15 do local q=m.columns[i];q.unused[0],q.unused[1]=(i*11+9)%256,(i*17+19)%256;q.x,q.y=V.wrap(-32000+i*113),V.wrap(32000-i*117)
        for j=0,19 do q.padding[j]=(i*19+j*7+3)%256 end
    end
    local function beam(marker)
        return{flag=0,unused_first=marker%256,x=3072,y=1024,unused_origin={[0]=marker%256,(marker+37)%256,(marker+74)%256,(marker+111)%256},phase_frame=19,line_frames=32,static_frames=144,outline=8,unused_color=(marker+17)%256,maximum_radius=160,radius=1,radius_speed=6}
    end
    local lasers=m.lasers;lasers.scratch=beam(201);local q=lasers.scratch;q.flag,q.x,q.y,q.phase_frame,q.static_frames,q.maximum_radius,q.radius_speed=1,2048,1024,0,48,64,1
    lasers.beams[0],lasers.beams[1]=beam(19),beam(71)
    if t[at+9]==1 then for i=0,1 do lasers.beams[i].flag=1 end elseif t[at+9]==2 then q=lasers.beams[0];q.flag,q.phase_frame,q.radius=3,31,16 end
    if t[1]=='D'then s.small[0].alive,s.small[1].alive=17,31 end
    for step=1,t[2]do
        local events,returned={},0;local function sink(...)events[#events+1]={...}end;c.bullets.frame_mod2=c.frame%2
        if t[1]=='D'then s.palette_tone,s.palette_changed=60,1;m=G.prepare_after_dialog(m);s,lasers=m.boss,m.lasers
        elseif t[1]=='G'then G.gather_intro(m,b,g,sink)
        elseif t[1]=='W'then returned=G.wave_step(m)and 1 or 0
        elseif t[1]=='B'then returned=G.wave_bounce(m)and 1 or 0
        elseif t[1]=='T'then returned=G.phase_state(m,c,b,g,sink)
        elseif t[1]=='H'then returned=G.hit(m,c,sink)and 1 or 0
        elseif t[1]=='P'or t[1]=='A'then G.pattern(m,selector,c,b,g,random,sink)
        else G.update(m,c,b,g,random,sink)end
        local out=W.output(s,b,g,sp,random);local p=W.writer();p:word(m.wave_target);p:byte(m.wave_amplitude);p:byte(m.flash);p:byte(m.bomb_invincibility);out[#out+1]=W.hex(p)
        p=W.writer();for i=0,15 do local q=m.columns[i];p:byte(q.unused[0]);p:byte(q.unused[1]);p:point(q);for j=0,19 do p:byte(q.padding[j])end end;out[#out+1]=W.hex(p)
        for _,n in ipairs({Q.lasers(lasers),lasers.player_hit,s.palette_tone,s.big_frame,b.special_parameter,b.special_angle,returned})do out[#out+1]=n end;W.print(out,events)
        c.frame=(c.frame+1)%65536;if t[1]=='S'and s.phase==255 then break end;if t[1]=='A'then s.phase_frame=V.wrap(s.phase_frame+1)end
    end
end
