-- 真实144弹幕及可选难题一647/649 + Android C/FFI绑定；不等同于手机运行实测。
local directory,mode,output,traceMode=assert(arg[1]),assert(arg[2]),assert(arg[3]),arg[4]=='trace'
local bindingOverride=arg[5]~='' and arg[5] or nil
local protection,playerY,sweepCount=tonumber(arg[6]) or 120,tonumber(arg[7]) or -180,arg[8]=='sweep-count'
local drawBackend=arg[9]
local drawEnabled=drawBackend=='old' or drawBackend=='attached'
local runtimeOverride=arg[10]~='' and arg[10] or nil
local sourceOrder=arg[11]=='source'
local hard1=arg[12]=='hard1'
local sampleMode=arg[13]=='sample'
local captureDraws=arg[14]=='capture'
local frameCount=hard1 and 2400 or 1800
require('jit.opt').start(3,'maxtrace=8192','maxside=1024','maxmcode=16384')
local f=assert(io.open('tools/check_stage.lua'));local source=f:read('*a');f:close()
arg={'th39-object-access'}
local popen=io.popen;io.popen=function()return nil end
assert(loadstring(source:sub(1,assert(source:find('if path == "--all" then',1,true))-1)))()
io.popen=popen
assert(loadfile('android/lua/sub_math.lua'))()(function(k,v) _G[k],lstg[k]=v,v end)
local native=assert(package.loadlib(directory..'/android_object_fixture.dll','luaopen_android_object_fixture'))()
if captureDraws then assert(native.CaptureDraws,'绘制对照需要重建夹具');native.CaptureDraws(true)end
local fast={}
assert(loadfile('android/lua/object_access.lua'))()(native,function(k,v) fast[k]=v end)
local api=mode=='ffi' and fast or native
local objectTable=native.AndroidObjectAccess()
objectTable.mt.__index,objectTable.mt.__newindex=api.GetAttr,api.SetAttr
GetAttr,SetAttr,IsValid=api.GetAttr,api.SetAttr,api.IsValid
lstg.AndroidProjectBullet=api.AndroidProjectBullet
lstg.AndroidObjectAccess=mode=='ffi' and native.AndroidObjectAccess or nil
if drawEnabled then
    FindResSprite=native.FindSprite
    lstg.AndroidRenderObjectSprite=native.AndroidRenderObjectSprite
    lstg.AndroidRenderAttachedSprite=drawBackend=='attached' and fast.AndroidRenderAttachedSprite or nil
    lstg.SetSourceDrawOrder=sourceOrder and native.SetSourceDrawOrder or nil
    lstg.CreateSourceDrawGroup=sourceOrder and native.CreateSourceDrawGroup or nil
