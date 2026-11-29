-- 快照在同轮发弹中保持稳定；删除即时使旧节点失效，后续查询仍按出生序。
local previous=lstg
lstg=nil;local legacy=dofile('mod/GAME/ports/binding_index.lua')
lstg={AndroidObjectAccess=true};local B=dofile('mod/GAME/ports/binding_index.lua')
lstg=previous
local bucket=B.new()
local objects={}
for _,serial in ipairs({4,1,3,2}) do
    local b,s={},{serial=serial};objects[serial]=b;B.add(bucket,b,s)
end
local first=B.snapshot(bucket)
for i=1,4 do assert(first[i][2].serial==i) end
assert(B.snapshot(bucket)==first,'缓存命中重新创建快照')
local fifth={};B.add(bucket,fifth,{serial=5})
assert(#first==4,'同轮发弹的快照被新节点扩张')
local second=B.snapshot(bucket);assert(second~=first and #second==5)
B.remove(bucket,objects[2]);assert(first[2][1]==false and second[2][1]==false,'旧快照仍持有已删除对象')
local third=B.snapshot(bucket)
for i,serial in ipairs({1,3,4,5}) do assert(third[i][2].serial==serial) end
for i=6,300 do local b={};objects[i]=b;B.add(bucket,b,{serial=i}) end
for i=6,270 do B.remove(bucket,objects[i]) end
local compacted=B.snapshot(bucket)
assert(#compacted==34 and bucket.count==34,'压缩丢失活节点')
for i=2,#compacted do assert(compacted[i-1][2].serial<compacted[i][2].serial) end
local util,bit=require('jit.util'),require('bit')
local f=assert(io.open('android/.cache/LuaJIT-c4b1e2f73a2e10fbcc637fcec474f639c38daafe/src/lj_bc.h'))
local code=f:read('*a');f:close();code=code:match('#define BCDEF(.-)typedef enum')
local index,uclo=0
for name in code:gmatch('_%((%w+),') do if name=='UCLO' then uclo=index end;index=index+1 end
assert(uclo,'未读取锁定 LuaJIT 字节码表')
for i=1,util.funcinfo(B.snapshot).bytecodes-1 do
    local bc=util.funcbc(B.snapshot,i)
    assert(bit.band(bc,255)~=uclo,'快照热路径仍有 UCLO')
end
local old=legacy.new();local b={}
legacy.add(old,b,{serial=1});local first=legacy.snapshot(old)
assert(legacy.snapshot(old)==first and first[1][1]==b,'桌面快照路径改变')
legacy.remove(old,b);assert(#legacy.snapshot(old)==0 and first[1][1]==false)
local hasClose=false
for i=1,util.funcinfo(legacy.snapshot).bytecodes-1 do
    hasClose=hasClose or bit.band(util.funcbc(legacy.snapshot,i),255)==uclo
end
assert(hasClose,'桌面原函数被替换')
print('PASS 绑定快照顺序、缓存、同轮发弹、删除、压缩与 JIT 字节码')
