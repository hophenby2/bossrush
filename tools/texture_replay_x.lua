local R
local function fail(message)
    if R then R.save(false,tostring(message)) else local f=io.open('bootstrap-error.txt','wb');f:write(tostring(message));f:close() end
    os.exit(1)
end
__G__TRACKBACK__=fail
local ok,message=xpcall(function()
    local fu=cc.FileUtils:getInstance();fu:setPopupNotify(false);fu:addSearchPath('src/');fu:addSearchPath('res/')
    cc.Configuration:getInstance():setValue('GFXDesiredAPI',2)
    cc.Configuration:getInstance():setValue('GFXMultithreaded',false)
    require('config');require('cocos.init');setmetatable(_G,nil)
    package.path=package.path..';?/__init__.lua;'
    require('cc.ext');require('cc.to_string');require('cc.color')
    for _,namespace in ipairs({lstg,cc,ccb}) do for _,value in pairs(namespace) do
        if type(value)=='table' and getmetatable(value) and (value.create or value.new) then
            getmetatable(value).__call=function(class,...) return (class.create or class.new)(class,...) end
        end
    end end
    lstg.FrameInit()
    i18n=function(text)return text end
    FileTaskWrapper=function(_,_,fn)return fn() end
    string.path_uniform=function(path)return path:gsub('\\','/')end
    require('core.respool')
    R=dofile('common.lua')
    fu:setWritablePath(R.data.capture:match('^(.*)/')..'/')
    local director=cc.Director:getInstance();director:setDisplayStats(false)
    director:getOpenGLView():setDesignResolutionSize(960,540,cc.ResolutionPolicy.EXACT_FIT)
    local scene=cc.Scene:create();director:runWithScene(scene)
    local textures,sprites={},{};local phase='load';local rt
    scene:scheduleUpdateWithPriorityLua(function()
        local good,error=xpcall(function()
            if phase=='load' then
                phase='readback';lstg.SetResourceStatus('global');R.begin=R.now()
                R.load(function(row,i) textures[i]=assert(lstg.LoadTexture(row[1],row[2])) end)
                local cfg=cc.Configuration:getInstance()
                R.result.renderer=tostring(cfg:getValue('renderer','N/A'));R.result.backend_version=tostring(cfg:getValue('version','N/A'))
                local progress=assert(io.open('api-result.json','wb'));progress:write((cjson or json).encode(R.result));progress:close()
                rt=cc.RenderTexture:create(32,32);rt:retain();rt:beginWithClear(0,0,0,1)
                for i,resource in ipairs(textures) do
                    local texture=resource:getTexture();local sprite=cc.Sprite:createWithTexture(texture);sprite:retain();sprites[i]=sprite
                    sprite:setTextureRect({x=math.floor(texture:getPixelsWide()/2),y=math.floor(texture:getPixelsHigh()/2),width=1,height=1});sprite:setAnchorPoint({x=0,y=0})
                    sprite:setPosition((i-1)%32,math.floor((i-1)/32)%32);sprite:visit()
                end
                rt:endToLua();assert(rt:saveToFile('readback.png'))
            else
                local file=io.open(R.data.capture,'rb')
                if file then file:close();R.result.ready_ms=R.now()-R.begin;R.save(true);os.exit(0) end
            end
        end,debug.traceback)
        if not good then fail(error) end
    end,0)
end,debug.traceback)
if not ok then fail(message) end
