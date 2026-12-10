local Y=dofile('mod/GAME/original/pc98/th04_yuuka6.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local m=Y.new(1);local s=m.boss;local at=6
    local function byte()local n=t[at]%256;at=at+1;return n end
    local function word()return V.wrap(byte()+byte()*256)end
    for _,k in ipairs({'x','y','px','py','vx','vy','hp'})do s[k]=word()end;s.sprite,s.phase,s.phase_frame=byte(),byte(),word()
    for _,k in ipairs({'damage','mode','angle','patterns_or_bonus'})do s[k]=byte()end;s.end_hp=word()
    for _,k in ipairs({'sprite_flag','fly_path','aux_flag','unused_animation'})do m[k]=byte()end;m.animation_frame,m.mirror_x,m.mirror_y,m.mirror_state=word(),word(),word(),byte()
    for step=1,t[2]do
        local op,returned=t[1],false
        if op=='A'then returned=Y.animate(m,t[3])elseif op=='M'then returned=Y.move_towards(m,t[4],t[5])
        elseif op=='F'then returned=Y.phase2_fly(m)elseif op=='W'then Y.horizontal_wave(m)elseif op=='C'then returned=Y.move_to_center(m)else error(op)end
        local w=W.writer();for _,k in ipairs({'sprite_flag','fly_path','aux_flag','unused_animation'})do w:byte(m[k])end;w:word(m.animation_frame);w:word(m.mirror_x);w:word(m.mirror_y);w:byte(m.mirror_state)
        print((returned and '1'or'0')..' '..W.snapshot(s)..W.hex(w))
        if op~='A'and op~='C'then s.phase_frame=V.wrap(s.phase_frame+1)end
    end
end