end
local objects,free,nextID={}, {},0
local function allocate(reuse)
    local id=table.remove(free)
    if not id then id=nextID;nextID=nextID+1 end
    local b=native.MakeObject(id,reuse)
    if reuse then assert(b==reuse,'夹具不支持复用对象表，请重新构建')end
    b._live=true;objects[#objects+1]=b
    return b
end
New=function(class,...)
    local b=allocate();b.class=class
    if class.init then class.init(b,...) end
    return b
end
object.RawDel=function(b) b._live=false end
local hits=0
player=allocate();player.x,player.y,player.protect=0,playerY,protection;cheat=false
player.a,player.b,player.colli=.5,.5,true
player.class={colli=function() hits=hits+1 end} -- 只记录命中，避免诊断过程中死亡改变弹幕输入。
local host=allocate();host.x,host.y,host.hp=0,100,10000
local originalDofile=dofile
if bindingOverride then dofile=function(path)
    if path=='mod/GAME/ports/binding_index.lua' then return originalDofile(bindingOverride) end
    return originalDofile(path)
end end
if hard1 then
    AfterFrame=function()end
    lstg.AndroidNewSourceObjectFromTable=function(class,reuse,...)
        local b=allocate(reuse);b.class=class
        if class.init then class.init(b,...)end
        return b
    end
end
local R=dofile(runtimeOverride or 'mod/GAME/th39/runtime.lua');R.sound=function() end
dofile=originalDofile
local sweepCalls=0
if sweepCount then
    local sweep=R.sweptHit
    R.sweptHit=function(...) sweepCalls=sweepCalls+1;return sweep(...) end
end
local c,c2,host2,animate,actor1,actor2
if hard1 then
    -- 从正式卡回调取得原作行走/蓄力步进；不能让136蓄力特效在夹具中永远处于状态0。
    local loader=dofile
    dofile=function(path)
        if path=='mod/GAME/th39/runtime.lua' then return R end
        return loader(path)
    end
    loader('mod/GAME/th39.lua');dofile=loader
    local card=assert(TH39.cards[39050])
    for i=1,100 do local name,value=debug.getupvalue(card.frame,i)
        if not name then break end;if name=='animate' then animate=value;break end
    end
    assert(animate,'正式难题一卡片缺少蓄力步进')
    local group
    for _,chapter in ipairs(R.data.chapters)do for _,g in ipairs(chapter.bosses)do
        for _,m in ipairs(g.cards)do if m.id==39050 then group=g end end
    end end
    local a,b=group.hosts[1],group.hosts[2]
    host2=allocate();host.x,host.y=R.project(a.x,a.y);host2.x,host2.y=R.project(b.x,b.y)
    actor1,actor2=a.actor,b.actor
    local configs={[3]={51,1300,90,'false','false',1}}
    c=R.controller(host,'647',false,configs);c2=R.controller(host2,'649',false,configs)
else c=R.controller(host,'144') end
local aborts={}
if traceMode then
    jit.attach(function(event,id,fn,pc,reason,detail)
        if event~='abort' then return end
        local info=require('jit.util').funcinfo(fn,pc)
        local key=tostring(info.loc)..' '..tostring(reason)..' '..tostring(detail)
        aborts[key]=(aborts[key] or 0)+1
    end,'trace')
end
local peak,elapsed,counts,checkpoints=0,0,{},{}
local renderCallbacks=0
local timings=hard1 and {}
local cpuTime,cpuElapsed=nil,0
if hard1 then
    -- Windows的os.clock统计墙钟；另记主线程CPU时间，分开观察系统抢占造成的波动。
    local ffi=require('ffi')
    ffi.cdef[[
        typedef struct { uint32_t low,high; } BossRushProfileFileTime;
        void* __stdcall GetCurrentThread(void);
        int __stdcall GetThreadTimes(void*,BossRushProfileFileTime*,BossRushProfileFileTime*,BossRushProfileFileTime*,BossRushProfileFileTime*);
    ]]
    local kernel=ffi.load('kernel32');local thread=kernel.GetCurrentThread()
    local times=ffi.new('BossRushProfileFileTime[4]')
    cpuTime=function()
        assert(kernel.GetThreadTimes(thread,times,times+1,times+2,times+3)~=0)
        return (tonumber(times[2].high+times[3].high)*4294967296+tonumber(times[2].low)+tonumber(times[3].low))*1e-7
    end
end
local sampler,samples,vmStates=nil,{},{}
local cpuLoopStart
if sampleMode then sampler=require('jit.profile') end
for frame=1,frameCount do
    if sampler and frame==181 then sampler.start('li1',function(thread,n,state)
        local stack=sampler.dumpstack(thread,'pF;l | ',6)
        samples[state..' '..stack]=(samples[state..' '..stack] or 0)+n
        vmStates[state]=(vmStates[state] or 0)+n
    end)end
    if cpuTime and frame==181 then cpuLoopStart=cpuTime() end
    local start=os.clock()
    R.tick(c)
    if c2 then R.tick(c2) end
    if animate then animate(host,actor1);animate(host2,actor2)end
    local count=#objects
    for i=1,count do local b=objects[i];if b._live and b.class and b.class.frame then b.class.frame(b) end end
    if drawEnabled then
        local sorted=native.RenderOrder and native.RenderOrder() or objects
        for i=1,#sorted do local b=sorted[i];if b._live and not b.hide and b.class and b.class.render then
            renderCallbacks=renderCallbacks+1;b.class.render(b)
        end end
    end
    local n=0
    for i=1,#objects do
        local b=objects[i]
        if b._live then n=n+1;objects[n]=b
        else free[#free+1]=rawget(b,2);native.Retire(b) end
    end
    for i=#objects,n+1,-1 do objects[i]=nil end
    if hard1 then AfterFrame()end
    if frame>180 then
        local duration=os.clock()-start;elapsed=elapsed+duration
        if timings then timings[#timings+1]=duration*1000 end
    end
    peak=math.max(peak,#objects);counts[frame]=#objects
    if frame%300==0 then
        local rows={}
        for _,b in ipairs(objects) do local s=b.mhj
            if s then rows[#rows+1]=('%d,%d,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g'):format(s.type,s.age,s.fx,s.fy,s.sonspeed,s.sonspeedd,b.x,b.y) end
        end
        table.sort(rows);checkpoints[#checkpoints+1]=table.concat(rows,';')
    end
end
if cpuLoopStart then cpuElapsed=cpuTime()-cpuLoopStart end
if sampler then sampler.stop()end
local f=assert(io.open(output..'/objects-'..mode..'-trajectory.txt','wb'))
f:write(table.concat(counts,','),'\n',table.concat(checkpoints,'\n'));f:close()
print(('OBJECT_BACKEND=%s FRAMES=%d UPDATE_MS=%.6f PEAK=%d JIT=%s'):format(mode,frameCount,elapsed*1000/(frameCount-180),peak,tostring(jit.status())))
print(('PROTECT=%g PLAYER_Y=%g SWEEP_HITS=%d SWEEP_CALLS=%d'):format(protection,playerY,hits,sweepCalls))
if drawEnabled then print(('DRAW_BACKEND=%s DRAW_CALLS=%d BLEND_CHANGES=%d RENDER_CALLBACKS=%d'):format(drawBackend,native.DrawCount(),native.ModeChanges(),renderCallbacks)) end
if drawEnabled and native.DrawSummary then
    local visible,empty,hash=native.DrawSummary()
    print(('VISIBLE_DRAWS=%d EMPTY_DRAWS=%d VISIBLE_HASH=%s CAPTURE=%s'):format(visible,empty,hash,tostring(captureDraws)))
end
if traceMode then
    local rows={};for key,count in pairs(aborts) do rows[#rows+1]={key,count} end
    table.sort(rows,function(a,b) return a[2]>b[2] end)
    for i=1,math.min(15,#rows) do print('ABORT '..rows[i][2]..' '..rows[i][1]) end
end
if hard1 then
    print(('THREAD_CPU_MS=%.6f'):format(cpuElapsed*1000/(frameCount-180)))
    table.sort(timings)
    print(('UPDATE_P95_MS=%.6f UPDATE_P99_MS=%.6f UPDATE_MAX_MS=%.6f'):format(timings[math.ceil(#timings*.95)],timings[math.ceil(#timings*.99)],timings[#timings]))
    for key,value in pairs(R.statePoolStats())do print('POOL '..key..' '..value)end
end
if sampler then
    for state,n in pairs(vmStates)do print('VM '..state..' '..n)end
    local rows={};for stack,n in pairs(samples)do rows[#rows+1]={stack,n}end
    table.sort(rows,function(a,b)return a[2]>b[2]end)
    for i=1,math.min(25,#rows)do print('SAMPLE '..rows[i][2]..' '..rows[i][1])end
end
