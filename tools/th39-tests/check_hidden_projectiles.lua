-- 零像素输出只跳过绘制：运动、事件、绑定发弹与出生弹雾不能随之停止。
local runtime=arg[1] or 'mod/GAME/th39/runtime.lua'
arg={'th39-hidden-projectiles'}
local f=assert(io.open('tools/check_stage.lua','rb'));local src=f:read('*a');f:close()
local popen=io.popen;io.popen=function()return nil end
assert(loadstring(src:sub(1,assert(src:find('if path == "--all" then',1,true))-1)))()
io.popen=popen
local R=dofile(runtime);R.sound=function()end
local c=R.controller({_live=true,x=0,y=100},'146')
local e=c.emitters[1]
e.bindid,e.tiao,e.type,e.Mist,e.Outdispel=-1,1,52,false,false
e.alpha,e.wscale,e.hscale,e.sonspeed=100,1,1,3
local function state(mist)
    local s={};for k,v in pairs(e)do s[k]=v end
    s.controller,s.pattern,s.fx,s.fy,s.life=c,c.pattern,481,360,200
    s.Mist,s.Dispel,s.Outdispel=mist,false,false
    s.alpha,s.wscale,s.hscale,s.sonspeed=100,1,1,3
    return s
end
local function count()local n=0;for _ in pairs(c.bullets)do n=n+1 end;return n end
local s=state(false);local events=0
s.Sonevents=function(o,t)
    events=events+1
    if t==1 then o.alpha=0
    elseif t==2 then R.fire(e)
    elseif t==3 then o.alpha,o.wscale=100,0
    elseif t==4 then o.wscale=-1
    elseif t==5 then o.hscale=0
    elseif t==6 then o.hscale=-1 end
end
local b=New(R.classes.projectile,s);local before=count();local x,y=s.fx,s.fy
for frame=1,6 do
    b.class.frame(b)
    assert((not not b.hide)==(frame~=4 and frame~=6),'显隐状态没有跟随透明度或缩放：'..frame)
    assert(IsValid(b) and s.age==frame and events==frame,'隐藏对象停止了生命周期或事件')
    assert(s.fx~=x or s.fy~=y,'隐藏对象停止了运动');x,y=s.fx,s.fy
end
assert(count()==before+1,'隐藏对象的事件发弹被跳过')
assert(b.hscale<0 and b.vscale<0,'翻转图像被错误地当成零面积')

-- 源弹尺寸为0，15帧出生雾仍有独立的可见面积。
local mist=state(true);mist.wscale,mist.hscale=0,0
local fog=New(R.classes.projectile,mist)
assert(fog.hide,'出生瞬间透明对象仍进入绘制')
for frame=1,15 do fog.class.frame(fog);assert(not fog.hide,'出生弹雾被源弹零缩放隐藏：'..frame)end
fog.class.frame(fog);assert(fog.hide,'雾化结束后仍绘制零面积弹体')
mist.wscale,mist.hscale=1,1;fog.class.frame(fog)
assert(not fog.hide and fog.colli,'重新显现时没有恢复绘制或判定')
R.clear(c)
print('PASS 透明/零面积跳过绘制、恢复可见、负缩放、隐藏期间运动/事件发弹与15帧出生雾')
