-- TH11/12/16 的栈、调用和时钟后端；原作对象指令由各作宿主实现。
-- 来源：TH11 SecondaryScript.cpp、TH12 SecondaryScriptExecution.cpp、TH16 EclRunContext.cpp。
-- 未接入的对象/全局变量必须报错，不能以空实现运行一张“已移植”的卡。
local ffi=require('ffi')
local bit=require('bit')
local Word=ffi.typeof('union {int32_t i;uint32_t u;float f;}')
local Words=ffi.typeof('$[1024]',Word)
local temp=ffi.new(Word)
local V={}
-- 仅TH16需要上下文内的八个变量插值器；延迟载入，避免与本作插值模块互相载入。
local FloatInterp,FloatTimer
local function floatModules()
    if not FloatInterp then FloatInterp=dofile('mod/GAME/original/16/interpolation.lua');FloatTimer=dofile('mod/GAME/original/16/timer.lua')end
    return FloatInterp,FloatTimer
end
local function trunc(n) return n<0 and math.ceil(n) or math.floor(n) end
local function readWord(word,kind)
    if kind=='f'then
        local bits=tonumber(word.u)
        -- 负NaN在ARM64 LuaJIT中会碰到NaN装箱的nil标签；先按word识别，再返回标准NaN。
        if bit.band(bits,0x7f800000)==0x7f800000 and bit.band(bits,0x7fffff)~=0 then return 0/0 end
    end
    return tonumber(word[kind])
end
function V.f32(n) temp.f=n;return readWord(temp,'f') end
local function i32(n) n=n%4294967296;return n>=2147483648 and n-4294967296 or n end
local function convert(n,kind)
    if kind=='f'then return V.f32(n)end
    if n~=n or n>=2147483648 or n< -2147483648 then return -2147483648 end
    return i32(trunc(n))
end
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
    local n=readWord(valid(v,v.top-1),source);v.top=v.top-2
    return convert(n,kind)
end
function V.read(v,a,kind,popping)
    kind=kind or a.type
    if a.var==nil then
        if a.bits then temp.u=a.bits;return readWord(temp,kind) end
        return a.value
    end
    local index=trunc(a.var)
    if index>=0 then
        assert(index%4==0,'ECL局部变量未按word对齐')
        return readWord(valid(v,v.frame+index/4),kind)
    end
    if v.data.game==16 and index>=-100 and index<=-1 then
        if popping then return V.pop(v,kind) end
        -- TH16普通参数只观察表达式栈；整条指令结束后按头部字节数统一回收。
        local at=v.top+index*2
        local tag=tonumber(valid(v,at).i)
        assert(tag==102 or tag==105,'ECL栈引用类型标记无效')
        return convert(readWord(valid(v,at+1),tag==102 and 'f' or 'i'),kind)
    end
    if index==-1 then return V.pop(v,kind) end
    assert(v.host.read_global,'ECL全局变量读取接口缺失：'..index)
    local n=v.host.read_global(v,index,kind)
    assert(n~=nil,'未实现的ECL全局变量：'..index)
    return convert(n,kind)
