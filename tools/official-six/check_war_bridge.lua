-- 独立边界验证：原生量化、跨帧不累积的混沌、换边/复用、曲线及前后景合成。
local ffi=require('ffi');local N=dofile('mod/GAME/original/rogue_affix_bridge.lua')
local P=dofile('mod/GAME/original/pc98/rogue_raster.lua');local total=0
local function check(ok,why)total=total+1;assert(ok,why)end
local function near(x,y,e)check(math.abs(x-y)<(e or 1e-5),tostring(x)..' / '..tostring(y))end
local function word(n)return(n+32768)%65536-32768 end
local fp=ffi.new('float[1]');local function float(n)fp[0]=n;return tonumber(fp[0])end
lstg={var={rogue_run={mode='affixed',seed=78437,current=1,affix_time=0}}}
local active,rate=true,1
RogueAffixes={enabled=function()return active end,motionRate=function(_,_,_,laser)return rate end}
local A=RogueAffixes
near(N.radius11({definition={collision_size=8}}),4)
near(N.radius11({definition={collision_size=8},collision_round=true}),8)
near(N.radius11({definition={collision_size=8},collision_size=12}),6)
for _,game in ipairs({2,4,5,11,12,16})do
 for _,factor in ipairs({.8,1.2,.5,1,1.1})do
  N.clear();rate=factor;A.chaos=false
  local b={x=320,y=480};local x,y=b.x,b.y
  for frame=1,1000 do
   local ox,oy=N.position(game,b);b.x,b.y=b.x+5,b.y-3;N.move(game,b,ox,oy,4)
   if game<6 then near(b.x,word(320+math.floor(frame*5*factor)),1.01);near(b.y,word(480-math.floor(frame*3*factor)),1.01)
   else x,y=float(x+5*factor),float(y-3*factor);near(b.x,x);near(b.y,y)end
  end
 end
 N.clear();rate=1;A.chaos=true
 local b={x=0,y=0};local unit=game<6 and 16 or 1
 for frame=1,2000 do
  lstg.var.rogue_run.affix_time=frame
  N.before(game);near(b.x,game<6 and word((frame-1)*5)or(frame-1)*5);near(b.y,0)
  local ox,oy=N.position(game,b);b.x=game<6 and word(b.x+5)or b.x+5;N.move(game,b,ox,oy,4)
  local dx=game<6 and word(b.x-(frame*5))or b.x-frame*5
  check((dx/unit)^2+(b.y/unit)^2<=1.2,'混沌必须落在一像素圆盘内（含原生量化误差）')
  -- 后续原作换边必须保留，只去掉本次附加偏移。
  b.x=game<6 and word(b.x+128)or b.x+128;N.before(game)
  near(b.x,game<6 and word(frame*5+128)or frame*5+128);b.x=game<6 and word(b.x-128)or b.x-128
 end
 local ox,oy=N.position(game,b);N.move(game,b,ox,oy,4);N.spawn(b);b.x,b.y=123,456;N.before(game)
 near(b.x,123);near(b.y,456)
 N.clear();active=false;b.x,b.y=10,20;N.move(game,b,0,0,4);near(b.x,10);near(b.y,20);active=true
