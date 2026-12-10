-- 六面幽香上游35字节状态和各共享池的检查布局。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local Q={}
function Q.reader(hex)
    local p={at=1};function p:byte()local n=assert(tonumber(hex:sub(self.at,self.at+1),16));self.at=self.at+2;return n end
    function p:word()return self:byte()+self:byte()*256 end
    function p:signed()return V.wrap(self:word())end;return p
end
function Q.read_state(m,p)
    local s=m.boss;for _,k in ipairs({'x','y','px','py','vx','vy','hp'})do s[k]=p:signed()end;s.sprite,s.phase,s.phase_frame=p:byte(),p:byte(),p:signed()
    for _,k in ipairs({'damage','mode','angle','patterns_or_bonus'})do s[k]=p:byte()end;s.end_hp=p:signed()
    for _,k in ipairs({'sprite_flag','fly_path','aux_flag','unused_animation'})do m[k]=p:byte()end;m.animation_frame,m.mirror_x,m.mirror_y,m.mirror_state=p:signed(),p:signed(),p:signed(),p:byte()
end
function Q.state(m)
    local w=W.writer();for _,k in ipairs({'sprite_flag','fly_path','aux_flag','unused_animation'})do w:byte(m[k])end
    w:word(m.animation_frame);w:word(m.mirror_x);w:word(m.mirror_y);w:byte(m.mirror_state);return W.snapshot(m.boss)..W.hex(w)
end
function Q.bullet(p)
    local t={spawn_type=p:byte(),pattern=p:byte(),x=p:signed(),y=p:signed(),vx=p:signed(),vy=p:signed()}
    for _,k in ipairs({'group','angle','speed','count','delta','unused_1','special_motion','unused_2'})do t[k]=p:byte()end;return t
end
function Q.shape(p)
    return{x=p:signed(),y=p:signed(),vx=p:signed(),vy=p:signed(),radius=p:signed(),ring_points=p:signed(),color=p:byte(),angle_delta=p:byte()}
end
function Q.gather(p)
    local e={flag=p:byte(),color=p:byte()};for _,k in ipairs({'x','y','px','py','vx','vy','radius','ring_points'})do e[k]=p:signed()end
    e.angle,e.angle_delta,e.bullet,e.previous_radius,e.radius_delta=p:byte(),p:byte(),Q.bullet(p),p:signed(),p:signed();return e
end
function Q.beam(p)
    local b={flag=p:byte(),unused_first=p:byte(),x=p:signed(),y=p:signed(),unused_origin={}}
    for i=0,3 do b.unused_origin[i]=p:byte()end
    b.phase_frame,b.line_frames,b.static_frames,b.outline,b.unused_color,b.maximum_radius,b.radius,b.radius_speed=p:signed(),p:signed(),p:signed(),p:byte(),p:byte(),p:signed(),p:signed(),p:signed();return b
end
function Q.lasers(s)
    local w=W.writer();for _,b in ipairs({s.scratch,s.beams[0],s.beams[1]})do
        w:byte(b.flag);w:byte(b.unused_first);w:point(b);for i=0,3 do w:byte(b.unused_origin[i])end
        w:word(b.phase_frame);w:word(b.line_frames);w:word(b.static_frames);w:byte(b.outline);w:byte(b.unused_color);w:word(b.maximum_radius);w:word(b.radius);w:word(b.radius_speed)
    end;return W.hex(w)
end
function Q.entity(p)
    local q={flag=p:byte(),angle=p:byte(),x=p:signed(),y=p:signed(),unused_position={}}
    for i=0,3 do q.unused_position[i]=p:byte()end;q.vx,q.vy,q.age=p:signed(),p:signed(),p:word()
    for _,k in ipairs({'filled_radius','ring_distance','hp','damage'})do q[k]=p:signed()end;q.speed,q.padding=p:byte(),p:byte();return q
end
function Q.entities(s)
    local w=W.writer();for i=0,31 do local q=s.slots[i];w:byte(q.flag);w:byte(q.angle);w:point(q);for j=0,3 do w:byte(q.unused_position[j])end
        w:point(q,'vx','vy');w:word(q.age);for _,k in ipairs({'filled_radius','ring_distance','hp','damage'})do w:word(q[k])end;w:byte(q.speed);w:byte(q.padding)
    end;return W.hex(w)
end
function Q.fixture(t,Y,B,F,L,E)
    local m,b,g,lasers,entities=Y.new(1),B.new(),F.gather.new(),L.new(),E.new();Q.read_state(m,Q.reader(t[14]));m.boss.circle_color=13
    local p=Q.reader(t[15]);for i=0,15 do m.boss.additional[i]=p:byte()end
    b.scratch,b.clear_time,b.zap_frame=Q.bullet(Q.reader(t[16])),t[10],t[11]
    for i=0,439 do b.entities[i].flag=(t[7]==1 or(t[7]==2 and i%2==1))and 1 or 0 end
    g.scratch=Q.shape(Q.reader(t[17]));p=Q.reader(t[18]);for i=0,15 do g.entities[i]=Q.gather(p)end
    p=Q.reader(t[19]);lasers.scratch,lasers.beams[0],lasers.beams[1]=Q.beam(p),Q.beam(p),Q.beam(p);lasers.player_hit=t[9]
    p=Q.reader(t[20]);for i=0,31 do entities.slots[i]=Q.entity(p)end
    local bytes={};for i=0,255 do bytes[i+1]=((255-i)*73+19)%256 end;local random=V.random(bytes);for i=1,t[8]do random:next16()end
    local c={frame=t[6],bullets={rank=t[4],performance=t[5],player_x=t[12],player_y=t[13]}}
    return m,b,g,lasers,entities,random,c
end
function Q.output(m,b,g,lasers,entities,random)
    local additional=W.writer();for i=0,15 do additional:byte(m.boss.additional[i])end
    return{Q.state(m),W.hex(additional),m.boss.circle_color,lasers.player_hit,random.cursor,b.clear_time,b.zap_frame,b.special_parameter,b.special_angle,W.bullet(b.scratch),W.bullets(b),W.shape(g.scratch),W.gathers(g),Q.lasers(lasers),Q.entities(entities)}
end
return Q
