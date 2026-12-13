-- 与正式Lua判定函数逐点比较，尤其覆盖旋转/整数截断/原作y轴方向。
local ffi=require('ffi')
ffi.cdef[[int refuge_hit(const float*,double,double);int refuge_hit64(const double*,double,double);
int refuge_volume_hit(const double*,const double*,double,double);]]
local lib=ffi.load(assert(os.getenv('BOSSRUSH_REFUGE_LIBRARY')))
cos=function(a)return math.cos(a*math.pi/180)end
sin=function(a)return math.sin(a*math.pi/180)end
local n=0
local function row(shape,x,y,a,b,rot,u0,u1,u2,u3,px,py)
 return ffi.new('float[20]',{0,1,0,shape,x,y,a,b,rot,1,0,1,0,0,u0 or 0,u1 or 0,u2 or 0,u3 or 0,px or x,py or y})
end
local function check(r,x,y,expected)
 n=n+1;assert((lib.refuge_hit(r,x,y)==1)==expected,('几何%s点(%s,%s)不一致'):format(tonumber(r[3]),x,y))
end
local V=dofile('mod/GAME/th39/volume_collision.lua')
for _,degree in ipairs({0,17,97,-64})do
 local p={0,0,12,16,4,7,0,0,0,0,-3,-4,21,31,75}
 local s={fx=481,fy=360,wscale=1.7,hscale=-.8}
 local function trunc(x)return x<0 and math.ceil(x) or math.floor(x)end
 local l=trunc((p[11]-p[5])*s.wscale)
 local t=trunc((p[12]+p[14]-p[6])*s.hscale)
 local w,h=trunc(p[13]*math.abs(s.wscale)),trunc(p[14]*math.abs(s.hscale))
 local r=row(9,0,0,l,t,degree,w,h,.75,2/3)
 for x=-45,45,.75 do for y=-45,45,.75 do
  local hit=V.judge(p,s,481+x*1.5,360-y*1.5,481+x*1.5,360-y*1.5,degree)
  check(r,x,y,hit)
 end end
end
local F=dofile('mod/GAME/th38/fixed_laser.lua')
local s={x=4.5,y=-4.8,direction=37,lineLength=2,lineRadius=.06}
local a=F.direction(s);local co,si=cos(a),sin(a)
local r=row(4,-.16*48*co,-.16*48*si,-(s.lineLength*4-.16)*48*co,-(s.lineLength*4-.16)*48*si,0,s.lineRadius*48)
for x=-400,80,3 do for y=-400,80,3 do check(r,x,y,F.distance(s,x,y)<s.lineRadius*48)end end
-- MHJ原Judge在线段外回退到当前端点，不是普通胶囊。
for _,angle in ipairs({0,37,-89})do
 local r=row(6,30,20,6,3,-angle,0,0,0,0,-20,-10)
 for x=-30,45,1.25 do for y=-25,40,1.25 do
  local dx,dy=50,30;local t=((x+20)*dx+(y+10)*dy)/(dx*dx+dy*dy)
  if t<0 or t>1 then t=1 end
  local xx,yy=x+20-t*dx,-(y+10-t*dy)
  local u,v=xx*cos(angle)+yy*sin(angle),yy*cos(angle)-xx*sin(angle)
  check(r,x,y,u*u/36+v*v/9<=1)
 end end
end
-- 直线激光直接执行正式checkPlayer，不把圆形自机半径加到激光侧边。
do
 local f=assert(io.open('mod/GAME/th39/runtime.lua','rb'));local source=f:read('*a'):gsub('\r\n','\n');f:close()
 local body=assert(source:match('(function R%.sweptHit.-)\n%-%- Barrage.VolumeJudge'))
 local E=setmetatable({R={},profile=function()return {[7]=2}end,abs=math.abs,max=math.max,min=math.min,
  valid=function(o)return o~=nil end},{__index=_G})
 local oracle=setfenv(assert(loadstring(body..'\nreturn R')),E)()
 for _,angle in ipairs({0,37,-89})do
  local hit=false;local c={sweepPadding=0,sweepPlayer={class={colli=function()hit=true end}}}
  local s={fx=526,fy=330,previousX=451,previousY=375,wscale=1,hscale=2,head=angle,
   controller=c,alpha=100,age=30}
  local r=row(6,30,20,4,2,-angle,2/3,53,4,1,-20,-10)
  for x=-30.375,45,1.25 do for y=-25.375,40,1.25 do
   hit=false;c.sweepX,c.sweepY=x/(2/3)+481,360-y/(2/3)
   oracle.checkSweep({mhj=s});check(r,x,y,hit)
  end end
 end
