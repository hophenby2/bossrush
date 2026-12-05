-- 使用实际一、二、四面关底发射器，检查透明轨迹载体与使魔判定是否分离。
local f=assert(io.open('tools/check_stage.lua','rb'));local src=f:read('*a');f:close()
arg={'th39-familiar-collision'}
local popen=io.popen;io.popen=function()end
assert(loadstring(src:sub(1,assert(src:find('if path == "--all" then',1,true))-1)))()
io.popen=popen
enemybase.init=function(o,hp) o.hp,o.maxhp,o.group,o.colli=hp,hp,GROUP.ENEMY,false end
local R=dofile('mod/GAME/th39/runtime.lua');R.sound=function()end
local C=NativeActorCollision or dofile('THlib/native_actor_collision.lua')
local checks=0
local function check(ok,label) assert(ok,label);checks=checks+1 end
for _,case in ipairs({{'142',4,{2,1300}},{'244',1,{15,1200,0,'false','true'}},{'441',1,{45,300}}}) do
    local c=R.controller({_live=true,x=0,y=70},case[1],false,{[case[2]]=case[3]})
    local adult,transparent,protected=0,0,0
    for tick=1,240 do
        R.tick(c)
        local list={};for b in pairs(c.bullets) do list[#list+1]=b end
        for _,b in ipairs(list) do if IsValid(b) and b.class.frame then
            b.class.frame(b)
            local s=b.mhj
            if IsValid(b) and s.familiar then
                check(s.Invincible,'使魔轨迹载体不能被通用消弹删除')
                check(b.colli==(s.age>=20),'受弹出生保护期不正确')
                if s.age>=20 then
                    check(not b.native_actor_collision.noDamage,'未遮罩的使魔不能受弹')
                    if s.age<=60 then
                        protected=protected+1
                        check(b.group==GROUP.NONTJT and b.native_actor_collision.noContact,'出生六十帧内仍有体术')
                    else
                        adult=adult+1
                        if s.alpha<=99 then transparent=transparent+1 end
                        check(b.group==GROUP.ENEMY and not b.native_actor_collision.noContact,'成年使魔应受弹且有体术')
                        local point={x=b.x,y=b.y,A=99}
                        check(C.contact(point,b),'使魔中心缺失体术')
                        point.x=b.x+b.native_actor_collision.contact[1]+.01
                        check(not C.contact(point,b),'使魔体术不应扩大自机半径')
                    end
                end
            end
        end end
    end
    check(adult>0 and transparent>0 and protected>0,'实际卡片未覆盖透明载体及完整出生阶段：'..case[1])
    print(case[1]..' 成年使魔帧='..adult..' 透明载体帧='..transparent)
    R.clear(c)
end
-- Familiar.IsInWudi 仅对受弹读取中心遮罩，体术不随遮罩消失。
local Mask=dofile('mod/GAME/th39/background_mask.lua')
local mask={kind='cover',active=true,maskOn=true,maskType=2,parentid=0,x=20,y=40,halfw=10,halfh=20}
local c={time=1,offsetx=5,offsety=7,emitters={mask}}
check(Mask.masked(c,0,25,47),'矩形内部应遮罩')
check(not Mask.masked(c,0,35,47),'矩形边界不应遮罩')
mask.maskType=1;c.time=2
check(not Mask.masked(c,0,25,47) and Mask.masked(c,0,35,47),'显示遮罩内外颠倒')
mask.maskMutex=true
check(Mask.masked(c,1,25,47) and not Mask.masked(c,1,35,47),'跨层互斥遮罩颠倒')
mask.maskType=2;mask.Circle=true;c.time=3
check(not Mask.masked(c,0,34,65),'椭圆不能套用矩形范围')
mask.Circle=false;mask.degree=90;c.time=4
check(Mask.masked(c,0,40,47) and not Mask.masked(c,0,25,62),'旋转遮罩范围错误')
local parent={_live=true};local child={kind='cover',active=true,maskOn=true,maskType=2,parentid=0,x=20,y=40,halfw=10,halfh=20,bound_source={}}
c.emitters={{kind='cover',Deepbind=true,children={[parent]=child}}};c.time=5
check(Mask.masked(c,0,25,47),'引擎弹体未设置 alive 字段时，深绑定遮罩不应失效')
parent._live=false;c.time=6
check(not Mask.masked(c,0,25,47),'已删除弹体的深绑定遮罩没有清理')
-- 随机模式宿主自机也要使用原作点判定，不能被引擎粗筛扩张体术范围。
local file=assert(io.open('THlib/player/player_system.lua','rb'));local text=file:read('*a');file:close()
system={};assert(loadstring(text:sub(assert(text:find('local function cancel_contact_bullet',1,true)),assert(text:find('---更新target目标',1,true))-1)))()
PlayerRespawn={locked=function()return false end}
local actor={_live=true,x=0,y=0,colli=true,group=GROUP.ENEMY}
C.bind(actor,10,10,'box',3,3,'ellipse',true)
local point={death=0,protect=1,x=3.1,y=0,A=2}
local accepted=0
local sys=setmetatable({player=point},{__index=system})
sys.doColliAfterEvent=function()accepted=accepted+1 end
system.colli(sys,actor);check(accepted==0,'宿主自机未过滤体术粗筛扩大的范围')
point.x=0;system.colli(sys,actor);check(accepted==1,'宿主自机漏掉使魔中心接触')
actor.native_actor_collision.noContact=true;system.colli(sys,actor)
check(accepted==1,'宿主自机忽略了使魔出生期的体术保护')
print('PASS 永夜使魔实际发射、出生保护、透明载体、受弹/体术和中心遮罩：'..checks..'项')
