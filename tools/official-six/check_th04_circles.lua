local C=dofile('mod/GAME/original/pc98/th04_circles.lua')
local bit=require('bit')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=tonumber(n)or n end
    local op=t[1];local out={}
    if op=='P'then
        local h,count=2166136261,0
        local function byte(n)local x=bit.bxor(h,n%256);h=(x*403+bit.lshift(x,24))%4294967296 end
        C.raster(t[2],t[3],t[4],{left=t[5],top=t[6],right=t[7],bottom=t[8]},function(x,y)
            count=count+1;byte(x);byte(math.floor(x/256));byte(y);byte(math.floor(y/256))
        end);out={count,h}
    else
        local s=C.new();s.color=t[4];local at=5
        for i=0,15 do local e=s.entities[i];for _,name in ipairs({'flag','age','x','y','radius','delta'})do e[name]=t[at];at=at+1 end end
        if op=='U'then C.update(s)else C.add(s,t[2],t[3],op=='G')end
        out[1]=s.color
        for i=0,15 do local e=s.entities[i];for _,name in ipairs({'flag','age','x','y','radius','delta'})do out[#out+1]=e[name]end end
    end
    for i,n in ipairs(out)do out[i]=string.format('%.0f',n)end;print(table.concat(out,' '))
end
