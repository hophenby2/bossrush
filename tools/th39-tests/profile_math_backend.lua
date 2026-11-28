-- 只隔离数学接口对真实 144 弹幕更新的影响；引擎桩不代表 Android 原生运行。
local mode,referencePath,output=assert(arg[1]),assert(arg[2]),assert(arg[3])
require('jit.opt').start(3,'maxtrace=8192','maxside=1024','maxmcode=16384')
local f=assert(io.open('tools/check_stage.lua'));local src=f:read('*a');f:close()
arg={'th39-math-backend'}
assert(loadstring(src:sub(1,assert(src:find('if path == "--all" then',1,true))-1)))()
local mathApi={}
if mode=='native' then
    mathApi=assert(package.loadlib(referencePath..'/android_math_reference.dll','luaopen_android_math_reference'))()
elseif mode=='sub' then
    assert(loadfile('android/lua/sub_math.lua'))()(function(k,v) mathApi[k]=v end)
elseif mode=='reference' then
    local previous=package.loaded.lstg;package.loaded.lstg=mathApi
    assert(loadfile('windows/build/official-sub/engine/embedded-script/luastg/math.lua'))()
    package.loaded.lstg=previous
else error('数学后端不存在') end
for k,v in pairs(mathApi) do _G[k],lstg[k]=v,v end
local R=dofile('mod/GAME/th39/runtime.lua');R.sound=function() end
player.x,player.y,player.protect=0,-180,120;cheat=false
local originalNew,objects=New,{}
New=function(class,...)
    local b=originalNew(class,...);objects[#objects+1]=b;return b
end
local c=R.controller({_live=true,x=0,y=100},'144')
local peak,births,elapsed=0,0,0
local counts,checkpoints={},{}
for frame=1,1800 do
    local start=os.clock()
    R.tick(c)
    local count=#objects
    for i=1,count do local b=objects[i];if IsValid(b) and b.class.frame then b.class.frame(b) end end
    local n=0
    for i=1,#objects do local b=objects[i];if IsValid(b) then n=n+1;objects[n]=b end end
    for i=#objects,n+1,-1 do objects[i]=nil end
    if frame>180 then elapsed=elapsed+(os.clock()-start) end
    peak=math.max(peak,#objects);counts[frame]=#objects
    if frame%300==0 then
        local rows={}
        for _,b in ipairs(objects) do local s=b.mhj
            if s then rows[#rows+1]=('%d,%d,%.17g,%.17g,%.17g,%.17g'):format(s.type,s.age,s.fx,s.fy,s.sonspeed,s.sonspeedd) end
        end
        table.sort(rows);checkpoints[#checkpoints+1]=table.concat(rows,';')
    end
end
local f=assert(io.open(output..'/math-'..mode..'-trajectory.txt','wb'))
f:write(table.concat(counts,','),'\n',table.concat(checkpoints,'\n'));f:close()
print(('MATH_BACKEND=%s FRAMES=1800 UPDATE_MS=%.6f PEAK=%d JIT=%s'):format(mode,elapsed*1000/1620,peak,tostring(jit.status())))
R.clear(c);New=originalNew