end
N.clear();A.chaos=false;rate=.8
local key={};local p={x=10,y=0};N.path(16,key,p)
for frame=1,100 do p={x=10+frame*5,y=frame*3};N.path(16,key,p);near(p.x,10+frame*4,1e-3);near(p.y,frame*2.4,1e-3)end
local fn=N.preparation(function()local b={x=10,y=20};N.move(11,b,0,0);near(b.x,10);error('预热错误')end)
local ok=pcall(fn);check(not ok and not N.suppressed,'预热失败也须还原作用域')
local page=ffi.new('uint8_t[?]',32768*8);local labels=ffi.new('uint8_t[?]',32768*8)
local colors={[0]={40,60,80},[1]={128,64,32}}
A.black_bullets=true;A.white_bullets=false;A.giant_bullets=false
P.begin(page,5,1,labels);P.select(page,true,false);P.write(page,0,1);page[0]=1;labels[0]=1
local n=P.resolve(page,0,colors,'foreground');near(math.floor(n/16777216),128);check(n%16777216==0,'黑化前景必须只写轮廓覆盖')
check(P.resolve(page,0,colors,'background')==4278190080+40+60*256+80*65536,'背景保留弹层下面的原色')
A.white_bullets=true;A.black_bullets=false;n=P.resolve(page,0,colors,'foreground');check(n==128+128*256+128*65536+128*16777216,'白化必须预乘透明度')
P.select(page,false,false);P.write(page,0,0);check(not P.covered(page,0),'后画的道具/激光须遮住词条弹层')
A.giant_bullets=true;A.white_bullets=false;P.begin(page,5,2,labels);check(P.giant(page,320,200,false),'大玉应提交真实64像素纹理')
local touched=false;for y=168,231 do for x=288,351 do if P.covered(page,y*640+x)then local v=P.resolve(page,y*640+x,colors,'foreground');check(math.floor(v/16777216)==0,'加算大玉不遮住其下的项目自机');touched=true end end end
check(touched,'大玉不能为空')
P.begin(page,5,3,labels);P.giant(page,32,200,false)
local clipped,visible=false,false
for y=168,231 do for x=0,63 do if P.covered(page,y*640+x)then
 local value=P.resolve(page,y*640+x,colors,'foreground',x,y)
 if x<32 then check(value==nil,'大玉不能越过原生战斗边界遮住HUD');clipped=true else check(value~=nil,'战斗区内的大玉不能被裁掉');visible=true end
end end end
check(clipped and visible,'裁切夹具必须跨过原生战斗边界')
N.clear();check(not next(P.pages),'切卡清除像素覆盖')
-- TH02原生Bomb周期伤害也须进入战记HP/不死口径；普通敌机不受Boss不死影响。
NativeActorCollision={}
local Project2=dofile('mod/GAME/original/2/project_player.lua')
local hpFactor,immortal=1,1
GameHPScale={targetFactor=function()return hpFactor end}
A.damageRate=function(o)return o.IsBoss and immortal or 1 end
lstg.var.rogue_run.source_hp=true
for _,hp in ipairs({.8,1,1.2})do for _,inv in ipairs({0,.5,1})do for _,enemy in ipairs({false,true})do
 hpFactor,immortal=hp,inv
 local m={project_rows={}};local owner={};local w={in_enemies=enemy,context={bombing=true,stage_frame=0},player={shots={bomb_mask=0}},score={delta=0},enemies={}}
 local damage=0
 for frame=1,101 do m.project_counts={};w.context.stage_frame=frame;damage=damage+Project2.damage(m,w,0,0,16,16,owner)end
 local expected=math.floor(101*(enemy and 1 or inv)/hp+1e-8)
 check(damage==expected,'原生Bomb的HP/不死倍率：'..damage..' / '..expected)
end end end
N.clear();A.chaos=true;rate=1.2
local bullet={x=10,y=20};N.move(11,bullet,0,0,4,false,true)
near(bullet.x,12);near(bullet.y,24);check(not next(N.pending),'额外连续位移不能提前附加混沌')
-- 幽香的可击破十字是独立敌机；不死只作用于Boss与镜像本体。
local Entities=dofile('mod/GAME/original/pc98/th04_yuuka6_entities.lua')
local entities=Entities.new();assert(Entities.add_cross(entities,1000,1000,64,10));local hitOwner
Entities.update(entities,{bullets={player_x=5000,player_y=5000},hit=function(x,y,rx,ry,owner)hitOwner=owner;return 0 end},{},{},{})
check(hitOwner==entities.slots[0],'原生命中必须保留可击破十字的独立所有者')
local Project4=dofile('mod/GAME/original/4/project_player.lua');local owner={};local session={project_rows={},project_counts={}}
Project4.damage(session,{},'minion',owner,0,0,128,128,false)
check(not session.project_rows[owner][1].IsBoss,'十字不能继承Boss不死')
session.project_counts={};Project4.damage(session,{},'boss',owner,0,0,128,128,false)
check(session.project_rows[owner][1].IsBoss,'Boss镜像仍然受不死影响')
print('原生战记桥接边界检查通过：'..total..'项')
