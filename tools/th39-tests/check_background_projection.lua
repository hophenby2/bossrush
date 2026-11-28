-- 对照原投影闭包与显式偏移，覆盖矩形/椭圆、互斥层和深绑定遮罩。
sin=function(x) return math.sin(math.rad(x)) end
cos=function(x) return math.cos(math.rad(x)) end
local M=dofile('mod/GAME/th39/background_mask.lua')
local function project(x,y) return (x-481)*2/3,(360-y)*2/3 end
local dx,dy=17.25,-31.5
local function legacy(x,y) local a,b=project(x,y);return a+dx,b+dy end
local rectangle={kind='cover',active=true,maskOn=true,maskType=1,halfw=27,halfh=15,
 x=420,y=170,degree=33,parentid=0,maskMutex=true}
local circle={kind='cover',active=true,maskOn=true,maskType=2,halfw=34,halfh=21,
 x=510,y=240,Circle=true,parentid=1,maskMutex=false,bound_source={alive=true}}
local c={offsetx=3.25,offsety=-4.5,emitters={rectangle,{kind='cover',Deepbind=true,children={circle}}},particles={{layerid=0},{layerid=1},{layerid=2}}}
local before=M.layers(c,legacy)
local after=M.layers(c,project,dx,dy)
local function equal(a,b)
 assert(type(a)==type(b),'遮罩数据类型改变')
 if type(a)=='table' then
  for k,v in pairs(a) do equal(v,b[k]) end
  for k in pairs(b) do assert(a[k]~=nil,'遮罩新增字段') end
 else assert(a==b,'遮罩投影坐标改变') end
end
equal(before,after)
assert(#after[0]>0 and #after[1]>0 and #after[2]>0)
print('PASS 背景投影偏移、矩形/椭圆遮罩、互斥层与深绑定坐标不变')
