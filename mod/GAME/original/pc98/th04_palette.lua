-- TH04 port64/pc98_palette.hpp：调色板WORD亮度、四位DAC和DOSBox-X六位模拟输出换算，N0zoM1z0 MIT。
local bit=require('bit')
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local P={}
function P.tone(value)return math.max(0,math.min(V.wrap(value),200))end
function P.component(raw,tone)
    local invert=tone>100 and 15 or 0;local scale=tone>100 and 200-tone or tone
    return bit.bxor(math.floor(bit.bxor(math.floor(raw/16),invert)*scale/100),invert)
end
function P.rgb8(nibble)
    local four=nibble%16;local six=four*4+math.floor(four/4);return bit.bor(six*4,math.floor(six/16))
end
function P.show(raw,value)
    local tone=P.tone(value);local output={};for i=0,47 do output[i]=P.component(raw[i],tone)end;return output
end
function P.rgba(raw,value)
    local dac=P.show(raw,value);local colors={};for i=0,15 do colors[i]={P.rgb8(dac[i*3]),P.rgb8(dac[i*3+1]),P.rgb8(dac[i*3+2]),255}end;return colors
end
return P
