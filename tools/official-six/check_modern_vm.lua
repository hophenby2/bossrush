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
        row(11,literal('Helper','s'),variable(0,'i','SS'),literal(3,'i','Sf')),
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
