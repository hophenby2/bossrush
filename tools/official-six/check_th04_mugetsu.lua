local M=dofile('mod/GAME/original/pc98/th04_mugetsu.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local m=M.new();local s=m.boss;local c,b,g,sp,random,at=W.fixture(t,s);s.hitbox_x,s.hitbox_y=384,768
    m.anchor_x,m.anchor_y,m.gather_offset,m.cycle,m.flash,m.bomb_invincibility,m.transition=V.wrap(t[at]),V.wrap(t[at+1]),V.wrap(t[at+2]),t[at+3]%256,t[at+4]%256,t[at+5]%256,t[at+6]
    m.stage_vm_disabled,m.midboss_frames_until,s.palette_tone=t[at+7]~=0,V.wrap(t[at+8]),V.wrap(t[at+9]);c.bombing=t[at+10]~=0;local selector=t[at+11];c.bullets.turbo=c.bullets.rank==4
    for step=1,t[2]do
        local events,returned={},0;local function sink(...)events[#events+1]={...}end;c.bullets.frame_mod2=c.frame%2
        if t[1]=='T'then returned=M.transition(m,c,b,g,sink)elseif t[1]=='P'or t[1]=='A'then M.pattern(m,selector,c,b,g,random,sink)else M.update(m,c,b,g,random,sink)end
        local out=W.output(s,b,g,sp,random);local p=W.writer();p:word(m.anchor_x);p:word(m.anchor_y);p:word(m.gather_offset)
        for _,k in ipairs({'cycle','flash','bomb_invincibility','transition'})do p:byte(m[k])end
        for _,n in ipairs({W.hex(p),s.palette_tone,m.stage_vm_disabled and 1 or 0,m.midboss_frames_until,b.special_parameter,b.special_angle,returned})do out[#out+1]=n end;W.print(out,events)
        c.frame=(c.frame+1)%65536;if t[1]=='S'and s.phase==255 then break end;if t[1]=='A'then s.phase_frame=V.wrap(s.phase_frame+1)end
    end
end
