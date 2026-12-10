local G=dofile('mod/GAME/original/pc98/th04_gengetsu.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local Q=dofile('tools/official-six/check_th04_yuuka6_wire.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=assert(tonumber(n))end
    local at=1;local function byte()local n=t[at]%256;at=at+1;return n end
    local function word()return V.wrap(byte()+byte()*256)end
    local m=G.new();local s=m.boss;local frame=t[1];s.big_frame,s.palette_tone,s.palette_changed=V.wrap(t[2]),V.wrap(t[3]),t[4]%256;at=5
    for _,k in ipairs({'x','y','px','py','vx','vy','hp'})do s[k]=word()end;s.sprite,s.phase,s.phase_frame=byte(),byte(),word()
    for _,k in ipairs({'damage','mode','angle','patterns_or_bonus'})do s[k]=byte()end;s.end_hp=word();for i=0,15 do s.additional[i]=byte()end
    m.wave_amplitude=byte();local adjacent=byte();m.flash,m.bomb_invincibility=byte(),byte()
    for _,e in ipairs({s.small[0],s.small[1],s.big})do
        e.alive,e.age=byte(),byte();for _,k in ipairs({'x','y','rx','ry','dx','dy'})do e[k]=word()end;local unused=byte();e.unused=unused<128 and unused or unused-256;e.angle_offset=byte()
    end
    for i=0,15 do local q=m.columns[i];q.unused[0],q.unused[1],q.x,q.y=byte(),byte(),word(),word();for j=0,19 do q.padding[j]=byte()end end
    local bytes=W.writer();for i=at,#t do bytes:byte(t[i])end;local p=Q.reader(W.hex(bytes));m.lasers.scratch,m.lasers.beams[0],m.lasers.beams[1]=Q.beam(p),Q.beam(p),Q.beam(p)
    G.prepare_render(m,frame,adjacent);local out={W.explosions(s),s.big_frame,s.palette_tone,s.palette_changed,s.damage,s.angle,m.flash,#m.draws}
    for _,d in ipairs(m.draws)do for _,k in ipairs({'kind','x','y','value','color','end_x','end_y','mode','wavelength','amplitude','phase'})do out[#out+1]=d[k]end end
    for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;print(table.concat(out,' '))
end
