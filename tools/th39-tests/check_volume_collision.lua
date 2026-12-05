-- 对照原作 VolumeJudge 的矩形、核心区、四边推挤、旋转及负缩放。
local V=dofile('mod/GAME/th39/volume_collision.lua')
function cos(x) return math.cos(math.rad(x)) end
function sin(x) return math.sin(math.rad(x)) end
local checks=0
local function check(ok,label) assert(ok,label);checks=checks+1 end
local function near(x,y,label) check(math.abs(x-y)<1e-7,label..'：'..x..' / '..y) end
local p=dofile('mod/GAME/th39/patterns/443.lua').types[16]
check(p[7]==0 and p[13]==140 and p[14]==390 and p[15]==90,'原作石碑实体参数改变')
local s={fx=481,fy=480,previousX=481,previousY=480,wscale=1,hscale=1}
local hit,x,y=V.judge(p,s,481,100,481,200,0)
check(hit,'原作石碑圆半径为零，但矩形核心仍须命中')
hit,x,y=V.judge(p,s,400,200,414,200,0)
check(not hit,'石碑边缘应先阻挡');near(x,413,'左侧阻挡');near(y,200,'左侧纵坐标')
hit,x,y=V.judge(p,s,560,200,551,200,0)
check(not hit,'右侧边缘应阻挡');near(x,553,'右侧阻挡')
hit,x,y=V.judge(p,s,481,100,481,125,0)
check(not hit,'上侧边缘应阻挡');near(y,122,'上侧阻挡')
hit,x,y=V.judge(p,s,481,530,481,510,0)
check(not hit,'下侧边缘应阻挡');near(y,512,'下侧阻挡')
hit=V.judge(p,s,413,200,413,200,0);check(not hit,'贴左边缘不应触碰核心')
hit=V.judge(p,s,553,200,553,200,0);check(not hit,'右边界为半开区间')
for _,ws in ipairs({-1,1}) do for _,hs in ipairs({-1,1}) do
    s.wscale,s.hscale=ws,hs
    local lx=(p[11]+p[13]/2-p[5])*ws
    local ly=(p[12]+p[14]/2-p[6])*hs
    for _,degree in ipairs({0,45,90,180,270}) do
        local x=s.fx+lx*cos(degree)-ly*sin(degree)
        local y=s.fy+ly*cos(degree)+lx*sin(degree)
        check(V.judge(p,s,x,y,x,y,degree),'旋转/翻转后核心区丢失')
    end
end end
s.wscale,s.hscale=1,1;s.previousX=478
hit,x,y=V.judge(p,s,400,200,414,200,0)
check(not hit,'移动实体的边缘不应直接算核心命中');near(x,410,'移动实体额外向外推开原作速度距离')
-- 使用正式弹体 frame 检查矩形判定接入，而非仅单独调用几何函数。
local file=assert(io.open('tools/check_stage.lua','rb'));local src=file:read('*a');file:close()
arg={'th39-volume-collision'}
local popen=io.popen;io.popen=function()end
assert(loadstring(src:sub(1,assert(src:find('if path == "--all" then',1,true))-1)))()
io.popen=popen
local R=dofile('mod/GAME/th39/runtime.lua');R.sound=function()end
local c=R.controller({_live=true,x=0,y=100},'443')
local state={};for k,v in pairs(c.emitters[1])do state[k]=v end
state.controller,state.pattern,state.type,state.life=c,c.pattern,167,1000
state.fx,state.fy,state.wscale,state.hscale=481,480,1,1
state.alpha,state.head,state.Invincible,state.Withspeedd,state.Mist=100,270,true,false,false
state.sonspeed,state.sonaspeed=0,0;state.Sonevents=nil
local b=New(R.classes.projectile,state)
check(b.group==GROUP.INDES and not b.colli,'大楼不应进入可射击敌机组，也不能用零圆半径代替实体判定')
player._live,player.death,player.protect,player.hit=true,0,0,nil
local hits,touchRebases=0,0
player.class={colli=function()hits=hits+1 end}
player.x,player.y=(481-481)*2/3,(360-200)*2/3
b.class.frame(b);check(hits==1,'正式弹体更新漏掉大楼矩形命中')
state.head=270;state.alpha=0;b.class.frame(b)
check(hits==1,'透明大楼还在判定')
state.alpha=100
player.__collision_previous_x,player.__collision_previous_y=(400-481)*2/3,(360-200)*2/3
player.x,player.y=(414-481)*2/3,(360-200)*2/3
AndroidInput={rebaseMovementTarget=function(o)check(o==player,'触控阻挡作用到了别的对象');touchRebases=touchRebases+1 end}
b.class.frame(b)
check(hits==1 and touchRebases==1,'大楼边缘应阻挡并同步触屏目标')
near(player.x,(413-481)*2/3,'正式弹体更新后的左侧阻挡位置')
state.alpha=100;c.effectLayer=LAYER.PLAYER_BULLET
player.x,player.y=0,(360-200)*2/3
b.class.frame(b);check(hits==1,'自机演出不应套用敌方实体判定')
R.clear(c)
print('PASS 永夜石碑矩形核心、四边阻挡、旋转、负缩放、移动挤压和触屏接入：'..checks..'项')
