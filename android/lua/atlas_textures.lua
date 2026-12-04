-- 原始纹理名称/尺寸保持独立；图像与动画只偏移UV，页面在同一资源池共享一次GPU上传。
local frames=AndroidPlatform.atlases or {}
if not next(frames) then return end
local old={}
for _,name in ipairs({'LoadTexture','GetTextureSize','LoadImage','LoadAnimation','RenderTexture','RemoveResource'}) do old[name]=lstg[name] end
local records=setmetatable({},{__mode='k'})
local users={global={},stage={}}
local function expose(name,fn) lstg[name]=fn;_G[name]=fn end
local function record(name) local r=FindResTexture(name);return r and records[r] end
local function pageName(path) return '@atlas:'..path end
expose('LoadTexture',function(name,path,...)
    local frame=frames[AndroidPlatform.logical(path)]
    if not frame then return old.LoadTexture(name,path,...) end
    local pool=GetResourceStatus();local textures=lstg.getResourcePool()[pool][1]
    local existing=textures:at(name)
    if existing then return existing end
    local page=pageName(frame[1]);local resource=textures:at(page)
    if not resource then resource=old.LoadTexture(page,frame[1]) end
    local alias=assert(lstg.ResTexture:createWithTexture(name,resource:getTexture()))
    textures:insert(name,alias);records[alias]={frame=frame,page=page,pool=pool}
    users[pool][page]=(users[pool][page] or 0)+1
    return alias
end)
expose('GetTextureSize',function(name)
    local r=record(name)
    if r then return r.frame[4],r.frame[5] end
    return old.GetTextureSize(name)
end)
for _,name in ipairs({'LoadImage','LoadAnimation'}) do
    local fn=old[name]
    expose(name,function(image,texture,x,y,...)
        local r=record(texture)
        if r then x,y=x+r.frame[2],y+r.frame[3] end
        return fn(image,texture,x,y,...)
    end)
end
local quad={{},{},{},{}}
expose('RenderTexture',function(name,blend,...)
    local r=record(name)
    if not r then return old.RenderTexture(name,blend,...) end
    local f=r.frame
    for i=1,4 do
        local v=select(i,...);local q=quad[i]
        for j=1,6 do q[j]=v[j] end
        q[4],q[5]=v[4]+f[2],v[5]+f[3]
    end
    return old.RenderTexture(name,blend,unpack(quad))
end)
expose('RemoveResource',function(pool,kind,name)
    if kind==nil then users[pool]={}
    elseif kind==1 or kind=='tex' then
        if users[pool][name] then return end -- 页面由逻辑纹理引用计数回收。
        local texture=lstg.getResourcePool()[pool][1]:at(name)
        local r=texture and records[texture]
        if r then
            records[texture]=nil
            users[pool][r.page]=users[pool][r.page]-1
            if users[pool][r.page]==0 then
                users[pool][r.page]=nil;old.RemoveResource(pool,1,r.page)
            end
        end
    end
    return old.RemoveResource(pool,kind,name)
end)
local clear=lstg.ClearResourcePool
if clear then expose('ClearResourcePool',function(...)
    users={global={},stage={}};records=setmetatable({},{__mode='k'})
    return clear(...)
end) end
AndroidAtlasTextures={frames=frames}
return AndroidAtlasTextures
