-- 显式诊断开关才记录真实加载/绘制关系；正式运行不安装任何包装。
if os.getenv('BOSSRUSH_ATLAS_TRACE')~='1' then return end
local T={version=1,textures={},pairs={},frames=0,scenes={}}
local texture,sprite,animation={global={},stage={}},{global={},stage={}},{global={},stage={}}
local nativeSprites,nativeTextures=setmetatable({},{__mode='k'}),setmetatable({},{__mode='k'})
local last,blend=nil,{}
local function expose(name,fn)lstg[name]=fn;_G[name]=fn end
local raw={}
for _,name in ipairs({'LoadTexture','LoadImage','LoadAnimation','GetTextureSize','Render','Render4V','RenderAnimation','RenderTexture','SetImageState','SetAnimationState','SetTextureSamplerState','RemoveResource','LoadPS','FindResSprite','FindResTexture'})do raw[name]=_G[name]end
local function lookup(map,name)return map.stage[name]or map.global[name]end
local function context()
    local run=lstg.var and lstg.var.rogue_run
    return run and run.encounter and run.encounter.key or stage and stage.current_stage and stage.current_stage.stage_name or 'boot'
end
local function reject(row,why)if row then row.unsafe[why]=true end end
local function drawn(row,mode)
    if not row then last=nil;return end
    local key=context();row.contexts[key]=(row.contexts[key]or 0)+1
    row.draws=row.draws+1
    local signature=(mode or '')..'/'..row.pool
    if last and last.row~=row and last.mode==signature then
        local a,b=last.row.path,row.path;if a>b then a,b=b,a end
        local id=a..'\n'..b;local edge=T.pairs[id]
        if not edge then edge={a,b,0};T.pairs[id]=edge end;edge[3]=edge[3]+1
    end
    last={row=row,mode=signature}
end
expose('LoadTexture',function(name,path,...)
    local result=raw.LoadTexture(name,path,...)
    local pool=GetResourceStatus();local logical=AndroidPlatform.logical(path)
    local row=T.textures[logical]
    if not row then row={path=logical,pool=pool,loads=0,draws=0,contexts={},unsafe={}};T.textures[logical]=row end
    if row.pool~=pool then reject(row,'mixed-pools')end
    local w,h=raw.GetTextureSize(name);row.width,row.height=w,h;row.loads=row.loads+1
    if select(1,...)==true then reject(row,'mipmap')end
    texture[pool][name]=row
    local resource=raw.FindResTexture(name);if resource then nativeTextures[resource]=row end
    return result
end)
local function loadImage(kind,name,tex,x,y,w,h,...)
    local row=lookup(texture,tex)
    if row and (x<0 or y<0 or x+w>row.width+.001 or y+h>row.height+.001)then reject(row,'sprite-outside-texture')end
    local result=raw[kind](name,tex,x,y,w,h,...)
    local map=kind=='LoadImage'and sprite or animation;map[GetResourceStatus()][name]=row
    if row and kind=='LoadImage'then local resource=raw.FindResSprite(name);if resource then nativeSprites[resource]=row end end
    return result
end
expose('LoadImage',function(...)return loadImage('LoadImage',...)end)
expose('LoadAnimation',function(...)return loadImage('LoadAnimation',...)end)
for _,name in ipairs({'Render','Render4V'})do expose(name,function(id,...)
    drawn(lookup(sprite,id),blend[id]);return raw[name](id,...)
end)end
expose('RenderAnimation',function(id,...)drawn(lookup(animation,id),blend[id]);return raw.RenderAnimation(id,...)end)
for _,name in ipairs({'SetImageState','SetAnimationState'})do expose(name,function(id,mode,...)blend[id]=mode;return raw[name](id,mode,...)end)end
expose('RenderTexture',function(id,mode,...)
    local row=lookup(texture,id)
    if row then for i=1,4 do local v=select(i,...)
        if v[4]<-.001 or v[5]<-.001 or v[4]>row.width+.001 or v[5]>row.height+.001 then reject(row,'repeated-or-external-uv')end
    end end
    drawn(row,mode);return raw.RenderTexture(id,mode,...)
end)
expose('SetTextureSamplerState',function(id,...)
    reject(lookup(texture,id),'custom-sampler');return raw.SetTextureSamplerState(id,...)
end)
expose('LoadPS',function(id,path,img,...)
    reject(lookup(sprite,img),'native-particle-uv');return raw.LoadPS(id,path,img,...)
end)
local nativeDraw=lstg.AndroidRenderSprite
if nativeDraw then expose('AndroidRenderSprite',function(resource,mode,...)
    drawn(nativeSprites[resource],mode);return nativeDraw(resource,mode,...)
end)end
local model=lstg.AndroidCreateModelMesh
if model then expose('AndroidCreateModelMesh',function(resource,...)
    reject(nativeTextures[resource],'native-model-uv');return model(resource,...)
end)end
expose('RemoveResource',function(pool,kind,name)
    if not kind then texture[pool],sprite[pool],animation[pool]={},{},{}
    elseif kind==1 then texture[pool][name]=nil
    elseif kind==2 then sprite[pool][name]=nil
    elseif kind==3 then animation[pool][name]=nil end
    return raw.RemoveResource(pool,kind,name)
end)
for _,name in ipairs({'BeginScene','SetViewMode','SetRenderRect','PostEffect','RenderClear'})do
    local fn=_G[name]
    if fn then expose(name,function(...)last=nil;if name=='BeginScene'then T.frames=T.frames+1 end;return fn(...)end)end
end
function T.save(path)
    local rows,edges={},{}
    for _,row in pairs(T.textures)do rows[#rows+1]=row end
    table.sort(rows,function(a,b)return a.path<b.path end)
    for _,edge in pairs(T.pairs)do edges[#edges+1]=edge end
    table.sort(edges,function(a,b)return a[1]==b[1]and a[2]<b[2]or a[1]<b[1]end)
    local out={version=T.version,frames=T.frames,textures=rows,pairs=edges,scenes=T.scenes}
    local file=assert(io.open(path,'wb'));file:write(Serialize(out));file:close()
end
AtlasUsageTrace=T
return T
