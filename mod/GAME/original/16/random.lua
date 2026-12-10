-- TH16 Rng.cpp / 402B70..402D2F、406320；整数推进与TH11相同，保留本作四种float转换。
local Base=dofile('mod/GAME/original/11/random.lua')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local pi=f(math.pi)
local angle_divisor=f(4294967296/f(2*math.pi))
local R={new=Base.new,next16=Base.next16,next32=Base.next32}
function R.float01(r)return f(f(R.next32(r))/4294967296)end
function R.signed(r)return f(f(f(R.next32(r))/2147483648)-1)end
function R.angle(r)return f(f(f(R.next32(r))/angle_divisor)-pi)end
function R.signed_angle(r)return f(R.signed(r)*pi)end
function R.range16(r,range)return range~=0 and R.next16(r)%range or 0 end
function R.range32(r,range)return range~=0 and R.next32(r)%range or 0 end
return R
