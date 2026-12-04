-- 执行正式图集桥接，检查纹理共享、UV、动画、同名池隔离和逐项/整池回收。
local uploads=0;local pool='global';local pools={global={{}},stage={{}}}
for _,p in pairs(pools)do
    local map=p[1]
    function map:at(name)return rawget(self,name)end
    function map:insert(name,v)rawset(self,name,v)end
end
lstg={getResourcePool=function()return pools end,ResTexture={createWithTexture=function(_,name,texture)
    return {name=name,getTexture=function()return texture end}
end}}
function FindResTexture(name)return pools.stage[1]:at(name)or pools.global[1]:at(name)end
function GetResourceStatus()return pool end
local image,animation,quad
lstg.LoadTexture=function(name,path)
    uploads=uploads+1;local texture={path=path}
    local res={getTexture=function()return texture end};pools[pool][1]:insert(name,res);return res
end
lstg.GetTextureSize=function()return 1024,1024 end
lstg.LoadImage=function(...)image={...}end
lstg.LoadAnimation=function(...)animation={...}end
lstg.RenderTexture=function(...)quad={...}end
lstg.RemoveResource=function(p,kind,name)
    if kind then pools[p][1]:insert(name,nil)
    else for k,v in pairs(pools[p][1])do if type(v)~='function'then pools[p][1][k]=nil end end end
end
lstg.ClearResourcePool=function()lstg.RemoveResource('global');lstg.RemoveResource('stage')end
AndroidPlatform={logical=function(p)return p end,atlases={
    a={'page.png',12,20,32,16},b={'page.png',50,70,40,20}}}
dofile('android/lua/atlas_textures.lua')
local a=LoadTexture('a','a');local b=LoadTexture('b','b')
assert(uploads==1 and a:getTexture()==b:getTexture(),'逻辑纹理共享一次上传')
local w,h=GetTextureSize('a');assert(w==32 and h==16,'保留散图尺寸')
LoadImage('image','a',2,3,8,9,4,5,true)
assert(image[3]==14 and image[4]==23 and image[5]==8 and image[6]==9 and image[7]==4 and image[8]==5 and image[9],'只偏移UV，不改判定')
LoadAnimation('ani','b',1,2,3,4,5,6,7)
assert(animation[3]==51 and animation[4]==72 and animation[7]==5 and animation[8]==6 and animation[9]==7,'动画列数、行数与间隔不变')
local v={1,2,.5,3,4,9};RenderTexture('a','',v,v,v,v)
assert(quad[3][4]==15 and quad[3][5]==24 and v[4]==3 and v[5]==4,'原始顶点不被修改')
pool='stage';LoadTexture('a','b');w,h=GetTextureSize('a')
assert(w==40 and h==20 and uploads==2,'同名纹理按当前池隔离')
RemoveResource('stage');w,h=GetTextureSize('a');assert(w==32 and h==16,'整池清理后回到全局同名纹理')
pool='global';RemoveResource('global',1,'a')
assert(FindResTexture('@atlas:page.png') and FindResTexture('b'),'移除一个子纹理不回收其他子纹理的页面')
RemoveResource('global',1,'b');assert(not FindResTexture('@atlas:page.png'),'最后一项释放后页面回收')
LoadTexture('a','a');lstg.ClearResourcePool();LoadTexture('b','b');RemoveResource('global',1,'b')
assert(not FindResTexture('@atlas:page.png'),'重置资源池不会残留引用计数')
print('图集共享、尺寸、裁图、动画、原始顶点和资源池回收检查通过')
