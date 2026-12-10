-- TH05 pellet_render.asm：上半六行与下半原五次写入，缓存由坐标覆盖为显存/精灵偏移。
local A=dofile('mod/GAME/original/pc98/th05_pellet_masks.lua');local P={masks=A}
local function put(out,offset,size,value)out('vram_mask',{offset=offset%65536,size=size,value=value})end
function P.top(list,out)
    for _,e in ipairs(list)do
        local left,top=e.left,e.top;assert(left>=0 and left<640 and top>=0 and top<400,'TH05小玉缓存坐标超出更新器拥有范围')
        local shift=left%8;local di=math.floor(left/8)+top*80
        for row=0,5 do local at=shift*16+row*2+1;put(out,di,shift==0 and 1 or 2,A.top[at]+(shift==0 and 0 or A.top[at+1]*256));di=(di+80)%65536;if di>=32000 then di=di-32000 end end
        di=(di-240)%65536;if di>=32768 then di=(di+32000)%65536 end;e.left,e.top=di,A.bottom_base+shift*8
    end
end
function P.bottom(list,out)
    for _,e in ipairs(list)do
        local di,at=e.left,e.top-A.bottom_base;assert(at>=0 and at<=56 and at%8==0,'TH05小玉下半缓存不是原掩码地址')
        for row=0,4 do local source=at+(row==0 and 0 or row-1)*2+1;local lo,hi=A.bottom[source],A.bottom[source+1]
            if lo==0 then put(out,di+1,1,hi)elseif hi==0 then put(out,di,1,lo)else put(out,di,2,lo+hi*256)end
            di=(di+80)%65536;if di>=32000 then di=di-32000 end
        end
    end
end
return P
