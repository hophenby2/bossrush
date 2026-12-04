-- 实际弹幕的消弹提交、首帧混合、缩放及黑化分类；不访问玩家存档。
arg={'bullet-cancel-presentation'}
local f=assert(io.open('tools/check_stage.lua'));local source=f:read('*a');f:close()
assert(loadstring(source:sub(1,assert(source:find('if path == "--all" then',1,true))-1)))()
local Spring=dofile('mod/GAME/th37/runtime.lua')
local c=Spring.controller({_live=true,x=0,y=100},'191',true)
local shot
for t=1,100 do
    Spring.tick(c)
    for b,s in pairs(Spring.objects)do if s.kind=='projectile' and IsValid(b)then shot=b;break end end
    if shot then break end
end
assert(shot,'没有覆盖春雪实际发射的普通弹')
local oldState,oldRender=SetImageState,Render
local blends,draws={},{}
SetImageState=function(img,blend)blends[img]=blend end
Render=function(img,x,y,rot,sx,sy)draws[#draws+1]={img,blends[img],sx,sy}end
Spring.classes.projectile.del(shot) -- 在投影之后删除，当前显示帧不能再依赖下一次frame同步。
Spring.classes.projectile.render(shot)
local effect=assert(draws[#draws])
assert(effect[1]:match('^mhj2_dis_')and effect[2]=='mul+add','春雪首帧消弹仍以普通混合显示黑底')
assert(effect[3]==1.1 and effect[4]==1.1,'春雪32像素消弹图应使用原始1.1倍缩放')
Spring.clear(c)
SetImageState,Render=oldState,oldRender
local Snow=dofile('mod/GAME/th38/runtime.lua')
player.colli=false;player.A=0
local normal,guang,lines,dam=0,0,0,0
for _,path in ipairs({'L/stage5/boss2/6','L/stage5/boss2/8'})do
    c=Snow.controller({_live=true,x=0,y=100,hp=15000},path)
    local tested=false
    for t=1,800 do
        Snow.step(c)
        for _,s in ipairs(c.entities)do if s.kind=='bullet' and s.alive then
            if not s.affixLaser then normal=normal+1 end
            if path:match('/6$')and s.shape==8 then
                assert(s.affixLaser,'神说的长光束未标成词条显示例外');guang=guang+1
                if not tested then
                    assert(s.scaleY>s.scaleX*4,'没有覆盖长宽不同的真实光束')
                    Snow.effects.endBullet(s)
                    local p=assert(c.end_effects[#c.end_effects])
                    assert(math.abs(p.size-s.dispelSize*s.scaleX)<1e-7,'消弹图大小误乘光束长轴')
                    tested=true
                end
            elseif path:match('/8$')and s.shape==22 then
                assert(s.affixLaser,'塔尔塔罗斯的预警光线仍当作普通弹黑化');lines=lines+1
            elseif path:match('/8$')and s.shape==24 then
                assert(s.affixLaser,'塔尔塔罗斯的伸展光束仍当作普通弹黑化');dam=dam+1
            end
        end end
    end
    Snow.clear(c)
end
assert(normal>0 and guang>0 and lines>0 and dam>0,'实际卡片的普通弹/光束/预警覆盖不完整')
-- 独立消弹列表分开绘制；未黑化的预警/光束特效不能被普通弹的黑化批次带进去。
RogueAffixes={black_bullets=true}
c={time=0}
local function finish(exempt)
    Snow.effects.endBullet({kind='bullet',dispel=1,c=c,x=4.5,y=-4.8,shape=8,color=0,
        scaleX=2,scaleY=10,dispelSize=1,affixLaser=exempt})
end
finish(false);finish(true)
assert(c.end_effects[1].black and not c.end_effects[2].black,'普通弹和光束消弹混入同一黑化批次')
assert(c['end-black_effects_renderer']._affix_enemy_cancel,'黑色消弹没有独立的无判定绘制对象')
Snow.effects.clear(c)
print('PASS 春雪首帧加色/原始消弹尺寸，神说宽度缩放，塔尔塔罗斯实际预警/光束，独立黑化消弹批次')
