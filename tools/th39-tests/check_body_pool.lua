-- 使用正式发弹/退役入口，检查同帧新退役表不会阻塞前一帧已可用的表。
local runtime=arg[1] or 'mod/GAME/th39/runtime.lua'
arg={'th39-body-pool'}
local f=assert(io.open('tools/check_stage.lua','rb'));local src=f:read('*a');f:close()
local popen=io.popen;io.popen=function()return nil end
assert(loadstring(src:sub(1,assert(src:find('if path == "--all" then',1,true))-1)))()
io.popen=popen
AfterFrame=function()end
object.RawDel=function(b)b._live=false end -- 原生RawDel不从实例读取类方法。
local reused={}
lstg.AndroidNewSourceObjectFromTable=function(class,b,s)
    b.class,b._live=class,true
    reused[#reused+1]=b;class.init(b,s)
    return b
end
local R=dofile(runtime);R.sound=function()end
local c=R.controller({_live=true,x=0,y=100},'146')
local e=c.emitters[1]
e.bindid,e.tiao,e.type,e.sonspeed=-1,1,52,3
local born={};local originalNew=New
New=function(class,s,...)
    local b=originalNew(class,s,...);born[#born+1]=b;return b
end
R.fire(e);local old=born[#born]
R.fire(e);local fresh=born[#born]
local function retire(b)
    b.mhj.Mist,b.mhj.Dispel,b.mhj.life=false,false,0
    b.class.frame(b)
    assert(not IsValid(b),'没有走正式自然退役入口')
end
retire(old)
AfterFrame()
retire(fresh) -- 旧实现会把fresh压在old上面，下一次发弹错误分配新表。
R.fire(e)
assert(#reused==1 and reused[1]==old,'当帧新退役表阻塞了此前已可用的表')
assert(R.statePoolStats().bodyCreated==2,'有安全可用表时仍分配新表')
assert(R.statePoolStats().bodyAvailable==0 and R.statePoolStats().bodyPending==1)
AfterFrame();R.fire(e)
assert(#reused==2 and reused[2]==fresh,'AfterFrame后未释放等待中的表')
R.clear(c)
assert(R.statePoolStats().bodyAvailable==0 and R.statePoolStats().bodyPending==0,'切卡保留了旧对象身份')
New=originalNew
print('PASS 同帧回收隔离、旧可用表复用、AfterFrame边界和切卡清理')
