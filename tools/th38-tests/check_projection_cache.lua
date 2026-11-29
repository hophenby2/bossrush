-- 雪莲华同图双 tick 投影不再重复传贴图；首次绑定、换图和池复用仍保留。
arg={'th38-projection-cache'}
local f=assert(io.open('tools/check_stage.lua'));local source=f:read('*a');f:close()
assert(loadstring(source:sub(1,assert(source:find('if path == "--all" then',1,true))-1)))()
local function run(native)
    ran.Float=function(_,a,b) return (a+b)/2 end
    local count,images,geometry=0,0,0
    local first=setmetatable({},{__mode='k'})
    lstg.AndroidProjectBullet=native and function(b,img,x,y,rot,hs,vs,a,bb,layer,group,colli)
        count=count+1
        if not first[b] then assert(img,'新对象没有绑定图像');first[b]=true end
        if img then images=images+1;b.img=img else geometry=geometry+1;assert(b.img,'同图投影丢失图像') end
        b.x,b.y,b.rot,b.hscale,b.vscale,b.a,b.b,b.layer,b.group,b.colli=x,y,rot,hs,vs,a,bb,layer,group,colli
        b.vx,b.vy,b.rect=0,0,false
    end or nil
    local R=dofile('mod/GAME/th38/runtime.lua')
    local c=R.controller({_live=true,x=0,y=110.4,hp=5000,maxhp=5000},'L/stage1/boss1/1')
    local rows={}
    for tick=1,480 do
        R.step(c)
        local frame={}
        for _,s in ipairs(c.entities) do if s.kind=='bullet' and s.alive then
            local b=s.native
            frame[#frame+1]=table.concat({s.shape,s.color,s.age,b.img,b.x,b.y,b.rot,b.hscale,b.vscale,b.a,b.b,b.layer,b.group,tostring(b.colli)},',')
        end end
        rows[#rows+1]=table.concat(frame,';')
    end
    if native then assert(images>0 and geometry>images*10,'同图逐tick投影没有进入几何路径') end
    local reused,host
    for _,s in ipairs(c.entities) do if s.kind=='bullet' and s.alive then host=s;break end end
    assert(host,'实际弹幕未生成弹体')
    reused={};for k,v in pairs(host) do reused[k]=v end;reused.projectImage='上一个对象的图像'
    local b=New(R.classes.projectile,reused)
    if native then assert(reused.projectImage==b.img and reused.projectImage~='上一个对象的图像','池复用跳过首次绑定') end
    -- 新出生体带有当前阶段、贴图和颜色，但不进入发射器列表；仅检查 init 的缓存重置。
    object.RawDel(b);R.objects[b]=nil
    R.clear(c)
    return table.concat(rows,'\n'),count,images,geometry
end
local reference=run(false)
local actual,count,images,geometry=run(true)
assert(reference==actual,'贴图、运动、判定或图层发生变化')
lstg.AndroidProjectBullet=nil
print(('PASS 雪莲华实际480tick投影、图像、判定与层序一致；PROJECT=%d IMAGE=%d GEOMETRY=%d，复用重新绑定'):format(count,images,geometry))
