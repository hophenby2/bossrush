-- 使用实际发射器及原图区域核对二面光柱和预警标记，不改变攻击与碰撞数据。
arg={'th39-affix-visuals'}
local f=assert(io.open('tools/check_stage.lua','rb'));local src=f:read('*a');f:close()
local popen=io.popen;io.popen=function()end
assert(loadstring(src:sub(1,assert(src:find('if path == "--all" then',1,true))-1)))()
io.popen=popen
local R=dofile('mod/GAME/th39/runtime.lua')
R.sound=function()end
local classify=dofile('mod/GAME/th39/affix_visuals.lua')
local beamCount,warningCount=0,0
for _,id in ipairs({'242','2421','2422','2423','2424','2425','2426','2427','2428','2429',
    '243','2430','2431','2432','2433','2434','2435','2436','2439',
    '244','2440','2441','2443','2444','245','246','247','248','249001','2499'}) do
    local c=R.controller({_live=true,x=0,y=100},id)
    for _,e in ipairs(c.emitters) do
        local p=e.kind=='batch' and R.weaponProfile(e)
        local expected=e.kind=='batch' and (e.type==144 or p[16]=='2BOSS-fw' and p[1]==0 and p[2]==0 and p[3]==40 and p[4]==550)
        assert(e.affixLaser==not not expected,'二面发射器显示分类错误：'..id..':'..e.parentid..':'..e.id)
        if expected then
            if e.type==144 then warningCount=warningCount+1 else beamCount=beamCount+1 end
            e.bindid,e.tiao=-1,4
            R.fire(e)
            for _,s in pairs(c.bullets)do assert(s.affixLaser,'批量发弹丢失光柱/预警显示标记')end
        end
    end
    R.clear(c)
end
assert(beamCount>0 and warningCount==19,'遗漏二面光柱或预警')
assert(not classify({id='other'},{kind='batch',type=144,parentid=0,id=2},{}),'不能按普通弹型全局排除')
print(('永夜二面%d个光柱、%d个预警及普通弹分类检查通过'):format(beamCount,warningCount))
