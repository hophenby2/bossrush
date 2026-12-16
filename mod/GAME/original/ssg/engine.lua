-- 原C++核心只执行原始ECL/SCL；此层负责宿主时钟、资源和显示生命周期。
local bit=require('bit')
local F=dofile('mod/GAME/original/ssg/practice.lua');local A=F.api;local ffi=A.ffi
local E={practice=F,serial=0};local Root,Slice;local count=ffi.new('int[1]')
local worldKeys={'l','r','b','t','scrl','scrr','scrb','scrt'}
local Affixes=dofile('mod/GAME/original/ssg/affixes.lua')
local function bytes(path)return assert(lstg.LoadTextFile(path),'缺少秋霜玉资源：'..path)end
local colors={}
local function color(n)n=tonumber(n);local c=colors[n];if not c then c=Color(n);colors[n]=c end;return c end
local function texture(e,id)
 if id==100 then id=e.stage==131 and 27 or e.stage+6 end
 local name=e.name..':sheet:'..id
 if not e.textures[id]then
  local pool=GetResourceStatus();SetResourceStatus(e.pool)
  LoadTexture(name,string.format('Resources/SSG/graph/%02d.png',id));SetTextureSamplerState(name,'point+clamp');e.textures[id]=name
  SetResourceStatus(pool)
 end
 return name
end
function E.layout(e)
 local scale=math.min(1,screen.width/640,screen.height/480)
 local ox,top=(screen.width-640*scale)/2,(screen.height+480*scale)/2
 local w=lstg.world;w.l,w.r,w.b,w.t=-192,192,-240,240
 w.scrl,w.scrr,w.scrb,w.scrt=ox+128*scale,ox+512*scale,top-480*scale,top
 e.scale=scale
end
local quad={{},{},{},{}}
local function draw(e,c)
 local kind=tonumber(c.kind);local blend=c.blend==2 and'mul+add'or''
 if kind==3 then Affixes.giant(c);return end
 if kind==0 then
  local uv=c.uv;local u={uv[0],uv[2],uv[2],uv[0]};local v={uv[1],uv[1],uv[3],uv[3]}
  for j=0,3 do local p,q=c.vertex[j],quad[j+1];q[1],q[2],q[3],q[4],q[5],q[6]=p.x-320,240-p.y,.5,u[j+1],v[j+1],color(p.color)end
  RenderTexture(texture(e,tonumber(c.texture)),blend,unpack(quad));return
 end
 if not e.white then
  local pool=GetResourceStatus();SetResourceStatus(e.pool)
  e.white=e.name..':white';LoadTexture(e.white,'Resources/th43/effect/white.png');SetTextureSamplerState(e.white,'point+clamp')
  SetResourceStatus(pool)
 end
 if kind==1 then
  local p,q=c.vertex[0],c.vertex[1];local dx,dy=q.x-p.x,q.y-p.y;local l=math.sqrt(dx*dx+dy*dy)
  local nx,ny=l>0 and-dy/l*.5 or .5,l>0 and dx/l*.5 or .5
  local points={{p.x+nx,p.y+ny},{q.x+nx,q.y+ny},{q.x-nx,q.y-ny},{p.x-nx,p.y-ny}}
  for j=1,4 do local r=quad[j];r[1],r[2],r[3],r[4],r[5],r[6]=points[j][1]-320,240-points[j][2],.5,0,0,color((j==1 or j==4)and p.color or q.color)end
 else
  for j=0,3 do local p,q=c.vertex[j],quad[j+1];q[1],q[2],q[3],q[4],q[5],q[6]=p.x-320,240-p.y,.5,0,0,color(p.color)end
 end
 RenderTexture(e.white,blend,unpack(quad))
end
function E.draw(e,slice)
 if e.stopped then return end;E.layout(e)
 if e.draw_frame~=e.host_frame then e.commands=e.lib.BRSSG_Draw(count,e.options.project and 1 or 0);e.command_count=tonumber(count[0]);e.draw_frame=e.host_frame end
 SetViewMode('world')
 local target=slice==2 and Affixes.beginDraw()or nil
 for i=0,e.command_count-1 do local c=e.commands[i];if(slice==0 and c.layer==0)or(slice==1 and c.layer==1)or(slice==2 and c.layer>=2 and c.layer<4)then if slice==2 then Affixes.note()end;draw(e,c)end end
 if slice==2 then
  Affixes.endDraw(target)
  for i=0,e.command_count-1 do local c=e.commands[i];if c.layer==4 then draw(e,c)end end
 end
 e.renders=e.renders+1
