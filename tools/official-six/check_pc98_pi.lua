local A=dofile('mod/GAME/original/pc98/assets.lua');local P=dofile('mod/GAME/original/pc98/pi.lua');local bit=require('bit');local ffi=require('ffi');local a=A.new(2);local keys={}
for key in pairs(a.source)do if key:match('%.PI$')then keys[#keys+1]=key end end;table.sort(keys)
local function update(h,n)n=bit.bxor(h,n);return(n*403+bit.lshift(n,24))%4294967296 end
for _,key in ipairs(keys)do
    local raw=A.read(a,key)
    if arg[1]=='--export'then local f=assert(io.open(arg[2]..'/'..key:sub(4),'wb'));f:write(raw);f:close()
    else local im=P.decode(raw);local hash=2166136261;for i=0,47 do hash=update(hash,im.palette[i])end;for i=0,im.width*im.height/2-1 do hash=update(hash,tonumber(im.pixels[i]))end;print(key:sub(4),im.width,im.height,hash)end
end
