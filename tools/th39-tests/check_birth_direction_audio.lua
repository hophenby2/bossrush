-- 原作 Barrage.Update 在首次积分前以 speedd 初始化 head；Familiar.Die 仅在击破时播 enep00。
arg={'th39-birth-audio'}
local f=assert(io.open('tools/check_stage.lua','rb'));local setup=f:read('*a');f:close()
local popen=io.popen;io.popen=function()return nil end
assert(loadstring(setup:sub(1,assert(setup:find('if path == "--all" then',1,true))-1)))()
io.popen=popen
dofile('THlib/lib/Ltask.lua')
local R=dofile('mod/GAME/th39/runtime.lua')
local D=dofile('mod/GAME/th39/catalogue.lua')
player._live=false -- 本专项只检查弹体时序，不触发自机激光命中和擦弹。
local sounds={}
R.sound=function(name,x) sounds[#sounds+1]={name,x} end
local function near(a,b,label) assert(math.abs(a-b)<1e-7,label..': '..a..' / '..b) end
local rawNew=New
local objects,births,fogFrames,movingFrames={},0,0,0
New=function(class,...)
    local b=rawNew(class,...);objects[#objects+1]=b
    local s=b.mhj
    if class==R.classes.projectile and s.Withspeedd then
        near(b.rot,-(s.sonspeedd+90),'首次绘制未使用原作发射角')
        assert(s.mx==nil and s.my==nil,'为了初始化贴图而提前积分速度')
        births=births+1
    end
    return b
end
math.randomseed(648)
local card
for _,ch in ipairs(D.chapters)do for _,group in ipairs(ch.bosses)do
    for _,entry in ipairs(group.cards)do if entry.id==39054 then card=entry end end
end end
local configs={};for slot,config in pairs(assert(card).familiars)do configs[tonumber(slot)]=config end
local controllers={}
for _,track in pairs(card.tracks)do
    controllers[#controllers+1]=R.controller({_live=true,x=0,y=100},track[1].pattern,false,configs)
end
for frame=1,1000 do
    for _,c in ipairs(controllers)do R.tick(c)end
    local count=#objects
    for i=1,count do
        local b=objects[i];local s=b.mhj
        if IsValid(b) and b.class.frame then
            local x,y=s and s.fx,s and s.fy
            b.class.frame(b)
            if IsValid(b) and b.class==R.classes.projectile and s.Withspeedd then
                if s.Mist and s.age<=15 then
                    near(b.rot,-(s.sonspeedd+90),'出生雾期间方向跳变')
                    near(s.fx,x,'出生雾提前横移');near(s.fy,y,'出生雾提前纵移')
                    fogFrames=fogFrames+1
                elseif s.mx~=nil then
                    near(b.rot,-(math.deg(math.atan2(s.my,s.mx))+90),'移动后未使用实际速度方向')
                    movingFrames=movingFrames+1
                end
            end
        end
    end
    local n=0
    for i=1,#objects do if IsValid(objects[i])then n=n+1;objects[n]=objects[i]end end
    for i=#objects,n+1,-1 do objects[i]=nil end
end
assert(births>100 and fogFrames>100 and movingFrames>100,'未覆盖难题三的使魔发弹及出生/运动窗口')
for _,c in ipairs(controllers)do R.clear(c)end
print(('PASS 难题三648/6481：出生%d发，雾化%d弹帧，移动%d弹帧'):format(births,fogFrames,movingFrames))

-- 使用三面通常一中的可击破兔子，分别走击破、自然到期和清场。
local c=R.controller({_live=true,x=0,y=100},'341',false,{[1]={29,1300},[2]={39,200}})
objects={}
for _=1,180 do
    R.tick(c)
    local count=#objects
    for i=1,count do local b=objects[i];if IsValid(b) and b.class.frame then b.class.frame(b)end end
end
local rabbits={}
for _,b in ipairs(objects)do if b.class==R.classes.familiar and b.mhj.familiar==2 then rabbits[#rabbits+1]=b end end
assert(#rabbits>=2,'未生成原作可击破兔子')
sounds={};local rabbit=rabbits[1];local x=rabbit.mhj.fx-145
rabbit.hp=0;rabbit.class.kill(rabbit)
assert(#sounds==1 and sounds[1][1]=='enep00','击破兔子没有播放原作死亡音')
near(sounds[1][2],x,'死亡音声像坐标')
sounds={};rabbit=rabbits[2];rabbit.mhj.life=0
for _=1,80 do if IsValid(rabbit)then rabbit.class.frame(rabbit)end end
assert(not IsValid(rabbit),'使魔寿命结束后未回收')
assert(#sounds==0,'使魔自然到期错误播放击破音')
R.clear(c)
assert(#sounds==0,'切卡清场错误播放击破音')
New=rawNew
print('PASS 三面兔子击破音、原声像、到期及清场静音')
