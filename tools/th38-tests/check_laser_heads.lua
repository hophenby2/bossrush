-- 正式塔尔塔罗斯脚本的激光发射口；绘制、父体运动和清场，不访问玩家存档。
arg={'th38-laser-heads'}
local f=assert(io.open('tools/check_stage.lua'));local source=f:read('*a');f:close()
local cut=assert(source:find('if path == "--all" then',1,true))
assert(loadstring(source:sub(1,cut-1)))()
local R=dofile('mod/GAME/th38/runtime.lua')
player.A=0
local c=R.controller({_live=true,x=0,y=100,hp=15000},'L/stage5/boss2/8')
local rendered,blend={},{}
SetImageState=function(id,mode,alpha)blend[id]={mode,alpha}end
Render=function(id,x,y,rot,sx,sy)rendered[#rendered+1]={id,x,y,rot,sx,sy}end
laser.render=function()end
local head,emitter,count,separate
for _=1,650 do
    R.step(c)
    for _,s in ipairs(c.entities) do if s.kind=='beam' and s.alive then
        assert(s.head,'原作启用弹雾的固定激光缺少发射口')
        if not head then
            head=s;emitter=s.parent
            assert(emitter,'未覆盖原作绑定母体')
        end
    end end
    if head and head.alive then
        rendered={};R.classes.beam.render(head.native)
        local draw=assert(rendered[#rendered],'实际激光render没有绘制发射口')
        local h=head.head
        assert(draw[1]=='asl_birth_mist_7' and blend[draw[1]][2]==255,'发射口没有使用原作wh[6]及不透明度')
        assert(math.abs(draw[2]-(h.x-4.5)*48)<1e-8 and math.abs(draw[3]-(h.y+4.8)*48)<1e-8)
        assert(math.abs(h.parentRotation-emitter.rotation)<1e-8,'发射口没有跟随母体旋转')
        assert(draw[5]==h.size*.48 and draw[6]==h.size*.48,'发射口应保持原宽度，不能拉成激光长度')
        separate=separate or math.abs(h.x-head.x)+math.abs(h.y-head.y)>1
        count=(count or 0)+1
    end
end
assert(count and count>100 and separate,'未覆盖发射口与伸展尖端的分离')
head.life=-1;head.lineWidth=head.width*.4
rendered={};R.classes.beam.render(head.native)
for _,draw in ipairs(rendered) do
    assert(not draw[1]:match('^asl_birth_mist_'),'固定激光收束至半宽后发射口仍残留')
end
R.clear(c)
for b in pairs(R.objects) do assert(not IsValid(b),'清场后残留激光或发射口') end
print('PASS 塔尔塔罗斯实际激光头、原WH精灵、120Hz旋转/父体跟随、伸展分离及清场')
