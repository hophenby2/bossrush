local factory=dofile('mod/GAME/ports/reverse_list.lua')
local function run(optimized,seed)
    local state=seed
    local function rand(n) state=(state*48271)%2147483647;return state%n+1 end
    local rows={};local births=0
    local function spawn(n)
        for i=1,n do births=births+1;rows[#rows+1]={id=births,live=true,steps=0} end
    end
    spawn(150)
    local log={}
    local function valid(o)return o and o.live end
    local function update(o)
        -- 回调观察数组的内容、顺序和长度，再按原生事件风格生成/移除对象。
        local view={};for i,v in ipairs(rows)do view[i]=v.id..':'..tostring(v.live) end
        log[#log+1]=o.id..'['..table.concat(view,',')..']'
        o.steps=o.steps+1
        if rand(7)==1 then o.live=false end
        if rand(4)==1 then spawn(rand(3)) end
        if rand(8)==1 then for _,v in ipairs(rows)do if v.id%rand(11)==0 then v.live=false end end end
    end
    local each=optimized and factory(valid,update) or function(list)
        for i=#list,1,-1 do if valid(list[i])then update(list[i])else table.remove(list,i)end end
    end
    for frame=1,25 do
        if frame%6==0 then for _,o in ipairs(rows)do o.live=false end;spawn(70) end
        each(rows)
    end
    for _,o in ipairs(rows)do log[#log+1]=o.id..':'..o.steps..':'..tostring(o.live)end
    return table.concat(log,'\n')
end
for seed=1,12 do assert(run(false,seed)==run(true,seed),'反序回调或新生时机改变：'..seed)end
local function benchmark(optimized)
    local valid=function(o)return o.live end
    local update=function()end
    local each=optimized and factory(valid,update) or function(list)
        for i=#list,1,-1 do if valid(list[i])then update(list[i])else table.remove(list,i)end end
    end
    local elapsed=0
    for round=1,50 do
        local list={};for i=1,6000 do list[i]={live=i>4000} end
        local start=os.clock();each(list);elapsed=elapsed+os.clock()-start;assert(#list==2000)
    end
    return elapsed*1000
end
print(('PASS 夏夜祭反序清理：12轮完整回调可见数组/事件相同；本机批量删除 %.2f→%.2fms，非安卓FPS'):format(benchmark(false),benchmark(true)))
