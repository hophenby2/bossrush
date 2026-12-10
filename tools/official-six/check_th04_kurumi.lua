local K=dofile('mod/GAME/original/pc98/th04_kurumi.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local m=K.new(t[3]);local s=m.boss;local c,b,g,sp,random,at=W.fixture(t,s)
    m.turn_toggle,m.unknown_state=t[at]%256,t[at+1]%256;at=at+2
    local function byte()local n=t[at]%256;at=at+1;return n end
    local function word()return V.wrap(byte()+byte()*256)end
    for i=0,5 do local r=m.rays[i];r.flag,r.unused=byte(),byte();for _,k in ipairs({'x','y','ox','oy','vx','vy'})do r[k]=word()end;for j=0,11 do r.padding[j]=byte()end end
    for step=1,t[2]do
        local events,finished={},false
        K.update(m,c,b,g,sp,random,function(kind,x,y,value,count)events[#events+1]={kind,x,y,value,count};if kind==9 then finished=true end end)
        local out=W.output(s,b,g,sp,random);local wire=W.writer()
        for i=0,5 do local r=m.rays[i];wire:byte(r.flag);wire:byte(r.unused);wire:point(r);wire:point(r,'ox','oy');wire:point(r,'vx','vy');for j=0,11 do wire:byte(r.padding[j])end end
        for _,n in ipairs({W.hex(wire),m.turn_toggle,m.unknown_state,b.special_parameter,b.special_angle})do out[#out+1]=n end;W.print(out,events)
        c.frame=(c.frame+1)%65536;if finished and t[1]=='S'then break end
    end
end
