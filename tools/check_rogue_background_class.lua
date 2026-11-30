-- 保留首个背景的包装不能丢失源类自定义接口，也不能对其他关卡执行EX专用变色。
local function read(path)
    local f=assert(io.open(path));local s=f:read('*a');f:close();return s
end
DefaultRenderFunc=function()end
local classes=read('THlib/lib/Lobject.lua')
assert(loadstring(classes:sub(1,assert(classes:find('function InitAllClass()',1,true))-1)))()
local code=read('mod/rogue_encounter.lua')
local first=assert(code:find('local backgroundClasses=',1,true))
local last=assert(code:find('local function restoreBackground()',first,true))
local M={};local pool='stage'
GetResourceStatus=function()return pool end
local protect=assert(loadstring('local M,setPool=...;'..code:sub(first,last-1)..';return protectBackground'))(
    M,function(value)pool=value end)
local scope={objects={},level=41}
local source=Class(object,{
    rogue_stage_background=41,
    changeToRed=function(o)o.red=true end,
    frame=function(o)assert(M.backgroundActive==scope and pool=='global');o.ticked=true end,
})
local bg={class=source};scope.root=bg
protect(bg,scope)
assert(bg.class~=source and bg.class.rogue_stage_background==41)
bg.class.changeToRed(bg);assert(bg.red,'包装类丢失源变色接口')
source.lateMethod=function(o)o.late=true end
bg.class.lateMethod(bg);assert(bg.late,'自定义方法转发不是动态读取源类')
bg.class.frame(bg);assert(bg.ticked and M.backgroundActive==nil and pool=='stage','包装回调没有还原作用域/资源池')
local foreign=Class(object)
local old={class=foreign};protect(old,{objects={},level=36,root=old})
old.class.changeToRed(old)
assert(not old.red and foreign.changeToRed==nil,'EX专用操作改变了保留的其他背景或污染原类')
print('PASS 首个背景包装：原生Class六回调、自定义方法/后续方法转发、作用域还原、其他背景忽略EX专用变色')