end
do
 local input=assert(io.open('THlib/laser/laser.lua','rb'));local source=input:read('*a'):gsub('\r\n','\n');input:close()
 local body=assert(source:match('(local function checkPlayer%(player,self%).-)\nlocal function checkPlayers'))
 local oracle=assert(loadstring(body..'\nreturn checkPlayer'))()
 abs=math.abs
 for _,rot in ipairs({270.00000068325,269.99999931675})do
  for _,x in ipairs({-3,0,3,3.0001})do
   local hit=false;local o={x=0,y=96,l1=0,l2=640,l3=0,w=6,rot=rot,colli=true,alpha=1,timer=1}
   local p={x=x,y=-176,grazer={a=0},class={colli=function()hit=true end}}
   oracle(p,o)
   local r=ffi.new('double[20]',{0,1,0,3,0,96,0,640,rot,10,7,1,1,0,0,6,0,0,0,96})
   n=n+1;assert((lib.refuge_hit64(r,x,-176)==1)==hit,'手写激光角度被float32舍入')
  end
 end
 for _,angle in ipairs({0,37,-89})do
  for _,lengths in ipairs({{20,50,30,12},{-20,50,30,12},{20,-10,-30,12},{20,50,30,-12}})do
  local o={x=10,y=20,rot=angle,l1=lengths[1],l2=lengths[2],l3=lengths[3],w=lengths[4],alpha=1,colli=true,timer=1}
  local r=row(3,10,20,o.l1,o.l2,angle,o.l3,o.w)
  for x=-100,150,2 do for y=-120,160,2 do
   local hit=false;local p={x=x,y=y,grazer={a=0},class={colli=function()hit=true end}}
   oracle(p,o);check(r,x,y,hit)
  end end
  end
 end
end
-- 夏夜祭非等比体术及f32力场都调用正式入口，使用本轮实际自机A=B=0。
do
 local hit=dofile('mod/GAME/th40/collision.lua')
 local o={x=10,y=20,region=8,width=2,height=1,angle=35,direction=60,follow=true,age=15}
 local r=row(8,10,20,16,8,95)
 for x=-30,50,1 do for y=-20,60,1 do check(r,x,y,hit(o,{x=x,y=y,A=0}))end end
 o.region=-4;o.width=1;o.height=1
 local r=row(8,10,20,-4,-4,95)
 for x=0,20,1 do for y=10,30,1 do check(r,x,y,hit(o,{x=x,y=y,A=0}))end end
 local contact=dofile('THlib/native_actor_collision.lua')
 local o={x=10,y=20,native_actor_collision={contact={-4,-4,'ellipse'}}}
 local r=row(1,10,20,-4,-4,0)
 for x=0,20,1 do for y=10,30,1 do check(r,x,y,contact.contact({x=x,y=y,A=0},o))end end
 Class=function(_,t)return t end;object={}
 local field=dofile('mod/GAME/th38/force_field.lua')
 local s={field={sx=.7,sy=.4},x=4.3,y=-5.2,alive=true,c={}}
 local r=row(13,-9.6,-19.2,.7,.4,0,field.data.radius,0,0,0,4.3,-5.2)
 for x=-240,240,3 do for y=-224,224,3 do check(r,x,y,field.contains(s,{x=x,y=y,A=0}))end end
