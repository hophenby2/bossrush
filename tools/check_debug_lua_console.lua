-- 控制台只读私有目录，追加完整代码后执行一次；不加载游戏、不访问玩家数据。
local f=assert(io.open('THlib/ext/ext_other.lua','rb'))
local text=f:read('*a'):gsub('\r\n','\n');f:close()
local start=assert(text:find('do\n    local cheatKeyDown',1,true))
local finish=assert(text:find('\n--超前渲染',start,true))
local block=text:sub(start,finish-1)
local function setup(android,debug,initial)
    local content=initial
    local reads={}
    local stats={bytes=0}
    local env={ext={},DEBUG=debug,AndroidPlatform=android and {} or nil,
        KEY={F8=119,A=65,G=71,BACKSPACE=8,ADD=107},GetKeyState=function() return false end,
        GetLastKey=function() return 0 end}
    setmetatable(env,{__index=_G})
    env.io={open=function(path)
        reads[#reads+1]=path
        if content==nil then return nil,'不存在' end
        local copy=content
        local cursor=0
        return {read=function()
            local text=copy:sub(cursor+1);cursor=#copy;stats.bytes=stats.bytes+#text;return text
        end,seek=function(_,whence,offset)
            cursor=(whence=='end' and #copy or whence=='set' and 0 or cursor)+(offset or 0)
            return cursor
        end,close=function() end}
    end}
    env.loadstring=function(code,name)
        local fn,err=loadstring(code,name)
        if fn then setfenv(fn,env) end
        return fn,err
    end
    local chunk=assert(loadstring(block));setfenv(chunk,env);chunk()
    return env,reads,function(value) content=value end,stats
end
local e,reads,write=setup(true,true,nil)
for i=1,300 do e.ext.Debugging() end
for _,path in ipairs(reads) do assert(path=='User/testing.lua','安卓不得查询 APK 内的控制台文件') end
write('n=(n or 0)+1\n');e.ext.Debugging();e.ext.Debugging();assert(e.n==1)
write('n=(n or 0)+1\nn=n+2');e.ext.Debugging();assert(e.n==1,'不执行未换行的半条命令')
write('n=(n or 0)+1\nn=n+2\n');e.ext.Debugging();assert(e.n==3)
write('n=7\n');e.ext.Debugging();assert(e.n==7,'截断控制台后重置读取位置')
local requested,_,append=setup(true,false,'')
append('n=9\n');requested.ext.Debugging();assert(requested.n==9,'显式创建的私有控制台允许自动脚本')
local normal,normalReads=setup(true,false,nil)
normal.ext.Debugging();assert(#normalReads==1,'正常启动不轮询控制台')
local desktop,desktopReads,appendDesktop=setup(false,true,'n=1\n')
desktop.ext.Debugging();assert(desktop.n==nil,'启动时跳过历史命令')
appendDesktop('n=1\nn=4\n');desktop.ext.Debugging();assert(desktop.n==4)
assert(desktopReads[1]=='testing.lua','Windows保留原控制台路径')
local history=string.rep('--历史命令\n',100000)
local incremental,_,appendCommand,stats=setup(true,true,history)
for i=1,300 do incremental.ext.Debugging() end
assert(stats.bytes==0,'无新增命令时仍反复读取历史脚本')
appendCommand(history..'n=3\n');incremental.ext.Debugging()
assert(incremental.n==3 and stats.bytes==4,'没有按游标增量读取新命令')
print('私有 Lua 控制台：路径、追加、半行、截断、历史命令和正常启动检查通过')
