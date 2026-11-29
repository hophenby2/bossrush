-- 真实 144 弹幕脚本 + Android C/FFI 对象绑定；没有原生绘制和碰撞，不能代替手机帧率。
local directory,mode,output,traceMode,bindingOverride=assert(arg[1]),assert(arg[2]),assert(arg[3]),arg[4]=='trace',arg[5]
require('jit.opt').start(3,'maxtrace=8192','maxside=1024','maxmcode=16384')
local f=assert(io.open('tools/check_stage.lua'));local source=f:read('*a');f:close()
arg={'th39-object-access'}
assert(loadstring(source:sub(1,assert(source:find('if path == "--all" then',1,true))-1)))()
assert(loadfile('android/lua/sub_math.lua'))()(function(k,v) _G[k],lstg[k]=v,v end)
local native=assert(package.loadlib(directory..'/android_object_fixture.dll','luaopen_android_object_fixture'))()
local fast={}
assert(loadfile('android/lua/object_access.lua'))()(native,function(k,v) fast[k]=v end)
local api=mode=='ffi' and fast or native
local objectTable=native.AndroidObjectAccess()
objectTable.mt.__index,objectTable.mt.__newindex=api.GetAttr,api.SetAttr
GetAttr,SetAttr,IsValid=api.GetAttr,api.SetAttr,api.IsValid
lstg.AndroidProjectBullet=api.AndroidProjectBullet
lstg.AndroidObjectAccess=mode=='ffi' and native.AndroidObjectAccess or nil
local objects,free,nextID={}, {},0
local function allocate()
    local id=table.remove(free)
    if not id then id=nextID;nextID=nextID+1 end
    local b=native.MakeObject(id);b._live=true;objects[#objects+1]=b
    return b
end
New=function(class,...)
    local b=allocate();b.class=class
    if class.init then class.init(b,...) end
    return b
end
object.RawDel=function(b) b._live=false end
player=allocate();player.x,player.y,player.protect=0,-180,120;cheat=false
local host=allocate();host.x,host.y,host.hp=0,100,10000
local originalDofile=dofile
if bindingOverride then dofile=function(path)
    if path=='mod/GAME/ports/binding_index.lua' then return originalDofile(bindingOverride) end
    return originalDofile(path)
end end
local R=dofile('mod/GAME/th39/runtime.lua');R.sound=function() end
dofile=originalDofile
local c=R.controller(host,'144')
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
for frame=1,1800 do
    local start=os.clock()
    R.tick(c)
    local count=#objects
    for i=1,count do local b=objects[i];if b._live and b.class and b.class.frame then b.class.frame(b) end end
    local n=0
    for i=1,#objects do
        local b=objects[i]
        if b._live then n=n+1;objects[n]=b
        else free[#free+1]=rawget(b,2);native.Retire(b) end
    end
    for i=#objects,n+1,-1 do objects[i]=nil end
    if frame>180 then elapsed=elapsed+(os.clock()-start) end
    peak=math.max(peak,#objects);counts[frame]=#objects
    if frame%300==0 then
        local rows={}
        for _,b in ipairs(objects) do local s=b.mhj
            if s then rows[#rows+1]=('%d,%d,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g'):format(s.type,s.age,s.fx,s.fy,s.sonspeed,s.sonspeedd,b.x,b.y) end
        end
        table.sort(rows);checkpoints[#checkpoints+1]=table.concat(rows,';')
    end
end
local f=assert(io.open(output..'/objects-'..mode..'-trajectory.txt','wb'))
f:write(table.concat(counts,','),'\n',table.concat(checkpoints,'\n'));f:close()
print(('OBJECT_BACKEND=%s FRAMES=1800 UPDATE_MS=%.6f PEAK=%d JIT=%s'):format(mode,elapsed*1000/1620,peak,tostring(jit.status())))
if traceMode then
    local rows={};for key,count in pairs(aborts) do rows[#rows+1]={key,count} end
    table.sort(rows,function(a,b) return a[2]>b[2] end)
    for i=1,math.min(15,#rows) do print('ABORT '..rows[i][2]..' '..rows[i][1]) end
end
