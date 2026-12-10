local ffi=require('ffi')
local S=dofile('mod/GAME/original/pc98/th04_shake.lua')
for line in io.lines(assert(arg[1]))do
    local t={};for n in line:gmatch('%S+')do t[#t+1]=assert(tonumber(n))end
    local s={x=t[1],y=t[2],time=t[3],redraw=t[4]};local d=S.update(s,t[5],t[6]);print(table.concat({s.x,s.y,s.time,s.redraw,d.x,d.y,d.invalidate and 1 or 0},' '))
end
for _,kind in ipairs({'uint8_t[?]','uint32_t[?]'})do
    for _,line in ipairs({0,1,34,399})do for _,dx in ipairs({-2,0,2})do for _,dy in ipairs({-2,0,2})do
        local page=ffi.new(kind,640*400);local wide=kind=='uint32_t[?]';for i=0,640*400-1 do page[i]=wide and i or i%256 end
        S.move(page,line,{x=dx,y=dy})
        for physical=0,399 do for x=0,639 do
            local at=(physical+400-line)%400*640+x;local sx,sy=x,physical
            if x>=32 and x<416 then if sy-dy>=0 and sy-dy<400 then sy=sy-dy end;if sx-dx>=32 and sx-dx<416 then sx=sx-dx end end
            local source=(sy+400-line)%400*640+sx;assert(page[at]==(wide and source or source%256),'震动完整像素与原作范围不一致')
        end end
    end end end
end
io.stderr:write('震动72组全部索引/RGBA像素范围通过\n')