end
-- TH10手写体术在NONTJT上执行，且在宿主帧内移动前判定；逐点调用原模块验证开关与精度。
do
 bit=require('bit');GROUP={NONTJT=7};lstg={world={boundl=-224,boundr=224,boundb=-256,boundt=256}}
 SetAttr=function(o,k,v)o[k]=v end;BoxCheck=function()return true end;IsValid=function(o)return o~=nil end
 GameNet=nil
 local actual=dofile('mod/GAME/th35_interaction.lua')
 local G=dofile('macos/lua/threat_capture_geometry.lua')
 for _,flags in ipairs({0,1,2,4,8,16,18})do for _,timer in ipairs({0,1})do for _,birth in ipairs({false,true})do
  for _,proxy in ipairs({false,true})do
   for _,dx in ipairs({-24.000001,-24,-23.999999,0,23.999999,24,24.000001})do
    for _,dy in ipairs({-24.000001,-24,0,24,24.000001})do
     local target={x=49.229999542236,y=125.38999938965,hp=100,_original_contact_box={48,48}}
     local o=proxy and {th10_boss=target} or target
     o.t10_flags,o.t10_contact_timer,o.t10_ecl_birth=flags,timer,birth
     local hit=false;player={x=target.x+dx,y=target.y+dy,A=0,B=0,class={colli=function()hit=true end}}
     local r
     G.th10Contact(o,function(_,part,shape,x,y,a,b,rot,on,role,tick,u0,u1,u2,u3)
      r=ffi.new('double[20]',{0,1,part,shape,x,y,a,b,rot,7,0,on and 1 or 0,role,0,u0,u1,u2,u3})
     end)
     actual.frame(o)
     n=n+1;assert((r~=nil and lib.refuge_hit64(r,player.x,player.y)==1)==hit,'TH10手写体术漏采或时点/边界错误')
    end
   end
  end
 end end end
end
-- 妖妖梦通用子机体术不要求th07_doll标记；拖尾按实际record_source时点取节点。
do
 local input=assert(io.open('mod/GAME/th34_visual.lua','rb'));local text=input:read('*a');input:close()
 local trail=assert(text:match('(local function record_trail%(o%).-)\nlocal function draw_trail'))
 local body=assert(text:match('(function N%.record_source%(o%).-)\nfunction N%.render_source'))
 local N={body_outside=function()return false end}
 local E=setmetatable({N=N,IsValid=function()return true end,GameNet=false,
  OriginalStageVisual={tick=function()end}}, {__index=_G})
 setfenv(assert(loadstring(trail..'\n'..body)),E)()
 GetAttr=function(o,k)return o[k]end;GROUP={ENEMY=2,NONTJT=7,LASER=10}
 local G=dofile('macos/lua/threat_capture_geometry.lua')
 for _,kind in ipairs({'body','spirit','trail'})do
  for _,status in ipairs({'normal','del','kill'})do for x=-32,32,.75 do for y=-32,32,.75 do
   local o={x=1.25,y=-3.75,ani=1,timer=1,group=7,colli=false,status=status}
   if kind=='body' then o.th07_contact_box={32,32}
   elseif kind=='spirit' then o.th07_source_kind='spirit';o.th07_source_history={{x=-12,y=4}}
   else o.th07_trail={history={{x=-12,y=4}},count=32,collision_count=16,width=16,height=12};o.th07_trail_x,o.th07_trail_y=o.x,o.y end
   local hit=false;E.player={x=x,y=y,A=0,B=0,class={colli=function()hit=true end}}
   N.record_source(o)
   local sampled=false
   local function emit(_,part,shape,xx,yy,a,b,rot,on,role,tick,u0,u1,u2,u3)
    local r=ffi.new('double[20]',{0,1,part,shape,xx,yy,a,b,rot,7,0,on and 1 or 0,role,0,u0 or 0,u1 or 0,u2 or 0,u3 or 0})
    sampled=sampled or lib.refuge_hit64(r,x,y)==1
   end
   if kind=='trail' then G.th07Trail(o,emit) else G.th07Contact(o,emit)end
   n=n+1;assert(sampled==hit,'TH07通用体术或拖尾节点无法还原')
  end end end
 end
