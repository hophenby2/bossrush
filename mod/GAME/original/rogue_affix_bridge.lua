-- 原生弹池的战记边界。只变换最终位移/绘制，不改速度、指令、时钟或原随机数。
if NativeRogueAffixes then return NativeRogueAffixes end
local ffi=require('ffi');local fp=ffi.new('float[1]')
local N={pending={},states=setmetatable({},{__mode='k'}),paths=setmetatable({},{__mode='k'}),serial=0,stats={}}
local function affixes()
 local a=RogueAffixes
 return not N.suppressed and a and a.enabled()and a or nil
end
function N.preparation(fn)
 return function(...)
  local previous=N.suppressed;N.suppressed=true
  local ok,result=pcall(fn,...);N.suppressed=previous
  if not ok then error(result,0)end;return result
 end
end
local function word(x)return(x+32768)%65536-32768 end
local function trunc(x)return x<0 and math.ceil(x)or math.floor(x)end
local function float(x)fp[0]=x;return tonumber(fp[0])end
local function native_number(game,x)if game==100 then return trunc(x)elseif game<6 then return word(trunc(x))else return float(x)end end
function N.radius11(b)
 local size=b.collision_size or b.definition and b.definition.collision_size or 0
 return b.collision_round and size or size*.5
end
function N.before(game)
 local rows=N.pending[game];if not rows then return end
 for b,q in pairs(rows)do
  b.x,b.y=b.x-q.dx,b.y-q.dy
  b.x,b.y=native_number(game,b.x),native_number(game,b.y)
 end
 N.pending[game]=nil
end
function N.clear()
 for game in pairs(N.pending)do N.before(game)end
 N.states=setmetatable({},{__mode='k'});N.paths=setmetatable({},{__mode='k'});N.serial=0
 if PC98RogueRaster then PC98RogueRaster.clearAll()end
end
function N.path(game,key,p)
 local x,y=p.x,p.y;local s=N.paths[key]
 if affixes()and s then p.x,p.y=s.x+(x-s.nx),s.y+(y-s.ny);N.move(game,p,s.x,s.y,0,true)end
 N.paths[key]={nx=x,ny=y,x=p.x,y=p.y}
end
function N.spawn(b)
 N.states[b]=nil
 for _,rows in pairs(N.pending)do rows[b]=nil end
end
function N.position(game,b)
 local rows=N.pending[game];local q=rows and rows[b]
 if q then
  b.x,b.y=b.x-q.dx,b.y-q.dy
  b.x,b.y=native_number(game,b.x),native_number(game,b.y)
  rows[b]=nil
 end
 return b.x,b.y
end
function N.move(game,b,oldx,oldy,radius,laser,motionOnly)
 local a=affixes();if not a then return end
 local fixed=game<6 or game==100;local unit=game==100 and 64 or fixed and 16 or 1
 local ox,oy=game==100 and 320 or game==2 and 224 or fixed and 192 or 0,game==100 and 240 or game==2 and 200 or fixed and 184 or 224
 local rate=a.motionRate({a=radius or 0,b=radius or 0},oldx/unit-ox,oy-oldy/unit,laser)
 local dx,dy=b.x-oldx,b.y-oldy;if game<6 then dx,dy=word(dx),word(dy)end
 local rawx,rawy=b.x,b.y
 local s=N.states[b];if not s then N.serial=N.serial+1;s={id=N.serial,fx=0,fy=0};N.states[b]=s end
 if rate~=1 then
  local nx,ny=oldx+dx*rate,oldy+dy*rate
  if fixed then
   nx,ny=nx+s.fx,ny+s.fy;local x,y=trunc(nx),trunc(ny);s.fx,s.fy=nx-x,ny-y;nx,ny=native_number(game,x),native_number(game,y)
  else nx,ny=float(nx),float(ny)end
  b.x,b.y=nx,ny
 end
 local stats=N.stats[game]or{moves=0,scaled=0,chaos=0,draws=0,giants=0,tints=0,samples={}};N.stats[game]=stats
 stats.moves=stats.moves+1;if rate~=1 then stats.scaled=stats.scaled+1 end
 if a.chaos and not laser and not motionOnly then
  local run=lstg.var.rogue_run
  local seed=1+((run.seed or 0)+(run.current or 0)*104729+(run.affix_time or 0)*13007+s.id*65537+game*8191)%2147483646
  seed=seed*48271%2147483647;local r=math.sqrt(seed/2147483647)
  seed=seed*48271%2147483647;local angle=seed*(2*math.pi/2147483647)
  local base_x,base_y=b.x,b.y
  local rows=N.pending[game]or{};N.pending[game]=rows
  local nx,ny=b.x+r*math.cos(angle)*unit,b.y-r*math.sin(angle)*unit
  nx,ny=native_number(game,nx),native_number(game,ny)
  b.x,b.y=nx,ny;rows[b]={dx=nx-base_x,dy=ny-base_y};stats.chaos=stats.chaos+1
 end
 if rate~=1 and #stats.samples<8 then stats.samples[#stats.samples+1]={old={oldx,oldy},native={rawx,rawy},final={b.x,b.y},rate=rate,unit=unit}end
end
local prepared={};local titles
function N.beginDraw(game)
 local a=affixes();if not a or not(a.black_bullets or a.white_bullets)then return end
 local target='native_affix_bullets_'..game
 if not prepared[game]then
  local pool=GetResourceStatus();SetResourceStatus('global');CreateRenderTarget(target)
  if not CheckRes('fx','native_affix_ink')then LoadFX('native_affix_ink','shader/rogue_affixes.hlsl')end
  SetResourceStatus(pool);prepared[game]=true
 end
 PushRenderTarget(target);RenderClear(Color(0));return target
end
function N.endDraw(target)
 if not target then return end
 PopRenderTarget(target)
 local a=RogueAffixes
 titles=titles or dofile('mod/rogue_titles.lua')
 titles.canvas(function()PostEffect('native_affix_ink',target,6,'',{{0,0,0,0},{2,a.white_bullets and 1 or 0,0,0}},{})end)
end
function N.giant(game,b,alpha,visible)
 local a=affixes();if not a then return false end
 local s=N.stats[game];if s then s.draws=s.draws+1;if a.black_bullets or a.white_bullets then s.tints=s.tints+1 end end
 if not a.giant_bullets or b.state~=1 and b.state~=2 then return false end
 if visible==false then return true end
 SetImageState('ball_huge'..COLOR.BLUE,'mul+add',alpha or 255,255,255,255)
 Render('ball_huge'..COLOR.BLUE,b.x,224-b.y,0,1,1)
 if s then s.giants=s.giants+1 end;return true
end
NativeRogueAffixes=N
return N
