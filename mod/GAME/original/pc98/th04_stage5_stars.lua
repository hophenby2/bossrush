-- TH04 port64/stage5.cpp：五面三颗滚动星及CDG蓝平面按位叠加，N0zoM1z0 MIT。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local bit=require('bit')
local S={}
function S.new()return{centers={[0]=5120,640,3040},draws={}}end
function S.update(s,phase,line,scrolling)
    s.draws={};if phase>=1 and phase<254 then return s.draws end
    for i=0,2 do
        local center=V.wrap(s.centers[i]+64);if center>=6400 then center=V.wrap(center-6400)end;s.centers[i]=center
        local top=math.floor(V.wrap(center-384)/16);if scrolling then top=V.wrap(top+line)end
        if top<0 then top=top+400 elseif top>=400 then top=top-400 end;s.draws[#s.draws+1]={left=48+i*128,physical_top=top}
    end;return s.draws
end
function S.invalidations(s)
    local out={};for i=0,2 do out[#out+1]={x=1024+i*2048,y=V.wrap(s.centers[i]-64),width=96,height=80}end;return out
end
function S.plane(cdg)
    local function word(at)local a,b=cdg:byte(at+1,at+2);assert(b,'五面星CDG被截断');return a+b*256 end
    assert(#cdg==3856 and word(0)==960 and word(2)==96 and word(4)==80 and word(8)==3 and cdg:byte(11)==1 and cdg:byte(12)==0,'五面星CDG尺寸无效')
    return cdg:sub(17,976)
end
function S.raster(plane,left,top,display_line,read,write)
    assert(left>=0 and left<=544 and left%8==0 and top>=0 and top<400 and display_line>=0 and display_line<400,'五面星平面位置无效')
    for y=0,79 do local sy=(top+y+400-display_line)%400;for x=0,95 do
        if bit.band(plane:byte((79-y)*12+math.floor(x/8)+1),bit.rshift(128,x%8))~=0 then local sx=left+x;write(sx,sy,bit.bor(read(sx,sy),8))end
    end end
end
return S
