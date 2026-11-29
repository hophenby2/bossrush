-- 真实585脚本的投影入口统计与轨迹；Lua属性存储桩，没有原生绘制或手机帧率。
local path=arg[1] or 'mod/GAME/th37/runtime.lua'
local output=assert(arg[2],'需要输出轨迹文件路径')
arg={'th37-projection-profile'}
local f=assert(io.open('tools/check_stage.lua'));local source=f:read('*a');f:close()
assert(loadstring(source:sub(1,assert(source:find('if path == "--all" then',1,true))-1)))()
ran.Float=function(_,a,b) return (a+b)/2 end
player.x,player.y,player.protect=0,-180,120;cheat=false
local objects,originalNew={},New
New=function(class,...)
    local b=originalNew(class,...);objects[#objects+1]=b;return b
end
local calls,images,geometry=0,0,0
lstg.AndroidProjectBullet=function(b,img,x,y,rot,hs,vs,a,bb,layer,group,colli)
    calls=calls+1
    if img then images=images+1;b.img=img else geometry=geometry+1;assert(b.img) end
    b.x,b.y,b.rot,b.hscale,b.vscale,b.a,b.b,b.layer,b.group,b.colli=x,y,rot,hs,vs,a,bb,layer,group,colli
    b.vx,b.vy,b.rect=0,0,false
end
local R=dofile(path);R.sound=function() end
local c=R.controller({_live=true,x=0,y=100,hp=10000},'585')
local counts,points,peak={},{},0
for tick=1,1800 do
    R.tick(c)
    local count=#objects
    for i=1,count do local b=objects[i];if IsValid(b) and b.class.frame then b.class.frame(b) end end
    local live=0
    for i=1,#objects do local b=objects[i];if IsValid(b) then live=live+1;objects[live]=b end end
    for i=#objects,live+1,-1 do objects[i]=nil end
    counts[#counts+1]=live;peak=math.max(peak,live)
    if tick%300==0 then
        local rows={}
        for _,b in ipairs(objects) do local s=b.mhj
            if s then rows[#rows+1]=('%d,%d,%s,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%s'):format(s.type,s.age,b.img,s.fx,s.fy,b.x,b.y,b.a,b.b,tostring(b.colli)) end
        end
        table.sort(rows);points[#points+1]=table.concat(rows,';')
    end
end
f=assert(io.open(output,'wb'));f:write(table.concat(counts,','),'\n',table.concat(points,'\n'));f:close()
R.clear(c)
print(('FRAMES=1800 PEAK=%d PROJECT=%d IMAGE=%d GEOMETRY=%d'):format(peak,calls,images,geometry))
