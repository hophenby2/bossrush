-- 春雪的同图投影走 FFI；普通弹本体复用绑定精灵，保留弹雾、拖影和消弹几何。
arg={'th37-native-fastpath'}
local f=assert(io.open('tools/check_stage.lua'));local source=f:read('*a');f:close()
assert(loadstring(source:sub(1,assert(source:find('if path == "--all" then',1,true))-1)))()
local original={Render=Render,SetImageState=SetImageState,FindResSprite=FindResSprite,
    objectDraw=RenderSourceObjectImage,project=lstg.AndroidProjectBullet,draw=lstg.AndroidRenderSprite,
    attached=lstg.AndroidRenderAttachedSprite}
local function clone(s) local t={};for k,v in pairs(s) do t[k]=v end;return t end
local function run(mode)
    ran.Float=function(_,a,b) return (a+b)/2 end
    local rows,draws,colors={},{},{}
    local projects,images,geometry,attached,finds=0,0,0,0,0
    RenderSourceObjectImage=nil
    SetImageState=function(img,blend,a,r,g,b) colors[img]={blend,a,r,g,b} end
    Render=function(img,x,y,rot,hs,vs)
        draws[#draws+1]={img,x,y,rot,hs,vs,unpack(assert(colors[img]))}
    end
    FindResSprite=function(img) finds=finds+1;return img end
    lstg.AndroidRenderSprite=mode and function(img,blend,x,y,rot,hs,vs,a,r,g,b)
        draws[#draws+1]={img,x,y,rot,hs,vs,blend,a,r,g,b}
    end or nil
    lstg.AndroidRenderAttachedSprite=mode and function(b,blend,a,r,g,bb)
        if mode~='attached' then return false end
        attached=attached+1
        draws[#draws+1]={assert(b.img),b.x,b.y,b.rot,b.hscale,b.vscale,blend,a,r,g,bb}
        return true
    end or nil
    lstg.AndroidProjectBullet=mode and function(b,img,x,y,rot,hs,vs,a,bb,layer,group,colli)
        projects=projects+1
        if img then images=images+1;b.img=img else geometry=geometry+1;assert(b.img,'同图投影之前未绑定图像') end
        b.x,b.y,b.rot,b.hscale,b.vscale,b.a,b.b,b.layer,b.group,b.colli=x,y,rot,hs,vs,a,bb,layer,group,colli
        b.vx,b.vy,b.rect=0,0,false
    end or nil
    local R=dofile('mod/GAME/th37/runtime.lua');R.sound=function() end
    local c=R.controller({_live=true,x=0,y=100},'585')
    local spec;for _,s in ipairs(c.pattern.emitters) do if s.kind=='batch' then spec=s;break end end
    local s=clone(assert(spec));s.controller,s.pattern=c,c.pattern
    s.parentid,s.layerid=spec.id,spec.parentid
    s.fx,s.fy,s.life,s.type=317,200,500,1
    s.wscale,s.hscale,s.sonspeed,s.sonaspeed=1.2,.7,2,0
    s.alpha,s.head,s.sonspeedd,s.Mist,s.Dispel,s.Afterimage,s.Outdispel=100,30,70,true,true,true,false
    s.Sonevents=nil
    local b=New(R.classes.projectile,s)
    local keys={'x','y','rot','hscale','vscale','a','b','colli','layer','group','vx','vy','rect','img','_a','_r','_g','_b'}
    for tick=1,80 do
        if tick==20 then s.type=2 end
        if tick==40 then b.class.kill(b) end
        if IsValid(b) then b.class.frame(b) end
        local row={};for _,key in ipairs(keys) do row[key]=b[key] end;rows[#rows+1]=row
        if IsValid(b) then b.class.render(b) end
    end
    -- 深绑定与池复用可携带父状态的缓存，init 必须重新绑定新对象。
    local reused=clone(s);reused.renderImage='上一个对象的图像';reused.shadows={};reused.changes={};reused.limits={}
    reused.dis,reused.fadeout,reused.Mist,reused.Afterimage=nil,nil,false,false
    local fresh=New(R.classes.projectile,reused)
    assert(fresh.img and fresh.img==reused.renderImage,'复用状态没有重新绑定图片')
    if mode then assert(images==3 and geometry>40,'同图投影仍反复传图像名，或换图/复用漏绑定') end
    if mode=='attached' then assert(attached>15,'普通弹没有走绑定精灵绘制') end
    R.clear(c)
    return rows,draws,{projects=projects,images=images,geometry=geometry,attached=attached,finds=finds}
end
local slow,slowDraw=run(false)
for _,mode in ipairs({'fallback','attached'}) do
    local rows,draws,stats=run(mode)
    for i,row in ipairs(slow) do for key,value in pairs(row) do assert(rows[i][key]==value,'投影改变：'..mode..'/'..i..'/'..key) end end
    assert(#draws==#slowDraw,'弹雾/拖影/消弹绘制数量改变')
    for i,row in ipairs(slowDraw) do for key,value in ipairs(row) do assert(draws[i][key]==value,'绘制参数改变：'..mode..'/'..i..'/'..key) end end
    print(('MODE=%s PROJECT=%d IMAGE=%d GEOMETRY=%d ATTACHED=%d'):format(mode,stats.projects,stats.images,stats.geometry,stats.attached))
end
Render,SetImageState,FindResSprite,RenderSourceObjectImage=original.Render,original.SetImageState,original.FindResSprite,original.objectDraw
lstg.AndroidProjectBullet,lstg.AndroidRenderSprite,lstg.AndroidRenderAttachedSprite=original.project,original.draw,original.attached
print('PASS 春雪投影缓存、换图、复用、普通弹绑定绘制、弹雾/拖影/消弹及旧入口回退')
