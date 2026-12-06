-- 直接执行正式启动入口，检查增量更新的版本选择和资源依赖。
local run=assert(loadfile('launch'))
local function check(names,info,media,expected,errorText)
    local mounted,loaded={},{}
    local exists={};for _,name in ipairs(names) do exists[name]=true end
    local env=setmetatable({package={cpath=''},lstg={FileManager={}}},{__index=_G})
    local manager=env.lstg.FileManager
    manager.EnumFiles=function(path,extension,all)
        assert(path=='' and extension=='dat' and all==false)
        local rows={};for _,name in ipairs(names) do rows[#rows+1]={name,false} end;return rows
    end
    manager.FileExist=function(name) return exists[name] or false end
    env.lstg.LoadPack=function(name,password) assert(password=='9961');mounted[#mounted+1]=name;return true end
    env.lstg.LoadPackSub=function(name) mounted[#mounted+1]=name end
    env.lstg.DoFile=function(name)
        loaded[#loaded+1]=name
        if name=='windows/package.lua' then return info end
        if name=='windows/resources.lua' then return media end
    end
    local ok,message=pcall(setfenv(run,env))
    if errorText then
        assert(not ok and tostring(message):find(errorText,1,true),tostring(message))
        assert(loaded[#loaded]~='launch.lua','依赖错误不能继续启动或回退旧版')
    else
        assert(ok,message);assert(table.concat(mounted,',')==expected,table.concat(mounted,','))
        assert(loaded[#loaded]=='launch.lua')
    end
end
local code='code-6.12.06.10.dat'
local resource='resources-6.12.06.8-500mb.dat'
local info={format=1,version='6.12.06.10',resources=resource,resource_fingerprint='abc'}
local media={format=1,version='6.12.06.8',profile='500mb',fingerprint='abc'}
check({'code-6.12.06.9.dat',resource,'code-6.12.06.8.dat',code},info,media,code..','..resource)
check({'./'..code,resource},info,media,code..','..resource)
check({code,'code-6.12.06.9.dat','game.dat'},info,media,nil,'缺少配套资源包')
check({resource},info,media,nil,'缺少代码包')
check({code,resource},{format=2,version=info.version},media,nil,'代码包版本或格式不符')
check({code,resource},{format=1,version='6.12.06.9'},media,nil,'代码包版本或格式不符')
check({code,resource},{format=1,version=info.version,resources='../bad.dat'},media,nil,'资源包名称无效')
check({code,resource},info,{format=1,version=media.version,profile='500mb',fingerprint='bad'},nil,'资源包与代码包不匹配')
check({'game.dat'},nil,nil,'game.dat')
check({},nil,nil,'')
check({'mod.dat','core.dat','shader.dat','res.dat'},nil,nil,'mod.dat,core.dat,shader.dat,res.dat')
print('Windows启动入口检查通过：数字版本排序、资源独立版本、依赖缺失/错配、旧包及散装入口')
