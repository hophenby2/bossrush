-- Basic.cs:1448、Basic_zi.cs:358 的 Destroy 延迟到 FixedUpdate 结束。
-- 用实际 EXA/boss1/1 验证 1 tick 发射器，而不是构造一个空运行夹具。
arg={'th38-emitter-end-tick'}
local f=assert(io.open('tools/check_stage.lua'));local src=f:read('*a');f:close()
assert(loadstring(src:sub(1,assert(src:find('if path == "--all" then',1,true))-1)))()
local R=dofile('mod/GAME/th38/runtime.lua')
local c=R.controller({_live=true,x=0,y=100,hp=15000},'EXA/boss1/1')
local births={}
for tick=0,2999 do
    R.step(c)
    for _,s in ipairs(c.entities)do
        if s.birth==c.time and s.kind=='bullet' then
            if s.shape==22 then births[#births+1]={tick=tick,collision=s.collision} end
        end
    end
end
-- 实际预警母体在 570 tick 发导弹，副本 birth=571，120 tick 后开启核弹。
assert(#births>=3,'实际卡片未生成核弹本体')
assert(births[1].tick==691 and births[2].tick==691 and births[3].tick==691,'第一轮核弹触发时刻不符')
assert(births[1].collision and births[2].collision and not births[3].collision,'两颗攻击核弹与一颗子发弹母体的判定属性不符')
R.clear(c)
assert(R.bulletCount==0 and #c.entities==0 and #c.emitters==0,'清场后仍有绑定或弹池残留')
print('PASS 雪兔女武神：结束 tick 单发、691 tick 核弹、攻击/母体分离、清场回收')