end
function E.step(e,keys,invincible)
 assert(not e.stopped,'秋霜玉执行体已释放')
 if e.services.before_step then keys,invincible=e.services.before_step(e,keys,invincible)end
 Affixes.update(e)
 local dx,dy
 if e.touch_motion and KeyState and KeyState.touch_x then
  -- Maid.cpp 的 VivSpeed 为 64×18，低速先除以 3，轴向每步再除以 4。
  local before=e.lib.BRSSG_State()[0]
  dx,dy=e.touch_motion(before.x,before.y,bit.band(keys,64)~=0 and 96 or 288)
 end
 if dx then e.lib.BRSSG_StepTouch(keys,invincible and 1 or 0,dx,dy)
 else e.lib.BRSSG_Step(keys,invincible and 1 or 0)end
 e.ticks=e.ticks+1
 local s=e.lib.BRSSG_State()[0];assert(s.error==0,'秋霜玉原始脚本错误：'..tonumber(s.error))
 if e.services.after_step then e.services.after_step(e)end
 if e.audio then e.audio.step(e)end
 return s.ended~=0
end
function E.advance(e,ns,keys,invincible)
 e.pending_ns=e.pending_ns+ns;local n=0
 while e.pending_ns>=16000000 and not e.stopped do
  e.pending_ns=e.pending_ns-16000000
  if e.services.should_run and not e.services.should_run(e)then break end
  E.step(e,keys,invincible);n=n+1
 end
 e.host_frame=e.host_frame+1;return n
end
function E.stop(e)
 if not e or e.stopped then return end;e.stopped=true
 Affixes.stop(e)
 if e.services.stop then e.services.stop(e)end
 if e.audio then e.audio.stop(e)end
 e.lib.BRSSG_Stop()
 for _,o in ipairs(e.slices or{})do if IsValid(o)then object.RawDel(o)end end
 for _,key in ipairs(worldKeys)do lstg.world[key]=e.saved_world[key]end
 for id,name in pairs(e.textures)do RemoveResource(e.pool,1,name)end
 if e.white then RemoveResource(e.pool,1,e.white)end
 e.textures={};e.commands=nil;if E.active==e then E.active=nil end
 if IsValid(e)then object.RawDel(e)end
end
function E.create(options,services)
 if E.active then E.stop(E.active)end
 if not Root then
  Root=Class(object,{
   init=function(o)o.group,o.layer,o.colli,o.bound=GROUP.GHOST,LAYER.BG,false,false;o.x,o.y=0,0 end,
   frame=function(o)
    if o.options.manual then return end
    local k=0;for _,pair in ipairs({{'up',1},{'down',2},{'left',4},{'right',8},{'shoot',16},{'spell',32},{'slow',64}})do if KeyIsDown(pair[1])then k=k+pair[2]end end
    E.advance(o,1000000000/60,k,lstg.var.cheat)
   end,
   render=function(o)E.draw(o,0)end,del=function(o)E.stop(o)end,
  },true)
  Slice=Class(object,{
   init=function(o,e,slice)o.owner,o.slice=e,slice;o.group,o.layer,o.colli,o.bound=GROUP.GHOST,slice==1 and LAYER.ENEMY or LAYER.ENEMY_BULLET,false,false;o.x,o.y=0,0 end,
   frame=function(o)if not IsValid(o.owner)or o.owner.stopped then object.RawDel(o)end end,
   render=function(o)if IsValid(o.owner)and not o.owner.stopped then E.draw(o.owner,o.slice)end end,
  },true)
 end
 local e=New(Root);E.serial=E.serial+1;e.name='ssg:'..E.serial;e.options,e.services=options,services or{}
 e.pool=GetResourceStatus();e.textures={};e.stage=options.stage;e.lib=A.library();e.saved_world={};e.ticks,e.renders,e.pending_ns,e.host_frame=0,0,0,0
 for _,key in ipairs(worldKeys)do e.saved_world[key]=lstg.world[key]end
 local st=options.stage
 local a,b,c=bytes(string.format('Resources/SSG/data/%02d.bin',st==131 and 24 or st-1)),bytes(string.format('Resources/SSG/data/%02d.bin',st==131 and 25 or st+5)),bytes(string.format('Resources/SSG/data/%02d.bin',st==131 and 26 or st+11))
 assert(A.begin(e.lib,a,b,c,st,options.rank==4 and 2 or options.rank,options.weapon or 0,options.seed or 1)==1,'秋霜玉关卡载入失败')
 e.slices={New(Slice,e,1),New(Slice,e,2)};E.active=e;E.layout(e)
 return e
end
function E.next(e,case)
 local st=case.stage
 local a,b,c=bytes(string.format('Resources/SSG/data/%02d.bin',st-1)),bytes(string.format('Resources/SSG/data/%02d.bin',st+5)),bytes(string.format('Resources/SSG/data/%02d.bin',st+11))
 assert(e.lib.BRSSG_Next(a,#a,b,#b,c,#c,st)==1,'秋霜玉连续关卡交接失败')
 e.stage,e.options.stage,e.pending_ns,e.draw_frame=st,st,0,nil
end
E.affixes=Affixes
-- LuaJIT不支持从已编译的FFI调用回入Lua；原生弹池词条回调在解释器边界执行。
jit.off(E.step,true);jit.off(E.advance,true)
return E
