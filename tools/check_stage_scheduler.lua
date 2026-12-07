-- 对照真实Ltask检查离线调度器的帧间隔，防止高频发弹被采样器放慢。
arg[1] = 'scheduler-regression'
local f = assert(io.open('tools/check_stage.lua', 'rb'))
local source = f:read('*a'); f:close()
local stop = assert(source:find('if path == "--all" then', 1, true))
local stub = assert(loadstring(source:sub(1, stop - 1) .. '\nreturn {task=task,step=step_tasks}'))()
local patterns = {{1,1,1,1}, {5,5,5}, {10,10}, {0,-2,0.9,1,5,0,10}}
local function observe(api, step, waits)
    local owner, stamps = {}, {}
    local now = 0
    api.New(owner, function()
        stamps[#stamps+1] = now
        for _, delay in ipairs(waits) do
            api.Wait(delay)
            stamps[#stamps+1] = now
        end
    end)
    for frame = 1, 80 do now=frame;step(owner) end
    return table.concat(stamps, ',')
end
local got = {}
for i, waits in ipairs(patterns) do got[i]=observe(stub.task, stub.step, waits) end
dofile('THlib/lib/Ltask.lua')
for i, waits in ipairs(patterns) do
    local expected=observe(task, task.Do, waits)
    assert(got[i]==expected, ('Wait间隔不一致：桩件%s / 引擎%s'):format(got[i],expected))
    print('OK Wait序列 '..got[i])
end
assert(got[1]=='1,2,3,4,5')
assert(got[2]=='1,6,11,16')
assert(got[3]=='1,11,21')
print('OK 离线等待时序与真实Ltask一致')
