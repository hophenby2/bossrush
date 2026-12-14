-- 采集器输出必须能还原正式碰撞入口；不使用“字段存在”代替几何验收。
cos=function(a)return math.cos(a*math.pi/180)end
sin=function(a)return math.sin(a*math.pi/180)end
GROUP={ENEMY=2,NONTJT=6,ENEMY_BULLET=1,INDES=5,LASER=10}
GetAttr=function(o,k)return o.engine and o.engine[k]~=nil and o.engine[k] or o[k]end
local G=dofile('macos/lua/threat_capture_geometry.lua')
local function collect(o,contactPrepared,volumeContext)
    local rows={}
    G.object(o,function(_,part,shape,x,y,a,b,rot,active,role,tick,u0,u1,u2,u3,px,py)
        rows[#rows+1]={part=part,shape=shape,x=x,y=y,a=a,b=b,rot=rot,active=not not active,
            role=role,tick=tick,u0=u0,u1=u1,u2=u2,u3=u3,px=px,py=py}
    end,function(_,message)error(message)end,nil,contactPrepared,volumeContext)
    return rows
end
local function near(a,b)assert(math.abs(a-b)<1e-7,('%s ~= %s'):format(tostring(a),tostring(b)))end
do
    local boss={group=2,IsBoss=true,is_combat=true,hp=100,colli=true,x=9,y=80,a=2,b=3,rot=0,
        _original_damage_box={48,56},_original_contact_box={4,6}}
    local rows={}
    local function output(_,part,shape,x,y,a,b,rot,active,role,tick,u0,u1,u2,u3)
        rows[#rows+1]={part,shape,x,y,a,b,rot,active,role,u3}
    end
    G.outputTarget(boss,output)
    assert(rows[1][5]==24 and rows[1][6]==28 and rows[1][9]==5,'输出目标误用了较小体术框')
    assert(rows[1][10]==0,'未知卡片不应默认要求击破')
    boss.t1,boss.t3,boss.dmg_factor=60,1800,0
    boss.native_actor_collision={damage={17,19,'box'},contact={2,3,'box'},noDamage=true}
    G.outputTarget(boss,output)
    assert(rows[2][5]==17 and rows[2][6]==19 and not rows[2][8],'无受弹目标仍被当作输出机会')
    assert(rows[2][10]==1,'临时无敌不应改变击破需求')
    boss.native_actor_collision.noDamage=false
    boss.t1=boss.t3
    G.outputTarget(boss,output)
    assert(rows[3][8] and rows[3][10]==0,'耐久卡即使受弹框有效也不应要求击破')
    assert(boss.hp==100 and boss.a==2 and boss.b==3 and boss.colli,'输出观测修改了游戏状态')
    boss.is_combat=false;G.outputTarget(boss,output);assert(#rows==3)
end
assert(#collect({status='del',IsLaser=true,group=10})==0,'已经退役的池化激光被当作缺字段攻击')
assert(#collect({status='kill',IsBentLaser=true,group=10})==0,'已击杀对象仍要求读取已归还的曲线状态')
do
    local retired={status='del',group=1,x=0,y=-176,a=4.6,b=9.6,rot=30,rect=false,colli=true,
        run=nil,th38_removed=true}
    local row=collect(retired,true)[1]
    assert(row.shape==0 and row.active and row.a==4.6,'AfterFrame前仍碰撞的退役普通弹被漏采')
    assert(#collect(retired)==0,'正式碰撞入口外不应重读退役原作状态')
end
local base={group=1,a=3,b=7,rect=2,rot=35,x=5,y=-50,colli=true}
local row=collect(base)[1];assert(row.shape==1 and row.a==3 and row.b==7 and row.rot==35)
do
    local r=collect({group=1,a=2,b=2,x=190,y=-176,rot=0,rect=true,colli=true,ex_vx=-.6,ex_vy=0})[1]
    near(r.u0,-.6);near(r.u1,0);assert(r.u2==1,'绕屏弹必须记录物理速度')
    local fam={group=GROUP.NONTJT,a=8,b=8,x=20,y=-224,rot=0,colli=true,
        _original_collision_game=8,f_t=120,f_lf0=-math.pi/2,f_color=6}
    local r=collect(fam)
    assert(#r==2 and r[1].role==3 and not r[1].active and r[1].u2==60)
    assert(not r[2].active,'能受自机弹的NONTJT使魔不应有体术判定')
    for _,game in ipairs({6,7,10})do
        fam._original_collision_game=game
        assert(not collect(fam)[2].active,'PLAYER--NONTJT未配对，不应按作品特判为可碰撞')
    end
end
-- TH06体术要取ECL受弹框的2/3，与贴图重写后的引擎a/b无关。
base.group=2;base._original_collision_game=6;base._original_damage_box={30,60}
row=collect(base)[1];near(row.a,10);near(row.b,20);assert(row.shape==2 and row.rot==0)
base._original_contact_box={16,12};row=collect(base)[1];near(row.a,8);near(row.b,6)
do
    local boss={group=2,colli=true,a=16,b=56/3,x=0,y=100,rot=0,rect=true,_original_collision_game=6}
    local actual=collect(boss,true)[1];near(actual.a,16);near(actual.b,56/3)
    assert(actual.shape==2,'正式入口已换好的体术框不能再次缩小')
end
-- ASL固定激光：原判定函数与导出的有向线段在任意点上等距。
local F=dofile('mod/GAME/th38/fixed_laser.lua')
local s={kind='beam',beamMode=1,x=4.5,y=-4.8,direction=37,lineLength=2,lineRadius=.06,
    collision=true,lineActive=true,c={time=10}}
row=collect({group=10,IsLaser=true,asl=s})[1]
assert(row.shape==4 and row.active)
for x=-100,100,10 do for y=-100,100,10 do
    local vx,vy=row.a-row.x,row.b-row.y;local len=vx*vx+vy*vy
    local t=math.max(0,math.min(1,((x-row.x)*vx+(y-row.y)*vy)/len))
    near(math.sqrt((x-row.x-t*vx)^2+(y-row.y-t*vy)^2),F.distance(s,x,y))
end end
-- 每条曲线保留同一父对象的节点号；失效节点保留原状态，不能计成另一颗弹。
local curves=collect({group=10,asl={kind='curve',width=2,laserStyle=4,collision=true,alpha=100,c={time=1},
    path={{x=1,y=2},{x=2,y=3},{x=3,y=4,dead=true}}}})
assert(#curves==2 and curves[1].part==1 and curves[2].part==3 and curves[1].active and not curves[2].active)
near(curves[1].a,2*.03*48)
-- TH40激光本身的alpha不控制判定；运行时只在调用THlib时临时设为1。
row=collect({group=10,IsLaser=true,run={},mode='ray',colli=true,alpha=0,x=1,y=2,rot=45,l1=0,l2=100,l3=0,w=6})[1]
assert(row.active and row.shape==3)
do
    local death={};_editor_class={TH41={source={laser_death_ef=death}}}
    local o={group=GROUP.GHOST,IsLaser=true,theis_port_object=true,class=death,colli=true,alpha=1,
        x=1,y=2,rot=45,l1=0,l2=100,l3=0,w=6}
    assert(not collect(o)[1].active,'祈华梦laser_death_ef只有消退任务，不应当作活动激光')
    _editor_class=nil
end
local bent={group=10,IsBentLaser=true,IsLaser=true,run={},mode='bend',alpha=0,_colli=true,
    data={active={true,false,true},envelope={0,1,1,2},raw={getNodeCount=function()return 3 end,
    getNodePosition=function(_,i)return {x=i,y=0}end,getNodeWidth=function()return 8 end}}}
local nodes=collect(bent)
assert(#nodes==3 and nodes[1].active and not nodes[2].active and nodes[3].active)
near(nodes[1].a,2);near(nodes[2].a,4)
-- 祈华梦真实曲线类未设IsBentLaser，仍应保留节点；开关按其frame中的self.colli读取。
do
    local calls=0
    local E=setmetatable({object={},lstg={GetAttr=GetAttr,SetAttr=function(o,k,v)o[k]=v end},
        Class=function()return {}end,task={Do=function()end},GROUP_INDES=5,LAYER_ENEMY_BULLET=0,
        BoxCheck=function()return true end}, {__index=_G})
    E._G=E;E.player={x=0,y=0,A=0,B=0,rot=0,rect=false,grazer={x=0,y=0,a=0,b=0},class={}}
    E.lstg.world={}
    E.BentLaserData=function()
        return {active={true,false,true},envelope={0,1,1,2},
            raw=setmetatable({getNodeWidth=function()return 16 end},{__index=bent.data.raw}),
            Update=function()end,BoundCheck=function()return true end,
            SetEnvelope=function(self,...)self.envelope={...}end,
            CollisionCheck=function()calls=calls+1;return false end}
    end
    setfenv(assert(loadfile('mod/GAME/ports/theis/THlib/laser/bentlaser.lua')),E)()
    local input=assert(io.open('mod/GAME/ports/theis/EISlib/bullet/laser.lua','rb'))
    local resources=input:read('*a');input:close()
    setfenv(assert(loadstring(assert(resources:match('Add_bentlaser_envelope%(4, [^\n]+')))),E)()
    local beam={theis_port_object=true,IsLaser=true,timer=1,ani=1}
    E.laser_bent.init(beam,16,0,144,32,16,4,0)
    E.laser_bent.frame(beam)
    local inactive=collect(beam)
    assert(#inactive==3 and inactive[1].shape==5 and not inactive[1].active and calls==0)
    beam.colli=true;E.laser_bent.frame(beam)
    local live=collect(beam)
    assert(calls==1 and live[1].active and not live[2].active and live[3].active)
    near(live[1].a,3.6);near(live[2].a,4)
    beam.alpha=.9;E.laser_bent.frame(beam)
    assert(not collect(beam)[1].active and calls==1,'源透明度门槛与记录不一致')
end
-- 自定义体术完整保留缩放及旋转，不用圆形粗筛框代替HitCheck。
local actorHit=dofile('mod/GAME/th40/collision.lua')
local a={group=2,colli=true,a=40,b=40,x=10,y=20,rot=0,mode='enemy',run={time=15},age=15,
    region=8,width=2,height=1,angle=35,direction=60,follow=true,native_actor_collision={contactTest=actorHit}}
row=collect(a)[1];assert(row.shape==8)
for x=-30,50,2 do for y=-20,60,2 do
    local r=2;local dx,dy=x-row.x,row.y-y;local d=math.sqrt(dx*dx+dy*dy)
    local theta=row.rot*math.pi/180-math.atan2(dy,dx)
    local px,py=(d+r)*math.cos(theta),(d+r)*math.sin(theta)
    local decoded=py^2/row.a^2+px^2/row.b^2<1
    assert(decoded==actorHit(a,{x=x,y=y,A=r}),'非等比体术不能从记录还原')
end end
-- MHJ的扫掠与引擎端点分别记录；速度不能只由最后端点推测。
TH37={runtime={objects={}}};TH39={runtime={weaponProfile=function(s)return s.profile end}}
do
    local state={controller={time=20,positionx=40,positiony=-30},age=20,life=100,
        fx=317,fy=227,rlongs=100,sonspeedd=0,head=0,wscale=1,alpha=100}
    local beam={group=10,IsLaser=true,colli=false,mhj=state}
    TH37.runtime.objects[beam]=state
    local r=collect(beam)[1];near(r.x,50);near(r.y,0);near(r.a,37.5);near(r.b,1.5)
    assert(r.active,'春雪显示位移不能平移正式beam椭圆')
end
local mhj={group=1,x=0,y=0,a=2,b=3,rot=90,rect=2,colli=true,
    mhj={is_projectile=true,fx=481,fy=360,previousX=451,previousY=350,
        wscale=2,hscale=3,head=40,alpha=100,age=20,profile={0,0,10,10,5,5,2,0,0,0,0,0,0,0,0},
        controller={time=20,emitters={},offsetx=0,offsety=0,sweepPlayer={},sweepPadding=0}}}
local all=collect(mhj);assert(#all==2 and all[1].shape==1 and all[2].shape==6)
near(all[2].a,6);near(all[2].b,4);near(all[2].px,-20);near(all[2].py,20/3)
near(all[2].u2,6);assert(all[2].u3==1,'永夜扫掠须保留端点排除区')
do
    TH37.runtime.weaponProfile=function(s)return s.profile end
    TH37.runtime.objects[mhj]=mhj.mhj;mhj.mhj.type=1
    mhj.mhj.controller.positionx,mhj.mhj.controller.positiony=40,-30
    local r=collect(mhj)[2];near(r.x,164);near(r.y,-133);near(r.px,134);near(r.py,-123)
    assert(r.shape==6,'春雪扫掠原点不能加入显示平移')
    TH37.runtime.objects[mhj]=nil
end
-- 零半径弹也可能有实体碰撞矩形；内外框、移动推挤所需历史位置均不可丢失。
local p=mhj.mhj.profile;p[7]=0;p[11],p[12],p[13],p[14],p[15]=-3,-4,20,30,75
local c=mhj.mhj.controller
c.time=c.time+1
c.emitters={{kind='cover',active=true,maskOn=true,maskType=1,halfw=10,halfh=20,
    parentid=0,x=481,y=360,Circle=false,degree=20}}
mhj.mhj.layerid=0
all=collect(mhj);assert(#all==3 and all[2].shape==9 and all[3].shape==10)
assert(all[2].a==-16 and all[2].b==-27 and all[2].u0==40 and all[2].u1==90 and all[2].u2==.75)
assert(all[3].part==101 and all[3].u0==1 and not all[3].active and all[3].role==4)
near(all[3].a,20/3);near(all[3].b,40/3)
mhj.mhj.Withspeedd=true;mhj.mhj.mx=cos(40);mhj.mhj.my=sin(40)
all=collect(mhj);near(all[2].rot,130) -- VolumeJudge用atan2(my,mx)+90，不能再加一次随速贴图的90度。
do
    local oldPlayer,oldLstg=player,lstg
    player={x=7,y=9,__collision_previous_x=3,__collision_previous_y=4,native_level=37}
    lstg={world={pl=-192,pr=192,pb=-224,pt=224}}
    local rows=collect(mhj,false,true);local context
    for _,r in ipairs(rows)do if r.shape==15 then context=r end end
    assert(context and context.part==202 and context.role==4 and not context.active)
    near(context.x,3);near(context.y,4);near(context.a,451);near(context.b,350)
    near(context.rot,481);near(context.u0,360);near(context.u1,1);near(context.u2,0)
    near(context.tick,-208);near(context.u3,192);near(context.px,-184);near(context.py,184)
    player.__collision_previous_x,player.__collision_previous_y,player.native_level=nil,nil,nil
    for _,r in ipairs(collect(mhj,false,true))do if r.shape==15 then near(r.x,7);near(r.y,9);near(r.u1,0)end end
    player,lstg=oldPlayer,oldLstg
end
-- 未知手写体术必须拒收，不能沿用外接框伪装成已适配。
local ok=pcall(collect,{group=2,x=0,y=0,a=10,b=10,rot=0,colli=true,
    native_actor_collision={contactTest=function()end}})
assert(not ok,'未知手写判定被静默近似')
local endedBoss={group=2,colli=true,a=20,b=20,x=0,y=100,rot=0,IsBoss=true,is_combat=false,
    native_actor_collision={contactTest=function()error('非战斗Boss不应执行体术')end}}
assert(#collect(endedBoss)==0,'结卡后已释放后端的非战斗Boss仍被当成障碍')
endedBoss.is_combat=true
local retainedHost={th38_host=true,owner=endedBoss,run={time=1202},age=1202,region=20,width=1,height=1,
    angle=90,direction=0,follow=false,x=0,y=100}
endedBoss.native_actor_collision.contactTest=function(_,p)return actorHit(retainedHost,p)end
local retained=collect(endedBoss)[1]
assert(retained.shape==8 and retained.a==20 and retained.tick==1202,'结卡瞬间体术应取闭包保留的原作host')
-- 原ExIns火花直接使用旋转后坐标加自机A/B，不能当普通激光/圆角矩形。
LoadTexture=function()end;LoadImage=function()end
IsValid=function(o)return o~=nil end
local N=dofile('mod/GAME/th31_native.lua')
local originX,originY,outer=20,70,160
local spark={rot=-77}
local geometry
G.spark(spark,originX,originY,outer,128,121,function(_,part,shape,x,y,a,b,rot,active)
    geometry={x=x,y=y,a=a,b=b,rot=rot};assert(part==1 and shape==11 and active)
end)
for x=-350,350,13 do for y=-450,250,17 do
    local actual=false
    player={x=x,y=y,A=3,B=2,class={colli=function()actual=true end}}
    N.spark_hit(spark,originX,originY,outer,128,121)
    local dx,dy=x-geometry.x,y-geometry.y
    local along=dx*cos(geometry.rot)+dy*sin(geometry.rot)
    local normal=-dx*sin(geometry.rot)+dy*cos(geometry.rot)
    assert(actual==(math.abs(along)<=geometry.a+3 and math.abs(normal)<=geometry.b+2),'火花旋转矩形无法还原')
end end
local visual=collect({th08_spark_script=7,IsLaser=true,group=5,x=0,y=0,a=0,b=0,rot=0,colli=false})
assert(#visual==1 and not visual[1].active,'无判定火花绘制层被当作攻击激光')
-- 妖妖梦拖尾取1/2/8/14...节点，节点共用父ID；人偶体术与可受弹独立。
local history={};for i=1,32 do history[i]={x=i,y=-i} end
all=collect({group=5,th07_trail={history=history,width=16,height=12,collision_count=16}})
assert(#all==4 and all[1].part==1 and all[2].part==2 and all[3].part==8 and all[4].part==14)
near(all[1].a,16/3);near(all[1].b,4)
row=collect({group=6,x=1,y=2,rot=0,a=12,b=12,colli=false,th07_doll=true,th07_contact_box={24,24}})[1]
assert(row.active and row.a==8 and row.b==8)
-- EIS激光直接使用原模块的宽度函数对比，覆盖中段两档宽度与端部。
local f=assert(io.open('mod/GAME/th43/source/EISlib/bullet/laser.lua','rb'));local text=f:read('*a');f:close()
local M={LASER_TRAIL=1,LASER_BODY=2,LASER_HEAD=3,laser={getLength=function(o,i)return o.len[i]end,getTwoWide=function(o)return o.w0,o.w1 end},
    getDefaultColliWideRate=function()return .5 end}
local env=setmetatable({M=M,abs=math.abs,player_class={getColliSize=function(p)return p.A end,getGrazeRange=function()return 0 end},
    EGGlib={Math={TranRot=function(x,y,r)return x*cos(r)-y*sin(r),x*sin(r)+y*cos(r)end}}},{__index=_G})
for _,name in ipairs({'getWide','getWideByLength','getColliWideByLength','colliPlayer'}) do
    local chunk=assert(text:match('function M%.laser:'..name..'%([^\n]*\n.-\nend'))
    setfenv(assert(loadstring(chunk)),env)()
end
TH43={runtime={env={EISlib={Bullet={Laser=M}}}}}
local eis={IsLaser=true,th43_bullet=true,group=5,colli=true,len={20,50,30},base_w0=18,base_w1=7,w0=18,w1=7,x=10,y=20,rot=-68}
row=collect(eis)[1];assert(row.shape==12 and row.active)
for x=-60,100,2 do for y=-100,80,2 do
    local actual=false;local p={x=x,y=y,A=2,class={colli=function()actual=true end},grazer={class={colli=function()end}}}
    M.laser.colliPlayer(eis,p)
    local dx,dy=x-row.x,y-row.y;local u,v=dx*cos(row.rot)+dy*sin(row.rot),-dx*sin(row.rot)+dy*cos(row.rot)
    local radius
    if u<=0 or u>=row.a+row.b+row.u0 then radius=-1
    elseif u<row.a then radius=row.u1*u/row.a
    elseif u<row.a+row.b then local t=(u-row.a)/row.b;radius=row.u1+(row.u2-row.u1)*2*math.min(t,1-t)
    else radius=row.u1*(row.a+row.b+row.u0-u)/row.u0 end
    assert(actual==(radius>0 and math.abs(v)<=radius+p.A),'EIS激光宽度曲线不能还原')
end end
-- 力场的f32边界和横轴圆相交规则，不能替换为椭圆。
Class=function(_,cls)return cls end;object={}
local F=dofile('mod/GAME/th38/force_field.lua');TH38={runtime={forceField=F}}
local field={kind='field',field={sx=.7,sy=.4},x=4.3,y=-5.2,alive=true,c={time=33}}
row=collect({group=5,x=-9.6,y=-19.2,asl=field})[1];assert(row.shape==13 and row.active)
local f32buffer=require('ffi').new('float[1]');local function f32(x)f32buffer[0]=x;return tonumber(f32buffer[0])end
for x=-240,240,5 do for y=-224,224,5 do
    local inset=2/48;local rx=f32(f32(row.a*f32(row.u0))+inset);local ry=f32(f32(row.b*f32(row.u0))+inset)
    local dx,dy=f32(row.px-f32(x/48+4.5)),f32(row.py-f32(y/48-4.8))
    local decoded=math.abs(dx)<rx and math.abs(dy)<ry and f32(rx*rx)>f32(f32(dx*dx)+f32(dy*dy))
    assert(decoded==F.contains(field,{x=x,y=y,A=2}),'力场原始判定无法还原')
end end
row=collect({group=5,theis_port_object=true,enemys={},r0=40,r1=55,x=10,y=20,colli=false})[1]
assert(row.shape==14 and row.active and row.a==40 and row.b==55)
print('PASS 原生采样几何：标准弹/光、MHJ扫掠/实体/遮罩、火花、EIS变宽激光、使魔拖尾、力场与激光圈')

-- F110、F219、F220 都是同一条光柱的预警，F221 全长生效。
for _,windows in ipairs({false,true}) do
    G.windows=windows
    assert(G.laserWait({lw209_state=1,lw209_timer=1},{})==111)
    assert(G.laserWait({lw209_state=1,lw209_timer=110},{})==2)
    assert(G.laserWait({lw209_state=2,lw209_timer=1},{})==1)
    assert(G.laserWait({},{})==nil)
end
G.windows=false
local spark={th08_spark_script=6,group=5,sp_dx=12,sp_dy=-34,x=25,y=60,rot=-101.25,a=0,b=0,colli=false}
local function warning(t)
    spark.sp_t=t
    for _,r in ipairs(collect(spark))do if r.role==3 then return r end end
end
assert(not warning(59) and not warning(121))
local w=warning(60)
assert(w.part==201 and w.shape==11 and w.u2==61 and w.u3==3 and not w.active)
assert(warning(120).u2==1)
G.spark(spark,spark.x-spark.sp_dx,spark.y-spark.sp_dy,160,128,120,function(_,part,shape,x,y,a,b,rot,active)
    assert(part==1 and active and shape==w.shape)
    near(x,w.x);near(y,w.y);near(a,w.a);near(b,w.b);near(rot,w.rot)
end)
spark.th08_spark_script=7
assert(not warning(120))
print('PASS 天网整段激活倒计时、二重火花展开与判定交接')

-- 两个宿主都可能保留已退出碰撞的消弹对象。只丢弃坐标非有限的残影。
do
    local original=os.getenv
    os.getenv=function(key) if key=='BOSSRUSH_CAPTURE_LEVEL' then return '41' end return original(key) end
    local geometry=dofile('macos/lua/threat_capture_geometry.lua')
    os.getenv=original
    for _,windows in ipairs({true,false}) do
        geometry.windows=windows
        local o={status='del',group=GROUP.ENEMY_BULLET,rect=true,a=3,b=3,rot=0,x=0/0,y=1,colli=false,fade_out=true}
        local function emitted()
            local n=0
            geometry.object(o,function()n=n+1 end,error,nil,true)
            return n
        end
        assert(emitted()==0)
        o.colli=true
        assert(emitted()==1)
        o.colli=false;o.fade_out=false
        assert(emitted()==1)
        o.fade_out=true;o.x=0
        assert(emitted()==1)
    end
end
print('PASS 双宿主非有限消弹特效过滤与活动对象保留')
