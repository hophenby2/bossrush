-- TH16 AnmVm::get_*_var及指针接口45F2D0..45F890；变量号不是普通数组索引。
local ffi,bit=require('ffi'),require('bit')
local f=dofile('mod/GAME/original/modern_vm.lua').f32
local R=dofile('mod/GAME/original/16/random.lua')
local X={}
local word=ffi.new('union{float f;int32_t i;uint32_t u;}')
function X.integer(n)
    if n~=n or n>=2147483648 or n< -2147483648 then return -2147483648 end
    return bit.tobit(n<0 and math.ceil(n)or math.floor(n))
end
function X.raw(argument,kind)
    if type(argument)~='table'then return argument end
    if argument.bits then word.u=argument.bits;return tonumber(word[kind])end
    return argument.var or argument.value
end
local function ordinary(v,id,kind)
    if id>=10000 and id<=10009 then return v.vars[id]end
    if id>=10033 and id<=10035 then return v.vars[id]end
    if id==10027 then return v.rand_scale_one elseif id==10028 then return v.rand_scale_pi elseif id==10029 then return v.num_cycles end
    if kind=='f'then
        if id>=10013 and id<=10015 then return v.pos[id-10012]end
        if id>=10023 and id<=10025 then return v.rotation[id-10022]end
    end
end
function X.read(v,argument,kind)
    local value=X.raw(argument,kind)
    if type(argument)~='table'or argument.var==nil then return value end
    local id=X.integer(value);local result=ordinary(v,id,kind)
    if result~=nil then return kind=='i'and X.integer(result)or f(result)end
    if kind=='i'then
        if id==10022 then return bit.tobit(R.range32(assert(v.host.unsafe_random),v.num_cycles%4294967296))end
    else
        if id>=10016 and id<=10021 then return f(assert(v.host.camera_variable,'TH16 ANM相机变量服务未提供')(id))end
        if id==10026 then return f(assert(v.host.total_rotation,'TH16 ANM父旋转服务未提供')(v)[3])end
        if id==10022 then return f(R.next32(assert(v.host.unsafe_random)))end
        local rng
        if id>=10030 and id<=10032 then rng=assert(v.host.safe_random);id=id-20
        elseif id>=10010 and id<=10012 then rng=assert(v.host.unsafe_random)end
        if rng then
            if id==10011 then return f(R.float01(rng)*v.rand_scale_one)end
            return f(R.signed(rng)*(id==10010 and v.rand_scale_pi or v.rand_scale_one))
        end
    end
    return value
end
function X.pointer_read(v,argument,kind)
    local value=X.raw(argument,kind)
    if type(argument)=='table'and argument.var~=nil then
        local id=X.integer(value)
        if kind=='i'then
            if id>=10000 and id<=10003 or id==10008 or id==10009 then return v.vars[id]end
            if id==10029 then return v.num_cycles end
        else
            if id>=10004 and id<=10007 or id>=10033 and id<=10035 then return v.vars[id]end
            if id>=10013 and id<=10015 then return v.pos[id-10012]end
            if id>=10023 and id<=10025 then return v.rotation[id-10022]end
            if id==10027 then return v.rand_scale_one elseif id==10028 then return v.rand_scale_pi end
        end
    end
    return value
end
function X.write(v,row,index,n,kind)
    local argument=row[index];local id=type(argument)=='table'and argument.var~=nil and X.integer(X.raw(argument,kind))or nil
    if kind=='i'then n=bit.tobit(n)else n=f(n)end
    if id then
        if kind=='i'then
            if id>=10000 and id<=10003 or id==10008 or id==10009 then v.vars[id]=n;return end
            if id==10029 then v.num_cycles=n;return end
        else
            if id>=10004 and id<=10007 or id>=10033 and id<=10035 then v.vars[id]=n;return end
            if id>=10013 and id<=10015 then v.pos[id-10012]=n;return end
            if id>=10023 and id<=10025 then v.rotation[id-10022]=n;return end
            if id==10027 then v.rand_scale_one=n;return elseif id==10028 then v.rand_scale_pi=n;return end
        end
    end
    -- 原作未知写变量指针退回字节码参数本身，保留其var mask，不能丢弃这次写入。
    if type(argument)~='table'then argument={value=argument};row[index]=argument end
    word[kind]=n;argument.bits=tonumber(word.u)
end
return X
