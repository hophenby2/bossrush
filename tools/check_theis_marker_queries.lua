-- 执行原作星弹/标记构造器及真实协程，对照逐帧事件，不复制一份近似弹幕。
local function read(path)
    local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s
end
local source=read('mod/GAME/ports/theis/EISlib/stage/stage3/bossC/bossC.lua')
local names={
    'stage_3_boss_marisa_Spell2_star1_bullet',
    'stage_3_boss_marisa_Spell2_star1_HL_bullet_HL',
    'stage_3_boss_yuyuko_Spell2_starbutterfly_bullet1',
}
local ends={
    '_editor_class["stage_3_boss_marisa_Spell2_star1_bullet_slave"] =',
    '_editor_tasks["stage_3_boss_marisa_Spell2_star1_HL_bullet_bullettask"] =',
    '_editor_class["stage_3_boss_yuyuko_Spell2_starbutterfly_effect"] =',
}
local function run(optimized,difficulty,variant)
    local tick=0;local live,trace={},{};local visits=0
    local E=setmetatable({_editor_class={},_editor_tasks={},_infinite=2147483647,
        GROUP_INDES=12,COLOR_DEEP_BLUE=5,COLOR_BLUE=6,MOVE_DECEL=2,MODE_SET=0,
        player={x=0,y=-176},difficulty=difficulty},{__index=_G})
    E._G=E
    E.Class=function() return {} end
    E.bullet={init=function(o) o.group=12 end}
    E._object={set_color=function() end}
    E.sin=function(a)return math.sin(a*math.pi/180)end
    E.cos=function(a)return math.cos(a*math.pi/180)end
    E.SetV2=function(o,v,a)o.vx,o.vy=v*E.cos(a),v*E.sin(a)end
    E.Dist=function(a,b)return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)end
    E.Angle=function(a,b)return math.deg(math.atan2(b.y-a.y,b.x-a.x))end
    E.IsValid=function(o)return o._live end
    E.ObjList=function(group)
        local i=0
        return function()
            i=i+1
            while live[i] and (not live[i]._live or live[i].group~=group) do i=i+1 end
            if live[i] then visits=visits+1;return i,live[i] end
        end
    end
    local function event(kind,...)
        local row={tick,kind}
        for _,v in ipairs({...}) do row[#row+1]=type(v)=='number' and ('%.9f'):format(v) or tostring(v) end
        trace[#trace+1]=table.concat(row,',')
    end
    E.PlaySound=function(name)event('sound',name)end
    E._connect=function()end
    E._del=function(o)o._live=false;event('delete',o.name)end
    E.ex={SmoothSetValueTo=function()end}
    setfenv(assert(loadfile('mod/GAME/ports/theis/src/core/task.lua')),E)()
    E.task._Wait=E.task.Wait
    E.task.MoveTo=function(_,_,frames)E.task.Wait(frames)end
    E.stg={butterfly=1,newBulletStraight=function(...)event('straight',...);return{}end}
    E.egg={AddSimStrChV=function(_,...)event('motion',...)end}
    for i,name in ipairs(names) do
        local a=assert(source:find('_editor_class["'..name..'"] =',1,true))
        local b=assert(source:find(ends[i],a,true))
        setfenv(assert(loadstring(source:sub(a,b-1),'@实际星蝶构造器')),E)()
        E._editor_class[name].name=name
    end
    E._editor_class.stage_3_boss_marisa_Spell2_star1_bullet_slave={name='slave'}
    E.New=function(class,...)
        local o={class=class,name=class.name,_live=true,x=0,y=0,rot=0,vx=0,vy=0,colli=true,bound=true}
        live[#live+1]=o
        if class.init then class.init(o,...) else
            local x,y=...;o.x,o.y=x,y;event('child',x,y)
        end
        return o
    end
    local index=dofile('mod/GAME/ports/theis_marker_queries.lua')(E)
    index.setEnabled(optimized)
    for i=1,1000 do live[#live+1]={_live=true,group=12,x=i,y=i} end
    local kind=difficulty<3 and 1 or 2
    local star=E.New(E._editor_class[names[kind]],0,0,difficulty,1,1,0,0,0)
    local other=E.New(E._editor_class[names[kind]],0,0,difficulty,1,1,0,0,0)
    local markerClass=E._editor_class[names[3]]
    local marker;local hitTick=difficulty<3 and 185 or 125
    local flag=difficulty<3 and 'starbutterflysignen' or 'starbutterflysignhl'
    for frame=1,400 do
        tick=frame
        if frame==hitTick-55 then marker=E.New(markerClass,0,0,difficulty,1,1,0,0,0) end
        if marker then
            marker.x,marker.y=star.x+16,star.y
            if frame==hitTick-20 then marker.group=0 end
            if frame==hitTick-15 then marker.group=12;marker[flag]=0 end
            if frame==hitTick-10 then marker[flag]=1 end
            if frame>=hitTick then marker.x=star.x+15.999 end
            if variant=='late' and frame==hitTick then marker._live=false end
            -- 与原ObjList一样，尚未回收的待删除对象仍在组中。
            if variant=='pending' and frame==hitTick then marker.status='del' end
        end
        local n=#live
        for i=1001,n do
            local o=live[i]
            if o._live then
                E.task.Do(o)
                o.x,o.y=o.x+(o.vx or 0),o.y+(o.vy or 0)
                o.rot=o.rot+(o.omiga or 0)
            end
            if variant=='late' and frame==hitTick and o==star then
                local late=E.New(markerClass,other.x,other.y,difficulty,1,1,0,0,0)
                late[flag]=1
            end
        end
    end
    assert(#trace>0 and E.lasttask,'内部协程丢失作品环境的全局写入')
    -- 索引只作用于两种星弹的构造器内部，其他原作全组查询保持原样。
    local count=0;for _,o in E.ObjList(12)do count=count+1 end
    assert(count>=1000)
    -- 同一作品退场后不保留旧卡标记；下一次新建标记正常登记。
    index.clear()
    local fresh=E.New(markerClass,0,0,difficulty,1,1,0,0,0);fresh[flag]=1
    assert(fresh._live)
    return table.concat(trace,'\n'),visits-count
end
for _,difficulty in ipairs({1,2,3,4}) do for _,variant in ipairs({'normal','late','pending'})do
    local old,visits=run(false,difficulty,variant)
    local new,optimizedVisits=run(true,difficulty,variant)
    assert(old==new,'星蝶事件时序不同：'..difficulty..'/'..variant)
    assert(visits>20000 and optimizedVisits==0,'未移除逐星整组扫描')
    print(('PASS 难度%d/%s：完整原协程事件相同，整组候选 %d → %d'):format(difficulty,variant,visits,optimizedVisits))
end end
