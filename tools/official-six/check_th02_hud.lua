local ffi,bit=require('ffi'),require('bit')
local H=dofile('mod/GAME/original/pc98/th02_hud.lua');local T=dofile('mod/GAME/original/pc98/th04_text.lua')
local level,waits=0,0
local function dump(t)
    local h=bit.tobit(2166136261)
    for _,data in ipairs({t.codes,t.attributes})do for i=0,1999 do for _,shift in ipairs({0,8})do local b=bit.band(bit.rshift(data[i],shift),255);h=bit.tobit(tonumber(ffi.cast('uint32_t',bit.bxor(h,b)))*16777619ULL)end end end
    io.write(string.format('%u %d %d\n',tonumber(ffi.cast('uint32_t',h)),level,waits))
end
for f=0,4095 do local t=T.new();waits=0;local w={context={rank=f%5},player={power=f%81,lives=f%9-2,bombs=math.floor(f/9)%9-2},score={score=f*9171%10000000,hiscore=f*1387%10000000},record={highest=f*1387%10000000},stats={continues=f%33},options={hiscore_continues=f%17}};H.put(t,w);level=w.player.shot_level;dump(t)end
for f=0,127 do local t=T.new();waits=0;H.uint(t,4,10,f%8+1,f*129379);dump(t)end
for f=0,2 do local t=T.new();waits=0;if f<2 then H.fade(t,f==0 and 241 or 207,function(n)waits=waits+n end)else H.wipe(t)end;dump(t)end
