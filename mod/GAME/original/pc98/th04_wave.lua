-- port64/super_wave.cpp：幻月SUPER_WAVE的有符号振幅、逐行翻转及WORD地址别名。
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local S=dofile('mod/GAME/original/pc98/th04_sprites.lua')
local W={}
local quarter={0,3,6,9,12,15,18,21,24,28,31,34,37,40,43,46,48,51,54,57,60,63,65,68,71,73,76,78,81,83,85,88,90,92,94,96,98,100,102,104,106,108,109,111,112,114,115,117,118,119,120,121,122,123,124,124,125,126,126,127,127,127,127,127,127}
function W.sine(angle)local a=angle%256;local n=a%128;local value=quarter[(n<=64 and n or 128-n)+1];return a<128 and value or -value end
local function signed(n)n=n%256;return n<128 and n or n-256 end
function W.raster(sheet,image,left,top,length,amplitude,phase,write)
    assert(sheet.height>0 and sheet.height<=96 and sheet.width>0 and sheet.width%16==0 and image>=0 and image<sheet.count,'波形精灵几何范围无效')
    assert(length~=0,'原作波长除数为零');local alternate=math.floor(length%65536/256)~=0;local amp=signed(amplitude)
    for y=0,sheet.height-1 do
        local angle=(math.floor(y*256/math.abs(length))+phase)%256
        local x=V.wrap(left+math.floor(amp*W.sine(angle)/128));local shift=x%16;local row=(math.floor(x/16)*2+(top+y)*80)%65536
        for column=0,sheet.width-1 do local color=S.pixel(sheet,image,column,y)
            if color~=0 then local byte=(row+math.floor((shift+column)/8))%65536
                if byte<32000 then local position=byte*8+(shift+column)%8;write(position%640,math.floor(position/640),color)end
            end
        end
        if alternate then amp=signed(-amp)end
    end
end
return W
