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
    local b={group=1,x=0,y=-128,a=2,b=2,rot=0,rect=true,colli=true,ex_vx=0,ex_vy=-1.3,
        _original_collision_game=8,_warningPauseClock={stop=1,resume=101}}
    local active=collect(b)[1]
    assert(active.active and active.u2==1 and active.u3==16 and active.px==1 and active.py==101)
    b.colli,b.ex_vx,b.ex_vy=false,.6,0
    b._warningPauseClock={stop=0,resume=1}
    b._warningPauseVX,b._warningPauseVY=0,-1.3
    local paused=collect(b)[1]
    assert(not paused.active and paused.u3==16 and paused.px==0 and paused.py==1)
    assert(paused.u0==0 and paused.u1==-1.3 and paused.u2==2)
    b._warningPauseClock.drift=.3
    paused=collect(b)[1]
    assert(not paused.active and paused.u2==-.3 and paused.u1==-1.3 and paused.py==1)
    b._warningPauseClock.stop=1
    b._warningPauseClock.resume=101
    b.colli,b.ex_vx,b.ex_vy=true,0,-1.3
    active=collect(b)[1]
    assert(active.active and active.u2==-.3 and active.u1==-1.3 and active.px==1)
    b.colli,b.ex_vx,b.ex_vy=false,.6,0
    b._warningPauseClock=nil
    local preview=collect(b)[1]
    assert(not preview.active and preview.u0==.6 and preview.u2==1 and preview.u3==0)
