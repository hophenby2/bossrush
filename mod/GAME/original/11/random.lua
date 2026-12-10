-- TH11 Random.cpp：16位旋转状态；Next32拼接旋转前的high/low，不能拼接两次Next16的返回值。
local bit=require('bit')
local R={}
function R.new(seed,calls) return {seed=(seed or 0)%65536,calls=(calls or 0)%4294967296} end
local function step(r)
    local value=(bit.bxor(r.seed,0x9630)-0x6553)%65536
    r.seed=bit.bor(bit.rshift(value,14),bit.lshift(value,2))%65536
    return value
end
function R.next16(r)
    step(r);r.calls=(r.calls+1)%4294967296;return r.seed
end
function R.next32(r)
    local high=step(r);local low=step(r)
    r.calls=(r.calls+2)%4294967296
    return high*65536+low
end
-- ANM使用float舍入后的uint32随机值；ECL/子弹几何仍由各自的源码公式消费next32。
function R.adapter(state)
    local f=dofile('mod/GAME/original/modern_vm.lua').f32
    local out={}
    function out:U32()return R.next32(state)end
    function out:U16()return R.next16(state)end
    function out:Float(low,high)
        local value=f(R.next32(state))
        if low==-1 and high==1 then return f(value/2147483648-1)end
        if low==-math.pi and high==math.pi then return f(f(value/2147483648-1)*f(math.pi))end
        return f(low+f(f(value/4294967296)*f(high-low)))
    end
    function out:Int(low,high)return low+R.next32(state)%(high-low+1)end
    return out
end
return R
