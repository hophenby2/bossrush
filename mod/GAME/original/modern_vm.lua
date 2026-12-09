-- TH11/12/16 的栈、调用和时钟后端；原作对象指令由各作宿主实现。
-- 来源：TH11 SecondaryScript.cpp、TH12 SecondaryScriptExecution.cpp、TH16 EclRunContext.cpp。
-- 未接入的对象/全局变量必须报错，不能以空实现运行一张“已移植”的卡。
local ffi=require('ffi')
local bit=require('bit')
local Word=ffi.typeof('union {int32_t i;uint32_t u;float f;}')
local Words=ffi.typeof('$[1024]',Word)
local temp=ffi.new(Word)
local V={}
local function trunc(n) return n<0 and math.ceil(n) or math.floor(n) end
function V.f32(n) temp.f=n;return tonumber(temp.f) end
local function i32(n) n=n%4294967296;return n>=2147483648 and n-4294967296 or n end
local function convert(n,kind) return kind=='f' and V.f32(n) or i32(trunc(n)) end
local function valid(v,n) assert(n>=0 and n<1024 and n==math.floor(n),'ECL栈地址越界');return v.memory[n] end
function V.push(v,n,kind)
    assert(v.top+2<=1024,'ECL表达式栈溢出')
    valid(v,v.top).i=kind=='f' and 102 or 105
    valid(v,v.top+1)[kind]=n;v.top=v.top+2
end
function V.pop(v,kind)
    assert(v.top>=2,'ECL表达式栈下溢')
    local tag=valid(v,v.top-2).i
    assert(tag==102 or tag==105,'ECL表达式类型标记无效')
    local source=tag==102 and 'f' or 'i'
    local n=tonumber(valid(v,v.top-1)[source]);v.top=v.top-2
    return convert(n,kind)
end
function V.read(v,a,kind)
    kind=kind or a.type
    if a.var==nil then
        if a.bits then temp.u=a.bits;return tonumber(temp[kind]) end
        return a.value
    end
    local index=trunc(a.var)
    if index>=0 then
        assert(index%4==0,'ECL局部变量未按word对齐')
        return tonumber(valid(v,v.frame+index/4)[kind])
    end
    if index==-1 then return V.pop(v,kind) end
    assert(v.host.read_global,'ECL全局变量读取接口缺失：'..index)
    local n=v.host.read_global(v,index,kind)
    assert(n~=nil,'未实现的ECL全局变量：'..index)
    return convert(n,kind)
end
function V.write(v,a,n,kind)
    assert(a.var~=nil,'ECL写入目标不是变量')
    local index=trunc(a.var)
    n=convert(n,kind)
    if index>=0 then
        assert(index%4==0,'ECL局部变量未按word对齐')
        valid(v,v.frame+index/4)[kind]=n
    else
        assert(v.host.write_global,'ECL全局变量写入接口缺失：'..index)
        assert(v.host.write_global(v,index,n,kind),'未实现的ECL全局变量写入：'..index)
    end
end
local function find(v,name)
    local p=v.data.programs[name]
    if not p and v.host.lookup then p=v.host.lookup(v,name) end
    return assert(p,'ECL子程序不存在：'..name)
