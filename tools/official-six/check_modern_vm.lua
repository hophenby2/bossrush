-- 只验证三作共用栈/调用/掩码/等待语义；不以这些检查代替对象和画面的验收。
local V=dofile('mod/GAME/original/modern_vm.lua')
local function literal(n,t,cast) return {value=n,type=t or 'i',cast=cast} end
local function variable(n,t,cast) return {var=n,type=t or 'i',cast=cast} end
local function row(op,...)
    return {op=op,args={...},time=0,mask=255}
end
local function run(game)
    local data={game=game,programs={}}
    local P=data.programs
    P.Main={row(40,literal(8)),row(42,literal(10)),row(43,variable(0)),
        row(11,literal('Helper','s'),variable(0,'i','SS'),literal(3,'i','fS')),
        row(900,variable(0)),row(game==16 and 23 or 83,literal(2)),row(901),row(10)}
    P.Helper={row(40,literal(8)),row(900,variable(0),variable(4,'f')),
        row(11,literal('Leaf','s'),variable(0,'i','SS')),row(900,variable(0),variable(4,'f')),row(10)}
    P.Leaf={row(40,literal(4)),row(42,variable(0)),row(42,literal(2)),row(50),row(43,variable(0)),row(900,variable(0)),row(10)}
    local events={}
    local host={difficulty=8,command=function(v,r)
        local e={r.op}
        for _,a in ipairs(r.args) do e[#e+1]=V.read(v,a) end
        events[#events+1]=e;return true
    end}
    local vm=V.new(data,'Main',host)
    V.tick(vm)
    assert(#events==4 and not vm.done)
    assert(events[1][2]==10 and events[1][3]==3)
    assert(events[2][2]==12)
    assert(events[3][2]==10 and events[3][3]==3)
    assert(events[4][2]==10,'调用返回后不能覆盖调用者局部变量')
    V.tick(vm);assert(#events==4)
    V.tick(vm);assert(#events==5 and vm.done)
    P.Main={row(40,literal(8)),row(42,literal(1065353216)),row(43,variable(0)),row(900,variable(0,'f')),row(10)}
    events={};vm=V.new(data,'Main',host);V.tick(vm)
    assert(events[1][2]==1,'局部变量须保留原始word重解释语义')
    P.Main={row(40,literal(4)),row(42,literal(-2147483648)),row(42,literal(3)),row(54),row(43,variable(0)),row(900,variable(0)),row(10)}
    events={};vm=V.new(data,'Main',host);V.tick(vm)
    assert(events[1][2]==-2147483648,'32位乘法溢出必须按word回绕')
    local masked=row(900,literal(999));masked.mask=1
    P.Main={row(40,literal(4)),masked,row(42,literal(-7)),row(42,literal(3)),row(58),row(43,variable(0)),row(900,variable(0)),row(10)}
    events={};vm=V.new(data,'Main',host);V.tick(vm)
    assert(#events==1 and events[1][2]==-1,'难度掩码或C++负数取余不一致')
    -- 跳转使用源程序内的指令序号，保持跳转目标的独立时间。
    P.Main={row(40,literal(4)),row(42,literal(0)),row(13,{target=5},literal(3)),row(900,literal(999)),row(900,literal(5)),row(10)}
    events={};vm=V.new(data,'Main',host);V.tick(vm)
    assert(#events==1 and events[1][2]==5 and vm.done)
    P.Main={row(40,literal(4)),row(999)}
    vm=V.new(data,'Main',{})
    assert(not pcall(V.tick,vm),'未实现的对象指令必须报错')
    print('th'..game..' 栈、调用、word重解释、等待、掩码及整数语义通过')
end
for _,game in ipairs({11,12,16}) do run(game) end

-- TH16区别于TH11/12：普通参数窥栈，指令头指定统一回收字节数；调用和push才按值弹栈。
do
    local observe=row(910,variable(-1),variable(-2),variable(-1));observe.stack_refs=16
    local wait=row(23,variable(-1));wait.stack_refs=8
    local data={game=16,programs={Main={row(40,literal(0)),row(42,literal(10)),row(42,literal(20)),
        observe,row(42,literal(2)),wait,row(911),row(42,literal(7)),row(42,literal(9)),
        row(11,literal('Child','s'),variable(-1,'i','SS'),variable(-1,'i','SS')),row(912),row(10)},
        Child={row(40,literal(8)),row(913,variable(0),variable(4)),row(10)}}}
    local events={}
    local host={command=function(v,r)
        local e={op=r.op,top=v.top,frame=v.frame}
        for _,a in ipairs(r.args) do e[#e+1]=V.read(v,a) end
        events[#events+1]=e;return true
    end}
    local v=V.new(data,'Main',host)
    V.tick(v)
    assert(#events==1 and events[1][1]==20 and events[1][2]==10 and events[1][3]==20)
    assert(v.top==v.frame+1,'TH16等待没有按头部回收栈引用')
    V.tick(v);assert(#events==1)
    V.tick(v)
    assert(v.done and #events==4)
    assert(events[3].op==913 and events[3][1]==9 and events[3][2]==7)
    assert(events[4].op==912 and events[4].top==events[2].top,'TH16返回没有恢复参数弹出后的栈顶')
    print('th16 观察式栈引用、批量回收和扩展调用帧通过')
end

-- 调用帧布局和参数消费不能由共用的返回表掩盖；宿主可直接读取这些原作字节位置。
for _,game in ipairs({11,12,16}) do
    local data={game=game,programs={Main={row(40,literal(0)),row(42,literal(7)),row(42,literal(9)),
        row(11,literal('Child','s'),variable(-1,'i','SS'),variable(-1,'i','SS')),row(914),row(10)},
        Child={row(40,literal(8)),row(913,variable(0),variable(4)),row(10)}}}
    local events={}
    local v=V.new(data,'Main',{command=function(v,r)
        local e={op=r.op,top=v.top,frame=v.frame}
        for _,a in ipairs(r.args) do e[#e+1]=V.read(v,a) end
        events[#events+1]=e;return true
    end})
    V.tick(v)
    local initial=game==11 and 3 or game==12 and 4 or 5
    local metadata=game==11 and 2 or game==12 and 3 or 4
    assert(events[1][1]==9 and events[1][2]==7)
    assert(events[1].frame==initial+1+4+metadata,'调用帧元数据长度不同：'..game)
    assert(events[2].top==initial+1+(game==11 and 4 or 0),'返回时的表达式栈顶不同：'..game)
end
print('三作独立调用帧布局与参数消费通过')

-- 原生链表顺序：主线程先运行，子线程逆创建顺序，下帧首次运行；结束主线程会中止本次更新。
for _,game in ipairs({11,12,16}) do
    local wait=game==16 and 23 or 83
    local data={game=game,programs={}}
    data.programs.Main={row(40,literal(0)),row(16,literal('Worker','s'),literal(1),literal(1,'i','SS')),
        row(16,literal('Worker','s'),literal(2),literal(2,'i','SS')),row(wait,literal(2)),
        row(18,literal(1)),row(20,literal(1),literal(77)),row(17,literal(2)),row(wait,literal(2)),
        row(19,literal(1)),row(21),row(wait,literal(1)),row(10)}
    data.programs.Worker={row(40,literal(4)),row(900,variable(0)),row(wait,literal(1)),
        row(15,literal('Leaf','s'),variable(0,'i','SS')),row(901,variable(0)),row(wait,literal(1)),
        row(12,{target=2},literal(0))}
    data.programs.Leaf={row(40,literal(4)),row(902,variable(0)),row(10)}
    local events,tick={},0
    local manager=V.start(data,'Main',{command=function(v,r)
        events[#events+1]={tick=tick,op=r.op,id=v.id,flag=v.flags,value=v.thread_value,arg=V.read(v,r.args[1])};return true
    end})
    for t=1,6 do tick=t;V.step(manager) end
    assert(manager.done)
    assert(events[1].tick==2 and events[1].arg==2 and events[2].tick==2 and events[2].arg==1)
    assert(events[3].tick==3 and events[3].arg==1 and events[3].op==901)
    assert(events[3].flag==1 and events[3].value==77,'线程标记与自定义字段没有同步')
    assert(events[4].tick==4 and events[4].op==902 and events[4].arg==1)
    assert(events[5].tick==4 and events[5].op==900 and events[5].arg==1)
    assert(#events==5,'停止异步后不应再运行子线程')
end
print('三作异步首帧、链表顺序、取消与主线程结束通过')

for _,game in ipairs({11,12,16}) do
    local out={}
    local function observe(v,r)
        for _,a in ipairs(r.args) do out[#out+1]=V.read(v,a) end;return true
    end
    local atan=game==11 and {variable(0,'f'),literal(0,'f'),literal(0,'f'),literal(1,'f')}
        or {variable(0,'f'),literal(0,'f'),literal(0,'f'),literal(0,'f'),literal(1,'f')}
    local program={row(40,literal(8)),row(42,literal(7)),row(game==16 and 83 or 84),row(43,variable(4)),
        row(44,literal(.75,'f')),row(game==16 and 84 or 85),row(45,variable(0,'f')),row(915,variable(0,'f'),variable(4))}
    program[#program+1]=row(44,literal(0,'f'));program[#program+1]=row(45,variable(0,'f'))
    program[#program+1]={op=87,args=atan,mask=255,time=0}
    program[#program+1]=row(915,variable(0,'f'))
    program[#program+1]=row(game==16 and 85 or 86,variable(0,'f'),literal(3,'f'),literal(4,'f'))
    program[#program+1]=row(915,variable(0,'f'))
    program[#program+1]=row(44,literal(.5,'f'));program[#program+1]=row(79)
    program[#program+1]=row(45,variable(0,'f'));program[#program+1]=row(915,variable(0,'f'));program[#program+1]=row(10)
    local v=V.new({game=game,programs={Main=program}},'Main',{command=observe})
    V.tick(v)
    if game==16 then assert(out[1]==-.75) else assert(out[1]~= -.75 and out[1]<0,'TH11/12浮点负号是原始word取负') end
    assert(out[2]==-7 and out[3]==V.f32(math.pi/2) and out[4]==25 and out[5]==V.f32(math.sin(.5)))
end
assert(V.normalize(V.f32(1000))>math.pi,'角度归一化必须保留原作34次修正上限')
print('三作负号、角度、距离与三角函数差异通过')
-- thtk的转换标记以目标类型开头；原始if描述符是_fS，不能把整数word直接当float。
for _,game in ipairs({11,12,16})do
 local data={game=game,programs={Main={row(40,literal(0)),row(15,literal('Child','s'),literal(-96,'i','fS'),literal(9.75,'f','Sf')),row(game==16 and 23 or 83,literal(3)),row(916),row(10)},
  Child={row(40,literal(8)),row(917,variable(0,'f'),variable(4)),row(10)}}}
 local seen
 local manager=V.start(data,'Main',{command=function(v,r)if r.op==917 then seen={V.read(v,r.args[1]),V.read(v,r.args[2])}end;return true end})
 V.step(manager);V.step(manager);assert(seen and seen[1]==-96 and seen[2]==9,'调用类型转换方向错误：'..game)
 local vm=V.new(data,'Main',{});local n=V.read(vm,{bits=4294967295,type='f'},'f');assert(type(n)=='number'and n~=n,'负NaN碰撞了LuaJIT的nil标签')
end
print('三作调用转换方向与ARM64负NaN读取通过')
-- 普通TH16栈窥视与旧版word负号也须规范化负NaN，不能在ARM64装箱成nil。
do
 local vm=V.new({game=16,programs={Main={}}},'Main',{})
 local n=V.read(vm,{bits=4294967295,type='f'},'f');V.push(vm,n,'f')
 local peek=V.read(vm,variable(-1,'f'));assert(type(peek)=='number'and peek~=peek)
end
for _,game in ipairs({11,12})do
 local seen
 local data={game=game,programs={Main={row(44,{bits=4194304,type='f'}),row(85),row(918,variable(-1,'f')),row(10)}}}
 local vm=V.new(data,'Main',{command=function(v,r)seen=V.read(v,r.args[1]);return true end});V.tick(vm)
 assert(type(seen)=='number'and seen~=seen,'word负号生成的负NaN不能成为nil')
end
print('TH16栈窥视与TH11/12 word负号生成负NaN通过')
-- 与TH12 1.00b原始468E20在x86解释器中的连续读取核对：未识别tag不转换；
-- 第三次空栈返回参数下标的种子word。不是给未实现变量提供默认值。
do
 local vm=V.new({game=12,programs={Main={}}},'Main',{})
 vm.memory[0].i,vm.memory[1].i,vm.memory[2].i,vm.memory[3].i=105,156,6,0;vm.top=4
 local a=variable(-1,'i')
 assert(V.argument(vm,a,'i',2)==0 and V.argument(vm,a,'i',2)==156 and V.argument(vm,a,'i',2)==1 and vm.top==0)
end
print('TH12原始参数重复弹栈、未知tag及空栈种子通过')
-- 天空璋正式main含调试跳转声明；发布版22/30/31不读取参数、不调用宿主。
do
 local program={row(22,variable(-9999,'f'),literal('DebugOnly','s')),row(30,variable(-9999,'f')),row(31,variable(-10000)),row(1)}
 local host={command=function()error('发布版调试声明不能进入对象宿主')end,read_global=function()error('发布版调试声明不能消费随机数')end}
 local manager=V.start({game=16,programs={Main=program}},'Main',host)
 assert(not V.step(manager)and manager.main.pc==4)
end
print('TH16发布版调试声明与参数/RNG隔离通过')
