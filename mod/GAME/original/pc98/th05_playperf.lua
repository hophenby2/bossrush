-- TH05 runtime/playperf_select.asm；原BYTE加减及不同符号的上下限比较。
local P={minimum={[0]=16,24,44,48,32},maximum={[0]=32,40,54,58,36},initial={[0]=32,32,44,48,32}}
local function signed(n)return(n+128)%256-128 end
function P.raise(value,delta,maximum)local n=(value+delta)%256;return n>maximum and maximum or n end
function P.lower(value,delta,minimum)local n=(value-delta)%256;return signed(n)<signed(minimum)and minimum or n end
return P