end
local function arguments(v,args,first)
    local out={}
    for i=first,#args do
        local a=args[i]
        local cast=a.cast
        local source=cast and ((cast:sub(1,1)=='f' or cast:sub(1,1)=='g') and 'f' or 'i') or a.type
        local destination=cast and (cast:sub(2,2)=='f' and 'f' or 'i') or a.type
        out[#out+1]={kind=destination,value=convert(V.read(v,a,source),destination)}
    end
    return out
end
function V.new(data,name,host,args)
    local v={data=data,host=assert(host),memory=ffi.new(Words),top=3,frame=0,
        pc=1,time=0,calls={},done=false,difficulty=host.difficulty or 8}
    v.program=find(v,name);v.name=name
    for i,a in ipairs(args or {}) do valid(v,i+2)[a.kind]=a.value end
    return v
end
local function allocate(v,bytes)
    assert(bytes>=0 and bytes%4==0,'ECL局部栈分配长度无效')
    local previous=v.top
    v.top=v.top+bytes/4;valid(v,v.top).i=v.frame;v.top=v.top+1;v.frame=previous
end
local function deallocate(v)
    local previous=v.frame
    assert(v.top>0,'ECL调用栈下溢')
    v.frame=tonumber(valid(v,v.top-1).i);v.top=previous
end
local function call(v,args)
    local saved_top=v.top
    local values=arguments(v,args,2)
    local saved_frame=tonumber(valid(v,v.top-1).u)
    valid(v,saved_top-1).u=saved_frame
    for i,a in ipairs(values) do valid(v,saved_top+1+i)[a.kind]=a.value end
    v.calls[#v.calls+1]={program=v.program,name=v.name,pc=v.pc+1,time=v.time,top=saved_top}
    v.top=saved_top+2;v.program=find(v,args[1].value);v.name=args[1].value;v.pc=1;v.time=0
end
local function binary(v,op)
    local floating=op==51 or op==53 or op==55 or op==57 or (op>=60 and op<=70 and op%2==0)
    local kind=floating and 'f' or 'i'
    local right,left=V.pop(v,kind),nil;left=V.pop(v,kind)
    local result,output=nil,kind
    if op==50 or op==51 then result=left+right
    elseif op==52 or op==53 then result=left-right
    elseif op==54 then result=tonumber(ffi.cast('int32_t',ffi.new('int64_t',left)*ffi.new('int64_t',right)))
    elseif op==55 then result=left*right
    elseif op==56 then assert(right~=0 and not(left==-2147483648 and right==-1),'ECL整数除法异常');result=trunc(left/right)
    elseif op==57 then result=left/right
    elseif op==58 then assert(right~=0,'ECL整数取余异常');result=math.fmod(left,right)
    elseif op==59 or op==60 then result=left==right
    elseif op==61 or op==62 then result=left~=right
    elseif op==63 or op==64 then result=left<right
    elseif op==65 or op==66 then result=left<=right
    elseif op==67 or op==68 then result=left>right
    elseif op==69 or op==70 then result=left>=right
    elseif op==73 then result=left~=0 or right~=0
    elseif op==74 then result=left~=0 and right~=0
    elseif op==75 then result=bit.bxor(left,right)
    elseif op==76 then result=bit.bor(left,right)
    elseif op==77 then result=bit.band(left,right)
    else error('未实现的ECL栈运算：'..op) end
    if op>=59 then output='i' end
    if type(result)=='boolean' then result=result and 1 or 0 end
    V.push(v,convert(result,output),output)
end
function V.tick(v,delta)
    if v.done then return false end
    for budget=1,65536 do
        local row=v.program[v.pc]
        assert(row,'ECL执行超出子程序：'..v.name)
        if row.time>v.time then v.time=V.f32(v.time+(delta or 1));return true end
        local op,a=row.op,row.args
        local advance=true
        if bit.band(row.mask,v.difficulty)~=0 then
            if op==0 then
            elseif op==1 then v.done=true;return false
            elseif op==10 then
                deallocate(v)
                local saved=table.remove(v.calls)
                if not saved then v.done=true;return false end
                v.program,v.name,v.pc,v.time,v.top=saved.program,saved.name,saved.pc,saved.time,saved.top
                advance=false
            elseif op==11 then call(v,a);advance=false
            elseif op==12 or op==13 or op==14 then
                local take=op==12
                if op~=12 then local n=V.pop(v,'i');take=op==13 and n==0 or op==14 and n~=0 end
                if take then v.pc=assert(a[1].target);v.time=V.f32(a[2].value);advance=false end
            elseif op==40 then allocate(v,V.read(v,a[1],'i'))
            elseif op==41 then deallocate(v)
            elseif op==42 or op==44 then
                local kind=op==42 and 'i' or 'f';V.push(v,V.read(v,a[1],kind),kind)
            elseif op==43 or op==45 then
                local kind=op==43 and 'i' or 'f';V.write(v,a[1],V.pop(v,kind),kind)
            elseif (op>=50 and op<=70) or (op>=73 and op<=77) then binary(v,op)
            elseif op==71 or op==72 then V.push(v,V.pop(v,op==71 and 'i' or 'f')==0 and 1 or 0,'i')
            elseif op==78 then local n=V.read(v,a[1],'i');V.write(v,a[1],i32(n-1),'i');V.push(v,n,'i')
            elseif (op==83 and v.data.game~=16) or ((op==23 or op==24) and v.data.game==16) then
                local n=V.read(v,a[1],op==24 and 'f' or 'i');v.time=V.f32(v.time-n)
            elseif op==84 then V.push(v,i32(-V.pop(v,'i')),'i')
            else
                assert(v.host.command,'ECL对象执行接口缺失：'..v.data.game..'/'..op)
                local result=v.host.command(v,row)
                assert(result==true or result=='yield','未实现的ECL对象指令：'..v.data.game..'/'..op)
                if result=='yield' then return true end
            end
        end
        if advance then v.pc=v.pc+1 end
    end
    error('ECL同帧指令未收敛：'..v.data.game..'/'..v.name)
end
return V
