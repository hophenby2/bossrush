local C=dofile('mod/GAME/original/pc98/th04_carpet.lua')
local W=dofile('tools/official-six/check_th04_boss_wire.lua')
local function tables()
    local out={};for level=0,2 do for x=0,23 do out[#out+1]=C.image(level,x)end end;print(table.concat(out,' '))
    out={};for cel=0,7 do for x=0,23 do out[#out+1]=C.animation(cel,x)end end;print(table.concat(out,' '))
end
tables()
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=assert(tonumber(n))end;local s={cel=t[2],level=t[3],active=t[4]~=0};local ring={}
    for y=0,24 do ring[y]={};for x=0,23 do ring[y][x]=t[7+y*24+x]end end
    for tick=0,t[6]-1 do
        local result=C.update(s,ring,(t[1]+tick)%65536,t[5]);local rw,dw=W.writer(),W.writer()
        for y=0,24 do for x=0,23 do rw:word(ring[y][x])end end;for i=0,1199 do dw:byte(result.dirty[i])end
        print(table.concat({s.cel,s.level,s.active and 1 or 0,W.hex(rw),W.hex(dw),result.invalidate_top and 1 or 0,result.invalidate_all and 1 or 0},' '))
    end
end
