-- 四面两路线的反色刀弹必须使用原Alpha、红边黑芯；材质事件按原作最后一次替换。
arg={'th38-bullet-inverse'}
local f=assert(io.open('tools/check_stage.lua'));local source=f:read('*a');f:close()
assert(loadstring(source:sub(1,assert(source:find('if path == "--all" then',1,true))-1)))()
local R=dofile('mod/GAME/th38/runtime.lua')
local states={}
SetImageState=function(id,blend,a,r,g,b)states[id]={blend,a,r,g,b}end
Render=function()end
local function material(s,target,value)
    R.events(s,{{1,1,0,0,0,0,0,0,target,1,value,0,1,1,1,0}},0,true)
end
local knives=0
for _,route in ipairs({'A','B'}) do for _,phase in ipairs({2,6}) do
    local c=R.controller({_live=true,x=0,y=110,hp=5000,maxhp=5000},'L/stage4/boss'..route..'/'..phase)
    local knife
    for tick=1,1200 do
        R.step(c)
        for _,s in ipairs(c.entities) do
            if s.kind=='bullet' and s.shape==18 and s.invert==1 then knife=s;break end
        end
        if knife then break end
    end
    local s=assert(knife,'实际四面路径没有生成刀弹')
    assert(s.drawMaterial==2 and s.native.img=='asl_inv_b302','出生时反色材质丢失')
    local bottom
    for _,other in ipairs(c.entities) do
        if other.kind=='bullet' and other.shape==18 and other.color==0 and other.drawMaterial==0 then bottom=other;break end
    end
    assert(bottom and bottom.scaleX>s.scaleX and s.native.layer>bottom.native.layer,
        '反色刀芯没有覆盖同层更宽的红色底刀')
    s.red,s.green,s.blue,s.alpha=0,30,80,80
    R.classes.projectile.render(s.native)
    local draw=assert(states[s.native.img])
    assert(draw[1]=='' and draw[2]==255 and draw[3]==255 and draw[4]==255 and draw[5]==255,
        '反色材质错误叠加顶点色或透明度')
    material(s,15,1);assert(s.drawMaterial==1,'高光事件没有替换反色材质')
    material(s,16,1);assert(s.drawMaterial==2,'反色事件没有替换高光材质')
    material(s,15,0);assert(s.drawMaterial==0,'关闭高光应直接恢复普通材质')
    material(s,16,0);assert(s.drawMaterial==0,'关闭反色应直接恢复普通材质')
    knives=knives+1;R.clear(c);assert(R.bulletCount==0)
end end
print('PASS 四面A/B两路线四组实际反色刀弹、原Alpha/顶点色、材质覆盖与对象池清场：'..knives)
