local ffi=require('ffi')
local R=dofile('mod/GAME/original/pc98/th04_player_render.lua')
local S=dofile('mod/GAME/original/pc98/th04_sprites.lua')
local A=dofile('mod/GAME/original/pc98/assets.lua')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local a=A.new(4);local pixels=arg[2]=='pixels';local sheets={}
if pixels then for _,name in ipairs({'MIKO.BFT','MARI.BFT','MIKOD.BFT','MIKO16.BFT'})do sheets[#sheets+1]=S.new(A.read(a,'a1/'..name))end end
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=assert(tonumber(n))end
    local life={miss_time=t[5]%256,invincibility=t[6]%256,explosion_radius=t[7]%65536,explosion_angle=t[8]%256,options={x=V.wrap(t[9]),y=V.wrap(t[10])},scroll_active=t[14]%256}
    local p={x=V.wrap(t[2]),y=V.wrap(t[3]),vx=V.wrap(t[4])};local draws=R.requests(life,p,t[11]%256,t[12]%65536,t[13]%256,t[15]%65536)
    if pixels then
        local indexed=ffi.new('uint8_t[?]',640*400);for i=0,640*400-1 do indexed[i]=(i*73+t[16])%16 end
        R.pixels(draws,sheets[t[1]+1],sheets[3],sheets[4],indexed);io.write(ffi.string(indexed,640*400))
    else local out={'D',#draws};for _,d in ipairs(draws)do for _,k in ipairs({'kind','left','top','pattern'})do out[#out+1]=d[k]end end
        for i,n in ipairs(out)do if type(n)=='number'then out[i]=string.format('%.0f',n)end end;print(table.concat(out,' '))
    end
end
