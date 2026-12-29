-- ph3 系列共用一个原生模块。只在切换作品时重载脚本包。
if NativePh3Session then return NativePh3Session end
local loaded,owner
function NativePh3Session(profile)
local A=dofile('mod/GAME/original/bsm/api.lua')
local Project=dofile('mod/GAME/original/bsm/project_player.lua')
local touch=dofile('mod/GAME/original/native_touch.lua')
local Affixes=dofile('mod/GAME/original/rogue_affix_bridge.lua')
local F=profile.catalog
local M={practice=F,project=Project,serial=0}
local ffi=A.ffi
local Root,Slice,Carrier
local fields={'l','r','b','t','scrl','scrr','scrb','scrt'}
local function check(err)
 if err~=nil then error(profile.title..' ph3 '..ffi.string(err),2)end
end
local function live(m)return m and m.root and IsValid(m.root)and not m.root.stopped end
function M.layout(e)
 local scale=math.min(1,screen.width/640,screen.height/480)
 local x,y=screen.width/2,screen.height/2
 local w=lstg.world;w.l,w.r,w.b,w.t=-192,192,-224,224
 w.scrl,w.scrr,w.scrb,w.scrt=x-192*scale,x+192*scale,y-224*scale,y+224*scale
end
local function sync(m,s)
 if m.project then
  m.state.life,m.state.bombs=Project.life(m)-1,Project.stock(m).bombs
  return
 end
 local v=lstg.var
 m.state.life,m.state.bombs=s.lives,s.bombs
 if profile.sx then
  m.state.power=m.root.lib.BRSP_Power(0)
  m.spPower=m.state.power
 end
 v.lifeleft,v.power,v.bomb=s.lives,m.state.power,s.bombs
 v.score,v.graze=m.baseScore+s.score,m.baseGraze+s.graze
 local o=m.carrier
 if IsValid(o)then o.x,o.y,o.vx,o.vy=s.x-192,224-s.y,0,0;o.death=s.down end
end
local function resource(e,path,kind)
 local store=kind==1 and e.images or e.sounds
 if store[path]then return store[path]end
 local name=e.name..':'..path
 local pool=GetResourceStatus();SetResourceStatus(e.pool)
 if kind==1 then
  LoadTexture(name,profile.base..path);SetTextureSamplerState(name,'point+clamp')
 else LoadSound(name,profile.base..path)end
 SetResourceStatus(pool);store[path]=name
 return name
end
local function bgm(e,id)
 local case=e.case
 local track,row=profile.track(case,id)
 if not track then return end
 if e.track==track then return end
 e.track=track
 if e.bgm then StopMusic(e.bgm);RemoveResource(e.pool,4,e.bgm);musicList[e.bgm]=nil end
 local path=profile.base..'music/'..track
 e.bgm=e.name..':music'
 local _,playing=EnumRes('bgm');for _,key in pairs(playing)do StopMusic(key)end
 musicList[e.bgm]={row[2],row[2]-row[1],path=path}
 LoadMusic(e.bgm,path,row[2],row[2]-row[1]);PlayMusic(e.bgm)
end
local count=ffi.new('int[1]')
local quad={{},{},{},{}}
local function draw(e,layer)
 if e.stopped then return end
 if e.drawTick~=e.ticks then
  e.commands=e.lib.BRBSM_Render(count);e.length=tonumber(count[0]);e.drawTick=e.ticks
 end
 M.layout(e);SetViewMode('world')
 if layer==0 and profile.backdrop then profile.backdrop(e,resource) end
 local target=layer==2 and Affixes.beginDraw(profile.game)
 for i=0,e.length-1 do
  local cmd=e.commands[i]
  if cmd.layer==layer then
   local path=ffi.string(cmd.texture)
   local fallback=profile.sx and path:sub(1,1)=='@'
   local name=not fallback and resource(e,path,1)
   for j=0,3 do
    local q,p=quad[j+1],cmd.vertices[j]
    q[1],q[2],q[3],q[4],q[5],q[6]=p.x-192,224-p.y,.5,p.u,p.v,Color(tonumber(p.color))
   end
   if cmd.bullet==0 or not Affixes.giant(profile.game,{state=1,x=(quad[1][1]+quad[3][1])/2,y=224-(quad[1][2]+quad[3][2])/2})then
    if fallback then profile.draw(e,path,cmd,quad)else RenderTexture(name,cmd.blend==1 and'mul+add'or'',unpack(quad))end
   end
  end
 end
 if layer==2 then Affixes.endDraw(target)end
 if profile.overlay then profile.overlay(e,layer)end
 e.renders=e.renders+1