end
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
    assert(#r==3 and r[1].role==3 and not r[1].active and r[1].u2==62 and r[1].py==63)
    assert(r[2].shape==11 and r[2].u2==63 and r[2].u3==13 and r[2].u0==15 and r[2].py==103)
    assert(not r[3].active,'能受自机弹的NONTJT使魔不应有体术判定')
    fam.f_move={}
    assert(#collect(fam)==1,'移动中不能预知落点')
    fam.f_move=nil
    for _,game in ipairs({6,7,10})do
        fam._original_collision_game=game
        assert(not collect(fam)[3].active,'PLAYER--NONTJT未配对，不应按作品特判为可碰撞')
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
-- 固定激光的延迟和增宽都以 120 Hz 推进，核对宿主帧数和真实点亮时刻。
for _,windows in ipairs({false,true}) do
    G.windows=windows
    local beam={kind='beam',beamMode=1,x=4.5,y=-4.8,direction=37,lineLength=2,lineRadius=.06,
        collision=true,lineActive=false,c={time=10},lineGenerated=2,life=180,lineDelay=3,
        width=1.2,lineWidth=.1,lineWidthRate=.012}
    local obj={group=10,IsLaser=true,asl=beam}
    local projected=collect(obj)
    assert(#projected==2 and projected[1].role==3 and projected[1].u3==3 and not projected[2].active)
    local ticks=0
    repeat F.step(beam);ticks=ticks+1 until beam.lineActive or ticks>=180
    assert(beam.lineActive and projected[1].u2==math.ceil(ticks/2))
    local active=collect(obj)
    assert(#active==1 and active[1].active)
end
G.windows=false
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
-- EIS 独立提示的剩余显示时间并不提供对应攻击的生效时间。
local hint=collect({IsLaser=true,group=5,colli=false,a=0,b=0,len=100,wide=12,
    left_time=7,x=0,y=0,rot=-90})[1]
assert(not hint.active and hint.role==3 and hint.u2==0 and hint.u3==2)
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

-- 预警一出现就知道计时。中点和全长分别到期，预警不能参与实际碰撞。
for _,windows in ipairs({false,true}) do
    G.windows=windows
    local function observe(o)
        local rows={}
        G.visibleBeam(o,function(obj,part,shape,x,y,h,length,rot,active,role,_,tail,w,wait,kind)
            assert(obj==o and not rows[part] and shape==3 and not active and role==3)
            assert(h==0 and tail==0 and w==o.w and rot==o.rot and wait>0 and kind==1)
            rows[part]={x=x,y=y,length=length,wait=wait}
        end)
        return rows
    end
    local a={th06_x=-30,th06_y=100,th06_length=440,th06_draw_width=1.2,
             w=10,rot=-90,th06_age=0,th06_start=76}
    local r=observe(a)
    assert(r[201].wait==77 and r[201].length==440 and r[203].wait==50)
    near(r[203].x,-30);near(r[203].y,-115);assert(r[203].length==10)
    a.th06_age=49
    assert(observe(a)[203].wait==1)
    a.th06_age=50
    assert(not observe(a)[203] and observe(a)[201].wait==27)
    a.th06_age=76
    assert(observe(a)[201].wait==1)
    a.th06_age=77
    assert(not next(observe(a)))
    local b={th06_draw_length=436,th06_origin_x=21,th06_origin_y=36,th06_draw_start=64,
             th06_draw_width=1.2,w=12,rot=-90,th06_state=0,th06_prepare=23,
             th06_timer=0,th06_hitstart=23,th06_flags=0}
    r=observe(b)
    near(r[201].x,21);near(r[201].y,-28)
    assert(r[201].wait==24 and r[201].length==436 and r[203].wait==23)
    b.th06_timer=23
    assert(observe(b)[201].wait==1 and not observe(b)[203])
    b.th06_state=1
    assert(not next(observe(b)))
    b.th06_state,b.th06_flags,b.th06_hitstart,b.th06_timer,b.th06_draw_alpha=0,1,10,8,.3
    assert(observe(b)[201].wait==15 and not observe(b)[203])
    b.th06_draw_alpha=0
    assert(not next(observe(b)))
    b.th06_draw_alpha,b.th06_draw_width=1,0
    assert(not next(observe(b)))
    b.th06_draw_width,b._native_cancelled=1.2,true
    assert(not next(observe(b)))
    assert(G.laserWait({pl_state=0,pl_tStart=20,pl_hbStart=20,pl_t=7},{flags=0})==15)
    assert(G.laserWait({pl_state=0,pl_tStart=20,pl_hbStart=15,pl_t=7},{flags=1})==9)
    assert(G.laserWait({_native_laser_phase={"state","t",20,16,60},state=2},{timer=0,flags=4})==1)
end
print('PASS 双端可见预热线精确计时、中点和全长切换、淡入与取消')
-- F110、F219、F220 都是同一条光柱的预警，F221 全长生效。
for _,windows in ipairs({false,true}) do
    G.windows=windows
    local o={_native_laser_phase={'state','age',20,10,110},state=1,x=8,y=60,l1=0,l2=300,l3=0,rot=-90}
    local g={phase=1,flags=0,width=10,timer=0}
    local function check(full,mid)
        local rows={}
        G.nativeWarning(o,g,function(_,part,shape,x,y,_,length,_,live,role,_,_,_,wait)
            assert(shape==3 and role==3 and not live)
            if part==203 then near(x,8);near(y-length/2,-90) end
            rows[part]=wait
        end)
        assert(rows[201]==full and rows[203]==mid)
    end
    check(111,110)
    g.timer=109;check(2,1)
    o.state,g.timer=2,0;check(1,nil)
    o.state=1;o._native_laser_phase[5]=120;o._native_laser_phase[6]=90
    check(121,90)
    o.age=.5;check(241,180)
    o.age=0;g.timer=90;check(31,nil)
    o._native_cancelled=true;check(nil,nil)
    o._native_cancelled,o._native_laser_phase=nil,nil
    o.pl_state,o.pl_tStart,o.pl_hbStart,o.pl_t=0,120,16,1
    check(121,16)
    o.pl_t=17;check(105,nil)
    g.phase=2;check(nil,nil)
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
spark.th08_spark_script,spark.h_beam_carrier,spark.h_t,spark.h_x0,spark.h_y0=22,true,2,0,0
assert(warning(0).u2==59 and warning(0).b==144)
spark.h_t=61;assert(not warning(0))
spark.th08_spark_script,spark.o_color,spark.o_t,spark.o_cx,spark.o_cy=18,1,1,0,0
assert(warning(0).u2==119 and warning(0).b==120)
spark.o_t=120;assert(not warning(0))
do
    local cue={group=5,IsLaser=true,colli=false,x=0,y=0,len=400,wide=2,a=0,b=0,rot=0,
        timer=2,left_time=58,_warningCreateAt=50}
    local birth=collect(cue)[1]
    assert(birth.u2==48 and birth.u3==4 and not birth.active)
    cue.timer=50;assert(#collect(cue)==0)
    cue._warningCreateAt=nil;cue._directionOnly=true;assert(#collect(cue)==0)
    local marker={group=1,x=1,y=1,a=4,b=4,rot=0,colli=false,_warningActiveAt=25,
        timer=2,_warningHalfX=10,_warningHalfY=5}
    local event=collect(marker)[1]
    assert(event.role==3 and event.shape==2 and event.u2==23 and event.u3==3 and event.a==10)
    marker.colli=true;assert(#collect(marker)==1)
    -- 雾化只预告回调时间。不可提前执行回调或读取尚未创建的弹幕。
    local fog={group=1,x=5,y=7,a=6,b=6,rot=0,colli=false,timer=1,th43_bullet=true,
        creatBullet=function() error('不应执行未到期的创建回调') end}
    local notice=collect(fog)[1]
    assert(notice.role==3 and notice.part==204 and notice.u2==10 and notice.u3==4)
    for _,state in ipairs({{0,false,false},{11,false,false},{4,true,false},{4,false,true}}) do
        fog.timer,fog.hide,fog.fade_out=unpack(state)
        for _,r in ipairs(collect(fog)) do assert(r.role~=3) end
    end
end
print('PASS 天网整段激活倒计时、二重火花展开与判定交接')
do
    local function ends(o,full,stop,part)
        local a,b=G.beamEnd(o,part or 0,3,part and 3 or 1,nil,part and 1 or 0)
        assert(a==full and (b or a)==stop)
    end
    local star={th06_age=50,th06_start=76}
    ends(star,27,27);ends(star,101,116,201)
    star.th06_age=150;ends(star,1,16)
    star.th06_age=165;ends(star,1,1)
    local pulse={th06_active=40,th06_state=1,th06_timer=39,th06_hitend=5,th06_fade=20,th06_flags=0}
    ends(pulse,2,6)
    pulse.th06_flags=1;ends(pulse,6,6)
    pulse.th06_hitend=0;ends(pulse,2,2)
    local g={phase=2,timer=38,flags=0,hitend=5}
    local native={_native_laser_phase={'state','age',10,12,60,10,40},state=2,age=39,_native_laser_geometry=g}
    ends(native,3,7)
    native.age=38.5;ends(native,5,14)
    native.state,native.age,g.timer=3,1,0;ends(native,1,5)
    g.phase,g.timer,native.age=3,4,5;ends(native,1,1)
    g.phase,g.timer=2,17
    ends({pl_state=1,pl_tStart=20,pl_dur=20,pl_tEnd=15,_native_laser_geometry=g},4,8)
    local st={t10_len=100,l2=80,x=0,y=0,rot=0,w0=16,t10_wait=5,t10_grow=10,t10_hold=30,t10_state=3,t10_age=5}
    ends(st,41,41,201)
    st.t10_state,st.t10_age=4,3
    ends(st,38,38)
    local grow
    G.fixedWarning(st,function(_,part,_,_,_,_,_,_,live,role,_,_,w,dt)
        grow=part==201 and not live and role==3 and w==8 and dt==8
    end)
    assert(grow)
    st.t10_state,st.t10_age=2,30;ends(st,1,1)
    st.t10_state=5;ends(st,nil,nil)
    ends({run={},mode='ray',age=120,life=120},2,2)
    ends({_warningOffAt=25,timer=24},1,1)
    assert(G.beamEnd({left_time=2},0,12,1)==2)
    assert(G.beamEnd({left_time=2},204,3,3,nil,4)==nil)
    assert(G.beamEnd({h_beam_carrier=true},1,11,1,178)==1)
    assert(G.beamEnd({o_color=1,o_t=239},1,11,1,239)==1)
    assert(G.beamEnd({th08_spark_script=6,sp_t=310},1,11,1,309)==1)
    local asl={asl={beamMode=1,life=1}}
    assert(G.beamEnd(asl,0,4,1,nil,nil,true)==1)
    assert(G.beamEnd(asl,0,4,1,nil,nil,false)==2)
    assert(not G.beamEnd({t10_term=480},0,3,1))
end
print('PASS 光束熄灭、中央残段、增宽交接、双源 tick 与未知时点')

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
