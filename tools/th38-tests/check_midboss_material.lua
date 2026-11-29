-- 一面中Boss第一非：中玉60tick直接换材质；danmu1必须始终在蓝绿弹的danmu2下面。
arg={'th38-midboss-material'}
local f=assert(io.open('tools/check_stage.lua'));local src=f:read('*a');f:close()
assert(loadstring(src:sub(1,assert(src:find('if path == "--all" then',1,true))-1)))()
local R=dofile('mod/GAME/th38/runtime.lua')
local drawBlend,drawAlpha,draws
SetImageState=function(_,blend,a) drawBlend,drawAlpha=blend,a end
Render=function() draws=(draws or 0)+1 end
for _,native in ipairs({false,true}) do
    local projected=0
    lstg.AndroidProjectBullet=native and function(b,img,x,y,rot,sx,sy,a,bb,layer,group,colli)
        if img~=nil then b.img=img end
        b.x,b.y,b.rot,b.hscale,b.vscale=x,y,rot,sx,sy
        b.a,b.b,b.layer,b.group,b.colli=a,bb,layer,group,colli
        projected=projected+1
    end or nil
    local host={_live=true,x=0,y=110.4,hp=5000,maxhp=5000}
    local c=R.controller(host,'L/stage1/boss1/1')
    local middle,knife,before,after
    for _=1,480 do
        R.step(c)
        for _,s in ipairs(c.entities) do if s.kind=='bullet' then
            local expected=s.shape==22 and -1 or 0
            assert(s.drawLayer==expected and s.native.layer==LAYER.ENEMY_BULLET+expected*.1,'出生或对象池复用时丢失原作绘制层')
            if s.shape==22 and s.color==14 and not middle then middle=s end
            if s.shape==6 and (s.color==4 or s.color==6) then knife=s end
        end end
        if not after and middle and middle.alive and (middle.age==59 or middle.age==60) then
            assert(knife and IsValid(knife.native),'没有进入蓝绿弹与中玉同时在场的实际路径')
            assert(middle.native.layer<knife.native.layer,('中玉没有按原作danmu1绘制在蓝绿弹下面：%s/%s，原层=%s/%s，安卓=%s')
                :format(tostring(middle.native.layer),tostring(knife.native.layer),tostring(middle.drawLayer),tostring(knife.drawLayer),tostring(native)))
            drawBlend,drawAlpha,draws=nil,nil,0
            R.classes.projectile.render(middle.native)
            assert(draws==1 and math.abs(drawAlpha-255)<1e-8,'切材质时错误加入透明度渐变')
            assert(middle.scaleX==1 and middle.scaleY==1,'切材质时错误改变弹体大小')
            if middle.age==59 then
                assert(drawBlend=='mul+screen','第59tick必须仍使用高光材质');before=true
            else
                assert(drawBlend=='','第60tick必须直接切为普通材质');after=true
            end
        end
    end
    assert(before and after,'没有覆盖中玉实际出生后的59/60tick')
    assert(not native or projected>0,'没有经过安卓批量投影接口')
    R.clear(c)
    assert(R.bulletCount==0,'专项结束后仍残留子弹')
end
lstg.AndroidProjectBullet=nil
print('PASS 一面中Boss第一非：中玉59/60tick材质切换、原始透明度/尺寸、上下层序及安卓投影路径')
