local ffi=require('ffi')
local bit=require('bit')
local S=dofile('mod/GAME/original/pc98/th04_stage5_stars.lua')
local A=dofile('mod/GAME/original/pc98/assets.lua')
local a=A.new(4);local plane=S.plane(A.read(a,'a1/ST04.CDG'))
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    if arg[2]=='stars'then
        local s=S.new();for i=0,2 do s.centers[i]=t[i+4]end;local draws=S.update(s,t[1]%256,t[2],t[3]~=0);local out={s.centers[0],s.centers[1],s.centers[2],#draws}
        for _,d in ipairs(draws)do out[#out+1]=d.left;out[#out+1]=d.physical_top end
        for _,r in ipairs(S.invalidations(s))do for _,k in ipairs({'x','y','width','height'})do out[#out+1]=r[k]end end
        for i,n in ipairs(out)do out[i]=string.format('%.0f',n)end;print(table.concat(out,' '))
    else
        local page=ffi.new('uint8_t[?]',640*400);for i=0,640*400-1 do page[i]=(i*73+t[5])%16 end
        S.raster(plane,t[2],t[3],t[4],function(x,y)return tonumber(page[y*640+x])end,function(x,y,c)page[y*640+x]=c end)
        local packed=ffi.new('uint8_t[?]',32000)
        for i=0,640*400-1 do
            local before=(i*73+t[5])%16;assert(bit.band(page[i],7)==bit.band(before,7)and bit.bor(page[i],before)==page[i],'星平面覆盖了保留颜色')
            if bit.band(page[i],8)~=0 then local at=math.floor(i/8);packed[at]=bit.bor(packed[at],bit.rshift(128,i%8))end
        end;io.write(ffi.string(packed,32000))
    end
end