end
-- TH12 ReadSecondary[Int/Float]Argument 原样弹出word：未知tag不转换，
-- 空栈保留以参数序号初始化的返回word。重复读取同一[-1]不能缓存第一次结果。
-- 0x468e20/0x468ec0；只用于对象指令的Argument接口，不放宽算术栈检查。
function V.argument(v,a,kind,index)
    if v.data.game~=12 or a.var~=-1 then return V.read(v,a,kind)end
    if v.top<1 then
        temp.i=index-1;return readWord(temp,kind)
    end
    local word=valid(v,v.top-1);local n=readWord(word,kind)
    v.top=v.top-2
    assert(v.top>=0,'TH12参数弹栈跨越栈底')
    local tag=bit.band(tonumber(valid(v,v.top).i),255)
    if kind=='i'and tag==102 then return convert(readWord(word,'f'),'i')end
    if kind=='f'and tag==105 then return V.f32(readWord(word,'i'))end
    return n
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
        -- thtk的_fS表示目标float、来源signed；二进制描述符依次存来源/目标，顺序相反。
        local source=a.source_type or cast and ((cast:sub(2,2)=='f' or cast:sub(2,2)=='g')and 'f'or 'i')or a.type
        local destination=a.target_type or cast and (cast:sub(1,1)=='f'and 'f'or 'i')or a.type
        out[#out+1]={kind=destination,value=convert(V.read(v,a,source,true),destination)}
    end
    return out
end
function V.new(data,name,host,args)
    local metadata=data.game==16 and 5 or data.game==12 and 4 or 3
    local v={data=data,host=assert(host),memory=ffi.new(Words),top=metadata,frame=0,
        pc=1,time=0,calls={},done=false,difficulty=host.difficulty or 8,id=-1,flags=0,thread_value=0}
    v.program=find(v,name);v.name=name
    for i,a in ipairs(args or {}) do valid(v,i+metadata-1)[a.kind]=a.value end
    return v
end
local function floatCurves(v)
    if not v.float_curves then
        local I=floatModules();v.float_curves={};v.float_destinations={}
        for i=0,7 do v.float_curves[i]=I.new(1)end
    end
    return v.float_curves
end
local function interpolationScale(v,delta)return v.host.scale and v.host.scale()or delta or 1 end
local function stepFloatCurves(v,delta)
    if not v.float_curves then return end
    local I=floatModules();local scale=interpolationScale(v,delta)
    for i=0,7 do
        local curve=v.float_curves[i]
        if curve.duration~=0 then V.write(v,assert(v.float_destinations[i]),I.step(curve,scale)[1],'f')end
    end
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
    local returned_top=v.top
    local saved_frame=tonumber(valid(v,v.top-1).u)
    valid(v,saved_top-1).u=saved_frame
    local metadata=v.data.game==16 and 4 or v.data.game==12 and 3 or 2
    for i,a in ipairs(values) do valid(v,saved_top+metadata-1+i)[a.kind]=a.value end
    v.calls[#v.calls+1]={program=v.program,name=v.name,pc=v.pc+1,time=v.time,top=v.data.game~=11 and returned_top or saved_top}
    v.top=saved_top+metadata;v.program=find(v,args[1].value);v.name=args[1].value;v.pc=1;v.time=0
end
-- 三作都是主线程后插入链表，遍历前缓存next；本帧新建的异步线程从下帧执行。
function V.start(data,name,host,args)
    local main=V.new(data,name,host,args)
    local manager={main=main,head={vm=main},done=false}
    main.manager=manager
    return manager
end
local function thread(v,id)
    local manager=assert(v.manager,'ECL异步指令必须使用线程调度器')
    local node=manager.head
    while node do if node.vm.id==id then return node.vm end;node=node.next end
end
local function spawn(v,a,identified)
    local manager=assert(v.manager,'ECL异步指令必须使用线程调度器')
    local id=identified and V.read(v,a[2],'i',true) or -1
    local child=V.new(v.data,a[1].value,v.host,arguments(v,a,identified and 3 or 2))
    child.id,child.difficulty,child.manager=id,v.difficulty,manager
    local head=manager.head
    local node={vm=child,previous=head,next=head.next}
    if head.next then head.next.previous=node end
    head.next=node
end
function V.step(manager,delta)
    if manager.done then return false end
    local node=manager.head
    while node do
        local next_node=node.next
        local alive=V.tick(node.vm,delta)
        if node==manager.head then
            if not alive then manager.done=true;return false end
        elseif not alive then
            node.previous.next=node.next
            if node.next then node.next.previous=node.previous end
            node.previous,node.next=nil,nil
        end
        node=next_node
    end
    return true
end
local pi,tau=V.f32(math.pi),V.f32(2*math.pi)
function V.normalize(angle)
    local corrections=0
    while angle>pi do
        angle=V.f32(angle-tau)
        local old=corrections;corrections=corrections+1;if old>32 then break end
    end
    while angle< -pi do
        angle=V.f32(angle+tau)
        local old=corrections;corrections=corrections+1;if old>32 then break end
    end
    return angle
end
local function mathCommand(v,op,a,delta)
    local modern=v.data.game==16
    if op==79 or op==80 or op==88 then
        local n=V.pop(v,'f')
        V.push(v,V.f32(op==79 and math.sin(n) or op==80 and math.cos(n) or math.sqrt(n)),'f')
        return true,true
    elseif (op==84 and not modern) or (op==83 and modern) then
        V.push(v,i32(-V.pop(v,'i')),'i');return true,true
    elseif (op==85 and not modern) or (op==84 and modern) then
        local n=V.pop(v,'f')
        if modern then n=-n else temp.f=n;temp.u=(-tonumber(temp.u))%4294967296;n=readWord(temp,'f') end
        V.push(v,n,'f');return true,true
    elseif op==81 then
        local angle,radius
        if modern then angle=V.normalize(V.read(v,a[3],'f'));radius=V.read(v,a[4],'f')
        else radius=V.read(v,a[4],'f');angle=V.normalize(V.read(v,a[3],'f')) end
        V.write(v,a[1],math.cos(angle)*radius,'f');V.write(v,a[2],math.sin(angle)*radius,'f')
    elseif op==82 then V.write(v,a[1],V.normalize(V.read(v,a[1],'f')),'f')
    elseif (op==86 and not modern) or (modern and (op==85 or op==86)) then
        local x,y=V.read(v,a[2],'f'),V.read(v,a[3],'f')
        local square=modern and V.f32(V.f32(x*x)+V.f32(y*y)) or V.f32(x*x+y*y)
        V.write(v,a[1],modern and op==86 and math.sqrt(square) or square,'f')
    elseif op==87 then
        local x1,y1,x2,y2
        if modern then
            x1=V.read(v,a[2],'f');y1=V.read(v,a[3],'f');x2=V.read(v,a[4],'f');y2=V.read(v,a[5],'f')
        else
            local first=v.data.game==11 and 1 or 2
            x2=V.read(v,a[first+2],'f');y2=V.read(v,a[first+3],'f')
            y1=V.read(v,a[first+1],'f');x1=V.read(v,a[first],'f')
        end
        V.write(v,a[1],math.atan2(V.f32(y2-y1),V.f32(x2-x1)),'f')
    elseif op==89 and v.data.game~=11 then
        local current,target=V.read(v,a[2],'f'),V.read(v,a[3],'f')
        local difference=target-current
        if modern then difference=V.f32(difference) end
        if difference>pi then difference=target-(modern and V.f32(current+tau) or current+tau)
        elseif -difference>pi then difference=target-(modern and V.f32(current-tau) or current-tau) end
        V.write(v,a[1],difference,'f')
    elseif op==90 and modern then
        local x,y=V.read(v,a[3],'f'),V.read(v,a[4],'f')
        local angle=V.normalize(V.read(v,a[5],'f'))
        local s,c=V.f32(math.sin(angle)),V.f32(math.cos(angle))
        V.write(v,a[1],V.f32(x*c)-V.f32(y*s),'f');V.write(v,a[2],V.f32(y*c)+V.f32(x*s),'f')
    elseif modern and(op==91 or op==92)then
        local slot=V.read(v,a[1],'i');assert(slot>=0 and slot<=7,'TH16 ECL变量插值槽越界')
        local curve=floatCurves(v)[slot];local I,T=floatModules();v.float_destinations[slot]=a[2]
        I.step(curve,interpolationScale(v,delta))
        curve.duration,curve.mode=V.read(v,a[3],'i'),V.read(v,a[4],'i')
        local initial,goal=V.read(v,a[5],'f'),V.read(v,a[6],'f');curve.initial[1],curve.goal[1]=initial,goal
        V.write(v,a[2],initial,'f')
        curve.bezier_1[1]=op==92 and V.read(v,a[7],'f')or 0;curve.bezier_2[1]=op==92 and V.read(v,a[8],'f')or 0
        T.reset(curve.time)
    elseif op==93 and modern then
        local low,high=V.read(v,a[3],'f'),V.read(v,a[4],'f')
        local angle=V.read(v,{var=-9998,type='f'},'f');local random=V.read(v,{var=-9987,type='f'},'f')
        local radius=V.f32(V.f32(random*V.f32(high-low))+low)
        V.write(v,a[1],math.cos(angle)*radius,'f');V.write(v,a[2],math.sin(angle)*radius,'f')
    else return false end
    return true,false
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
        if row.time>v.time then v.time=V.f32(v.time+(delta or 1));stepFloatCurves(v,delta);return true end
        local op,a=row.op,row.args
        local advance=true
        local cleanup=v.data.game==16 and (row.stack_refs or 0) or 0
        if bit.band(row.mask,v.difficulty)~=0 then
            if op==0 or v.data.game==16 and(op==22 or op==30 or op==31)then
            elseif op==1 then v.done=true;return false
            elseif op==10 then
                deallocate(v)
                local saved=table.remove(v.calls)
                if not saved then v.done=true;return false end
                v.program,v.name,v.pc,v.time,v.top=saved.program,saved.name,saved.pc,saved.time,saved.top
                advance=false
            elseif op==11 then call(v,a);advance=false;cleanup=0
            elseif op==15 or op==16 then spawn(v,a,op==16);cleanup=0
            elseif op>=17 and op<=20 then
                local target=thread(v,V.read(v,a[1],'i'))
                if target then
                    if op==17 then target.done=true
                    elseif op==18 then target.flags=bit.bor(target.flags,1)
                    elseif op==19 then target.flags=bit.band(target.flags,bit.bnot(1))
                    else target.thread_value=V.read(v,a[2],'i') end
                end
            elseif op==21 then
                local node=assert(v.manager,'ECL异步指令必须使用线程调度器').head.next
                while node do node.vm.done=true;node=node.next end
                cleanup=0
            elseif op==12 or op==13 or op==14 then
                local take=op==12
                if op~=12 then local n=V.pop(v,'i');take=op==13 and n==0 or op==14 and n~=0 end
                if take then v.pc=assert(a[1].target);v.time=V.f32(a[2].value);advance=false;cleanup=0 end
            elseif op==40 then allocate(v,V.read(v,a[1],'i'))
            elseif op==41 then deallocate(v)
            elseif op==42 or op==44 then
                local kind=op==42 and 'i' or 'f';V.push(v,V.read(v,a[1],kind,true),kind);cleanup=0
            elseif op==43 or op==45 then
                local kind=op==43 and 'i' or 'f';V.write(v,a[1],V.pop(v,kind),kind);cleanup=0
            elseif (op>=50 and op<=70) or (op>=73 and op<=77) then binary(v,op);cleanup=0
            elseif op==71 or op==72 then V.push(v,V.pop(v,op==71 and 'i' or 'f')==0 and 1 or 0,'i');cleanup=0
            elseif op==78 then local n=V.read(v,a[1],'i');V.write(v,a[1],i32(n-1),'i');V.push(v,n,'i');cleanup=0
            elseif (op==83 and v.data.game~=16) or ((op==23 or op==24) and v.data.game==16) then
                local n=V.read(v,a[1],op==24 and 'f' or 'i');v.time=V.f32(v.time-n)
            else
                local handled,noCleanup=mathCommand(v,op,a,delta)
                if handled then if noCleanup then cleanup=0 end
                else
                    assert(v.host.command,'ECL对象执行接口缺失：'..v.data.game..'/'..op)
                    local result=v.host.command(v,row)
                    assert(result==true or result=='yield','未实现的ECL对象指令：'..v.data.game..'/'..op)
                    if result=='yield' then stepFloatCurves(v,delta);return true end
                end
            end
            if cleanup~=0 then
                assert(cleanup%4==0 and v.top>=cleanup/4,'ECL指令栈引用回收越界')
                v.top=v.top-cleanup/4
            end
        end
        if v.done then return false end
        if advance then v.pc=v.pc+1 end
    end
    error('ECL同帧指令未收敛：'..v.data.game..'/'..v.name)
end
return V
