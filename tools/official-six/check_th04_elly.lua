local E=dofile('mod/GAME/original/pc98/th04_elly.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local m=E.new();local s,q=m.boss,m.scythe;local c,b,g,sp,random,at=W.fixture(t,s)
    local function byte()local n=t[at]%256;at=at+1;return n end
    local function word()return V.wrap(byte()+byte()*256)end
    q.mode,q.flag=byte(),byte();for _,k in ipairs({'x','y','px','py','vx','vy'})do q[k]=word()end
    q.frame=word()%65536;q.angle,q.speed=byte(),byte();local turn=byte();q.turn=turn<128 and turn or turn-256
    m.orbit_frame,m.pattern_group,m.player_hit=V.wrap(t[at]),t[at+1]%256,t[at+2]%256;c.bullets.player_x,c.bullets.player_y=V.wrap(t[at+3]),V.wrap(t[at+4])
    for step=1,t[2]do
        local events,finished={},false;local function sink(kind,x,y,value,count)events[#events+1]={kind,x,y,value,count};if kind==9 then finished=true end end
        if t[1]=='U'or t[1]=='S'then E.update(m,c,b,g,sp,random,sink)
        elseif t[1]=='Q'then E.update_scythe(m,c,sink)
        elseif t[1]=='I'then E.initialize_scythe(m,c.bullets.player_x,c.bullets.player_y)
        elseif t[1]=='O'then E.update_orbit(m)else error(t[1])end
        local out=W.output(s,b,g,sp,random);local wire=W.writer();wire:byte(q.mode);wire:byte(q.flag);wire:motion(q);wire:word(q.frame);wire:byte(q.angle);wire:byte(q.speed);wire:byte(q.turn)
        for _,n in ipairs({W.hex(wire),m.orbit_frame,m.pattern_group,m.player_hit})do out[#out+1]=n end;W.print(out,events)
        c.frame=(c.frame+1)%65536;if finished and t[1]=='S'then break end
    end
end
