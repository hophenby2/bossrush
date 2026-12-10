local Y=dofile('mod/GAME/original/pc98/th04_yuuka5.lua')
local L=dofile('mod/GAME/original/pc98/th04_lasers.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local function beam(w,b)
    w:byte(b.flag);w:byte(b.unused_first);w:point(b);for i=0,3 do w:byte(b.unused_origin[i])end
    w:word(b.phase_frame);w:word(b.line_frames);w:word(b.static_frames);w:byte(b.outline);w:byte(b.unused_color);w:word(b.maximum_radius);w:word(b.radius);w:word(b.radius_speed)
end
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local m=Y.new(t[3]);local s=m.boss;local c,b,g,sp,random,at=W.fixture(t,s);s.hitbox_x,s.hitbox_y=416,416
    m.sweep_x,m.cloud_step,m.cloud_accumulator,m.palette_tone,m.move_state=V.wrap(t[at]),t[at+1]%256,t[at+2]%256,t[at+3]%256,t[at+4]%256
    m.stage_vm_disabled,m.midboss_frames_until,s.palette_tone=t[at+5]~=0,V.wrap(t[at+6]),V.wrap(t[at+7]);at=at+8
    local function byte()local n=t[at]%256;at=at+1;return n end
    local function word()return V.wrap(byte()+byte()*256)end
    local lasers=L.new();for _,q in ipairs({lasers.scratch,lasers.beams[0],lasers.beams[1]})do
        q.flag,q.unused_first,q.x,q.y=byte(),byte(),word(),word();for i=0,3 do q.unused_origin[i]=byte()end
        q.phase_frame,q.line_frames,q.static_frames,q.outline,q.unused_color,q.maximum_radius,q.radius,q.radius_speed=word(),word(),word(),byte(),byte(),word(),word(),word()
    end
    lasers.player_hit=t[at]%256;c.bullets.player_x,c.bullets.player_y=V.wrap(t[at+1]),V.wrap(t[at+2]);local selector=t[at+3]
    for step=1,t[2]do
        local events,finished,returned={},false,false;local function sink(kind,x,y,value,n)events[#events+1]={kind,x,y,value,n};if kind==9 then finished=true end end
        local op=t[1];c.bullets.frame_mod2=c.frame%2
        if op=='M'then returned=Y.move(m,selector%65536,random)
        elseif op=='P'or op=='A'then Y.pattern(m,selector,c,b,g,lasers,random,sink)
        else Y.update(m,c,b,g,lasers,random,sink)end
        local out=W.output(s,b,g,sp,random);local private,wire=W.writer(),W.writer();private:word(m.sweep_x)
        for _,k in ipairs({'cloud_step','cloud_accumulator','palette_tone','move_state'})do private:byte(m[k])end
        for _,q in ipairs({lasers.scratch,lasers.beams[0],lasers.beams[1]})do beam(wire,q)end
        for _,n in ipairs({W.hex(private),s.palette_tone,m.stage_vm_disabled and 1 or 0,m.midboss_frames_until,W.hex(wire),lasers.player_hit,b.special_parameter,b.special_angle,returned and 1 or 0})do out[#out+1]=n end;W.print(out,events)
        c.frame=(c.frame+1)%65536;if finished and op=='S'then break end;if op=='A'then s.phase_frame=V.wrap(s.phase_frame+1)end
    end
end