end
local inputs={{'up',1},{'down',2},{'left',4},{'right',8},{'shoot',16},{'slow',32},{'spell',64}}
local mix=ffi.new('float[2]')
local function step(e)
 if e.stopped or e.options.manual or e.lib.BRBSM_Read()[0].done~=0 then return end
 local m=e.session;local p=m.carrier;local keys,x,y=0,nil,nil
 local safe=lstg.var.cheat or (p.protect or 0)>0
 if m.project then
  Project.before(m);x,y=p.x+192,224-p.y
 else
  if not p.dialog and not p.lock then
   for _,pair in ipairs(inputs)do if KeyIsDown(pair[1])then keys=keys+pair[2]end end
  end
  p.slow=KeyIsDown('slow')and 1 or 0
  if not p.dialog and not p.lock and KeyIsDown('special')then
   if profile.game==102 then keys=keys+(p.slow==1 and 256 or 128)
   elseif profile.sx then keys=keys+128 end
  end
  if p.protect>0 then p.protect=p.protect-1 end
  local s=e.lib.BRBSM_Read()[0]
  local dx,dy=e.touch(s.x,s.y,p.slow==1 and s.slow or s.fast)
  if dx then x,y=s.x+dx,s.y+dy end
 end
 check(e.lib.BRBSM_Step(keys,safe and 1 or 0,x and 1 or 0,x or 0,y or 0))
 local s=e.lib.BRBSM_Read()[0];e.ticks=s.tick
 if e.options.continuous and s.music>0 and e.musicId~=s.music then e.musicId=s.music;bgm(e,s.music)end
 if m.project then
  if profile.game==102 then p.x,p.y=s.x-192,224-s.y end
  Project.after(m,s)
 end
 sync(m,s)
 for i=0,s.sounds-1 do
  local name=e.lib.BRBSM_Sound(i)
  if name~=nil then
   mix[0],mix[1]=1,0
   if profile.sx then e.lib.BRSP_SoundMix(i,mix,mix+1)end
   PlaySound(resource(e,ffi.string(name),5),mix[0],mix[1])
  end
 end
end
jit.off(step,true)
function M.spawn(state)
 if M.active then M.stop();M.active=nil end
 if not Carrier then Carrier=Class(object,{
  init=function(o,m)
   o.session=m;o.group,o.layer,o.colli,o.bound=GROUP.PLAYER,LAYER.PLAYER,false,false
   o.x,o.y,o.vx,o.vy=0,-160,0,0;o.a,o.b,o.protect,o.nextspell,o.death,o.slow=1,1,0,0,0,0;o.dialog,o.lock=false,false
  end,
  frame=function(o)if M.active~=o.session then object.RawDel(o)end end,
  render=function()end,del=function(o)if M.active==o.session then M.stop();M.active=nil end end,
 },true)end
 local unit=assert(NativePlayers.machine(profile.level,lstg.var.native_player_id))
 local m={state=state,weapon=unit.weapon}
 m.carrier=New(Carrier,m);m.carrier.name=unit.name;M.active=m
 player,lstg.player=m.carrier,m.carrier;return m.carrier
end
function M.stop(m)
 m=m or M.active
 if not m or not m.root then return end
 local e=m.root;m.root=nil
 if e.stopped then return end
 e.stopped=true
 if m.project then Project.stop(m)end
 for _,o in ipairs(e.slices or{})do if IsValid(o)then object.RawDel(o)end end
 for _,name in pairs(e.images)do RemoveResource(e.pool,1,name)end
 for _,name in pairs(e.sounds)do StopSound(name);RemoveResource(e.pool,5,name)end
 if e.bgm then StopMusic(e.bgm);RemoveResource(e.pool,4,e.bgm);musicList[e.bgm]=nil end
 for _,key in ipairs(fields)do lstg.world[key]=e.saved[key]end
 if e.modifier then
  e.lib.BRBSM_Modifier(nil);e.modifier:free();e.modifier=nil;Affixes.pending[profile.game]=nil
 end
 if owner==M then e.lib.BRBSM_Stop();owner=nil end;e.commands=nil
 if IsValid(e)then object.RawDel(e)end
