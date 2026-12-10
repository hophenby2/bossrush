local name=assert(arg[2]);local M=dofile('mod/GAME/original/pc98/th04_'..name..'.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=assert(tonumber(n))end
    local setup={'U',1,1,16,t[1],64,0,0,1};for i=5,44 do setup[#setup+1]=t[i]end
    local m=name=='kurumi'and M.new(1)or M.new();local s=m.boss;W.fixture(setup,s);s.big_frame,s.palette_tone,s.palette_changed=t[2],t[3],t[4]
    local at=45;local function byte()local n=t[at]%256;at=at+1;return n end
    local function word()return V.wrap(byte()+byte()*256)end
    for _,e in ipairs({s.small[0],s.small[1],s.big})do
        e.alive,e.age=byte(),byte();for _,k in ipairs({'x','y','rx','ry','dx','dy'})do e[k]=word()end
        local unused=byte();e.unused=unused<128 and unused or unused-256;e.angle_offset=byte()
    end
    local raw=W.writer()
    if name=='kurumi'then
        for i=0,5 do local r=m.rays[i];r.flag,r.unused=byte(),byte();for _,k in ipairs({'x','y','ox','oy','vx','vy'})do r[k]=word()end;for j=0,11 do r.padding[j]=byte()end
            raw:byte(r.flag);raw:byte(r.unused);raw:point(r);raw:point(r,'ox','oy');raw:point(r,'vx','vy');for j=0,11 do raw:byte(r.padding[j])end
        end
    else
        local q=m.scythe;q.mode,q.flag=byte(),byte();for _,k in ipairs({'x','y','px','py','vx','vy'})do q[k]=word()end
        q.frame,q.angle,q.speed=word()%65536,byte(),byte();local turn=byte();q.turn=turn<128 and turn or turn-256
        raw:byte(q.mode);raw:byte(q.flag);raw:motion(q);raw:word(q.frame);raw:byte(q.angle);raw:byte(q.speed);raw:byte(q.turn)
    end
    M.prepare_render(m,t[1]);local out={W.explosions(s),s.big_frame,s.palette_tone,s.palette_changed,s.damage,W.hex(raw),#s.draws}
    for _,d in ipairs(s.draws)do for _,n in ipairs({d.kind,d.left,d.top,d.pattern_or_radius,d.color,d.end_left,d.end_top})do out[#out+1]=n end end
    for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;print(table.concat(out,' '))
end
