local f=assert(io.open('THlib/ext/ext_other.lua'));local s=f:read('*a');f:close()
local first=assert(s:find('function ext.GetFakeFPS()',1,true))
local last=assert(s:find('\nend',first,true))+4
ext={time_slow_level={1,.5,1/3,.25}}
lstg={var={}};player=nil
function IsValid(o)return o~=nil end
function Forbid(x,a,b)return math.max(a,math.min(b,x))end
assert(loadstring(s:sub(first,last)))()
for _,v in ipairs({1,1.5,2,3,4})do
    lstg.var.timeslow=v
    assert(math.abs(ext.GetFakeFPS()-1/v)<1e-9,'缓速倍率错误')
end
lstg.var.timeslow=1.5;lstg.var.CYFPS=30;player={camera={fpsing=true,fps=30}}
assert(math.abs(ext.GetFakeFPS()-1/6)<1e-9,'镜头/CYFPS倍率被覆盖')
print('PASS 整数与1.5倍缓速、镜头及CYFPS组合')
