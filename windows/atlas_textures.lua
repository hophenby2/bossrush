-- Windows与移动端共用已审核的图集矩形；独立资源名共享页面，保留原始尺寸和池生命周期。
local frames=dofile('windows/asset_atlases.lua')
if not next(frames) then return end
assert(lstg.CreateSourceTextureAlias,'当前Windows引擎缺少图集纹理共享接口')
local lookup={}
for path,frame in pairs(frames) do lookup[path:lower()]=frame end
local old={}
for _,name in ipairs({'LoadTexture','GetTextureSize','LoadImage','LoadAnimation','RenderTexture','CheckRes','RemoveResource'}) do old[name]=lstg[name] end
local records,users={global={},stage={}},{global={},stage={}}
local function expose(name,fn) lstg[name]=fn;_G[name]=fn end
local function record(name)
    local pool=old.CheckRes(1,name)
    return pool and records[pool][name]
end
expose('LoadTexture',function(name,path,...)
    local frame=lookup[WindowsArchive.resolve(path):gsub('\\','/'):lower()]
    if not frame then return old.LoadTexture(name,path,...) end
    local pool=GetResourceStatus();local page='@atlas:'..frame[1]
    if old.CheckRes(1,page)~=pool then old.LoadTexture(page,frame[1]) end
    if lstg.CreateSourceTextureAlias(name,page) then
        records[pool][name]={frame=frame,page=page}
        users[pool][page]=(users[pool][page] or 0)+1
    end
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
    for i=1,4 do
        local v=select(i,...);local q=quad[i]
        for j=1,6 do q[j]=v[j] end
        q[4],q[5]=v[4]+r.frame[2],v[5]+r.frame[3]
    end
    return old.RenderTexture(name,blend,unpack(quad))
end)
expose('RemoveResource',function(pool,kind,name)
    if kind==nil then records[pool],users[pool]={},{};return old.RemoveResource(pool)
    elseif kind==1 or kind=='tex' then
        if users[pool][name] then return end
        local r=records[pool][name]
        if r then
            records[pool][name]=nil;users[pool][r.page]=users[pool][r.page]-1
            if users[pool][r.page]==0 then users[pool][r.page]=nil;old.RemoveResource(pool,1,r.page) end
        end
    end
    return old.RemoveResource(pool,kind,name)
end)
return {frames=frames}
