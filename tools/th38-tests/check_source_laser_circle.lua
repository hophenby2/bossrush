-- 宿主Bomb/换卡圈必须使用雪莲华的真实纵轴和历史点，不能切出脱离源控制器的THlib残段。
arg={'th38-source-laser-circle'}
local f=assert(io.open('tools/check_stage.lua'));local src=f:read('*a');f:close()
assert(loadstring(src:sub(1,assert(src:find('if path == "--all" then',1,true))-1)))()
local R=dofile('mod/GAME/th38/runtime.lua')
OriginalBulletVisual={is_cancelling=dofile('THlib/bullet/cancel_state.lua')}
dofile('THlib/bullet/clearbullet.lua')
local testLasers={}
object.LaserDo=function(fn) for _,o in ipairs(testLasers) do if IsValid(o) then fn(o) end end end
object.BulletDo=function() end;object.IndesDo=function() end
laser.CutOnRadius=function() error('原作激光被切成无源状态的THlib残段') end
item={obj={faith_minor={}}}
local function bomb(b,r,force)
    testLasers={b}
    bomb_bullet_killer.frame({x=b.x,y=b.y,a=r or 10000,timer=0,kill_indes=force})
end
local function find(path,mode)
    local c=R.controller({_live=true,x=0,y=100,hp=15000},path)
    for _=1,700 do
        R.step(c)
        for _,s in ipairs(c.entities) do
            if s.kind=='beam' and s.beamMode==mode and s.lineLength>.3 and (mode==1 or not s.lineGrowing) then
                return c,s
            end
        end
    end
    error('实际阶段没有生成已生效激光：'..path)
end
local c,s=find('L/stage2/boss2/2',0)
local b,width=s.native,s.width
bomb(b)
assert(IsValid(b) and s.native==b and s.alive,'移动激光在原作收束前被宿主按出生点删除')
assert(s.lineLength<=.08*s.width and s.width==width,'移动激光未缩短纵轴或误改横向宽度')
R.step(c);assert(not s.alive,'纵轴收束完成后未按源寿命删除')
R.clear(c)
c,s=find('L/stage2/boss2/1',1)
b=s.native;local length=s.lineLength
s.invincible=0;s.lineActive=false;bomb(b)
assert(s.lineLength==length and IsValid(b),'预警期固定激光被普通圈消除')
s.lineActive=true;s.invincible=1;bomb(b)
assert(s.lineLength==length and IsValid(b),'原作不可消固定激光被普通Bomb清除')
bomb(b,10000,true)
assert(s.lineLength<.04 and s.native==b and IsValid(b),'强制清场没有按真实纵轴缩短固定激光')
R.clear(c)
-- 曲线的圆圈只清圈内历史点，不能因为弹头在圈内就删除整条曲线。
local c={closed=false,entities={},emitters={},byName={}}
local s={kind='curve',alive=true,c=c,x=4.5,y=-4.8,color=0,width=1,laserStyle=0,drawLayer=0}
local b=New(R.classes.curve,s);c.entities[1]=s
s.path={{x=0,y=0},{x=1,y=0},{x=100,y=0}}
bomb(b,10)
assert(s.path[1].dead and s.path[2].dead and not s.path[3].dead,'曲线未按原历史点逐点消除')
assert(IsValid(b) and s.native==b and s.alive,'曲线被宿主按出生点整条删除')
s.invincible=1;s.path[1].dead=nil;bomb(b,10)
assert(not s.path[1].dead,'不可消曲线被普通圈消除')
bomb(b,10,true);assert(s.path[1].dead,'强制清场未清理不可消曲线的圈内点')
s.invincible=0;s.path[1].dead=nil
testLasers={b}
bullet_cleaner.frame({x=0,y=0,a=10,time=0,time2=2,timer=0,into='Del',indes=false})
assert(s.path[1].dead and not s.path[3].dead and IsValid(b),'换卡圈绕过了源曲线消弹入口')
R.clear(c)
print('PASS 雪莲华宿主Bomb/换卡圈：实际移动/固定激光、预警/不可消状态、强制清场及曲线历史点；无宿主残段')