end
function M.start(case,options)
 local m=M.active
 if m and(m.carrier~=player or not IsValid(m.carrier))then M.stop(m);M.active=nil;m=nil end
 if not m then
  assert(player and IsValid(player),profile.title..'项目自机尚未生成')
  m={project=true,carrier=player,weapon=0,state={power=0,life=0,bombs=0}};M.active=m
 end
 M.stop(m)
 if not Root then
  Root=Class(object,{
   init=function(o)o.group,o.layer,o.colli,o.bound=GROUP.GHOST,LAYER.BG,false,false;o.x,o.y=0,0 end,
   frame=step,render=function(o)draw(o,0)end,del=function(o)if o.session and o.session.root==o then M.stop(o.session)end end,
  },true)
  Slice=Class(object,{
   init=function(o,e,n)o.root,o.slice=e,n;o.group,o.layer,o.colli,o.bound=GROUP.GHOST,n==1 and LAYER.ENEMY or LAYER.ENEMY_BULLET,false,false;o.x,o.y=0,0 end,
   frame=function(o)if not IsValid(o.root)or o.root.stopped then object.RawDel(o)end end,
   render=function(o)if IsValid(o.root)then draw(o.root,o.slice)end end,
  },true)
 end
 if owner and owner~=M then owner.stop()end
 local lib=profile.sx and A.sxLibrary() or A.library()
 if loaded~=profile.base then
  local bytes=assert(lstg.LoadTextFile(profile.base..'script.bin'))
  check(lib.BRBSM_Open(bytes,#bytes));loaded=profile.base
 end
 check(lib.BRBSM_Start(case.source,case.rank,m.weapon,m.project and 0 or 1,ran:Int(0,2147483647),m.state.life,m.state.bombs,options and options.continuous and 1 or 0))
 if profile.sx and not m.project and options and options.continuous and case.stage>1 and case.stage<=6 and m.spPower then
  lib.BRSP_Power(m.spPower)
 end
 owner=M
 local e=New(Root);M.serial=M.serial+1
 e.name=profile.name..':'..M.serial;e.options=options or{};e.case=case;e.lib=lib;e.session=m;e.pool=GetResourceStatus()
 e.ticks,e.renders=0,0;e.saved,e.images,e.sounds={},{},{}
 for _,key in ipairs(fields)do e.saved[key]=lstg.world[key]end
 m.root,m.case=e,case;m.baseScore,m.baseGraze=lstg.var.score or 0,lstg.var.graze or 0
 e.slices={New(Slice,e,1),New(Slice,e,2)}
 if m.project then Project.new(m);Project.sync(m)
 else e.touch=touch.bind(m.carrier,1,192,224,e)end
 if lstg.var.rogue_run and RogueAffixes then
  local motions={}
  e.modifier=ffi.cast('BRBSM_Move',function(phase,id,x,y,oldx,oldy,radius,laser)
   local row=motions[id]
   if not row then row={};motions[id]=row end
   local dx,dy=profile.game==102 and 224 or 192,profile.game==102 and 16 or 0
   row.x,row.y=x[0]-dx,y[0]-dy
   if phase==0 then Affixes.position(profile.game,row)
   else Affixes.move(profile.game,row,oldx-dx,oldy-dy,radius,laser~=0)end
   x[0],y[0]=row.x+dx,row.y+dy
  end)
  lib.BRBSM_Modifier(e.modifier)
 end
 M.layout(e);bgm(e);sync(m,lib.BRBSM_Read()[0]);return e
end
function M.finished(e)
 local s=e.lib.BRBSM_Read()[0]
 return s.done~=0,e.case.role=='road'and'road_end'or(s.timer==0 or e.case.script_phase)and'script_boundary'or'defeat'
end
function M.activeNow()return live(M.active)end
return M
end
return NativePh3Session
