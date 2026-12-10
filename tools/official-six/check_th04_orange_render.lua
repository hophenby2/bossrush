local O=dofile('mod/GAME/original/pc98/th04_orange.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=assert(tonumber(n))end
    local setup={'U',1,1,16,t[1],64,0,0,1};for i=5,44 do setup[#setup+1]=t[i]end
    local s=O.new();W.fixture(setup,s);s.big_frame,s.palette_tone,s.palette_changed=t[2],t[3],t[4]
    local at=45;local function byte()local n=t[at]%256;at=at+1;return n end
    local function word()return V.wrap(byte()+byte()*256)end
    for _,e in ipairs({s.small[0],s.small[1],s.big})do
        e.alive,e.age=byte(),byte();for _,k in ipairs({'x','y','rx','ry','dx','dy'})do e[k]=word()end
        local unused=byte();e.unused=unused<128 and unused or unused-256;e.angle_offset=byte()
    end
    O.prepare_render(s,t[1]);local out={W.explosions(s),s.big_frame,s.palette_tone,s.palette_changed,s.damage,#s.draws}
    for _,d in ipairs(s.draws)do for _,n in ipairs({d.kind,d.left,d.top,d.pattern_or_radius,d.color})do out[#out+1]=n end end
    for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;print(table.concat(out,' '))
end