end
-- 实体推挤出版边也致死；直接调用VolumeJudge重算两种角色边界，并保留原生float写回。
do
 local box=ffi.new('float[1]');local function f32(x)box[0]=x;return tonumber(box[0])end
 local xs={-196,-192,-188,-184,-180,-176,-4,0,4,176,180,184,188,192,196}
 local ys={-224,-216,-208,-200,-184,0,184,192,200,208,216,224}
 local scale=2/3
 for _,degree in ipairs({0,17,90,180,270,-90})do for _,center in ipairs({{220,180},{481,360},{742,540}})do
 for _,move in ipairs({-12,0,12})do for _,offset in ipairs({-2,0,2})do for native=0,1 do
 for _,ws in ipairs({-1,1})do for _,percent in ipairs({75,90})do
  local profile={0,0,0,0,0,0,0,0,0,0,-935,-21,660,44,percent}
  local s={fx=center[1],fy=center[2],previousX=center[1]+move,previousY=center[2],wscale=ws,hscale=1}
  local left=math.modf((profile[11]+(ws>0 and 0 or profile[13]))*ws)
  local r=ffi.new('double[20]',{0,1,2,9,(s.fx-481)*scale,(360-s.fy)*scale,left,-21,degree,5,0,1,0,0,660,44,percent/100,scale,0,0})
  for _,x in ipairs(xs)do for _,y in ipairs(ys)do
   local oldx,oldy=x+offset,y-offset
   local ctx=ffi.new('double[20]',{0,1,202,15,oldx,oldy,s.previousX,s.previousY,s.fx,5,0,0,4,-208,s.fy,native,0,192,-184,184})
   local px,py=x/scale+481,360-y/scale
   local hit,nx,ny=V.judge(profile,s,oldx/scale+481,360-oldy/scale,px,py,degree)
   if nx~=px or ny~=py then
    if native==1 then hit=hit or nx<208 or nx>754 or ny<39 or ny>686
    else local gx,gy=f32(((nx-145)-336)*scale),f32((360-ny)*scale);hit=hit or gx< -184 or gx>184 or gy< -208 or gy>192 end
   end
   n=n+1;assert((lib.refuge_volume_hit(r,ctx,x,y)==1)==hit,('实体推挤判定不一致: angle=%s x=%s y=%s'):format(degree,x,y))
  end end
 end end end end end end end
end
print('PASS 安全区内核与正式判定逐点对照 '..n..' 点')

-- 独立环境模拟 Sub 的属性接口，避免污染原作几何夹具。
local function sample(level,o)
 local env=setmetatable({
    GROUP={ENEMY_BULLET=1,INDES=5,ENEMY=2,NONTJT=6,LASER=9},
    GetAttr=rawget,os={getenv=function(k) if k=='BOSSRUSH_CAPTURE_LEVEL' then return tostring(level) end end}
 },{__index=_G})
 local G=setfenv(assert(loadfile('macos/lua/threat_capture_geometry.lua')),env)()
 G.windows=true
 local data={}
 G.object(o,function(_,part,shape,x,y,a,b,rot,active,role,tick,u0,u1,u2,u3)
    data[#data+1]={shape=shape,x=x,y=y,a=a,b=b,rot=rot,active=active,role=role,wait=u2,kind=u3}
 end,function(_,msg)error(msg)end,nil,true)
 return data
end
local o={x=-224,y=0,a=-120,b=120,group=1,rot=88,colli=true,status='normal',theis_port_object=true}
local z=sample(39,o)[1]
assert(z.shape==0 and z.a==120 and z.b==120 and z.active)
o.a,o.b,o.rect,o.theis_port_object=3,5,true,nil
assert(sample(41,o)[1].rot==88 and sample(33,o)[1].rot==0)
o.rect=false
assert(sample(41,o)[1].shape==1)
o.colli,o.fade_out,o.x=false,true,0/0
assert(#sample(41,o)==0)
o.colli=true
assert(#sample(41,o)==1,'活动对象必须送入有限性检查')
o.colli,o.fade_out,o.x,o.run,o.age,o.region=false,nil,0,{},5,1
local w=sample(38,o)
assert(#w==2 and w[1].role==3 and w[1].kind==3 and w[1].wait==4 and not w[2].active)
print('PASS Windows 镜像半轴、旋转框、椭圆、消弹退出及显形倒计时')
