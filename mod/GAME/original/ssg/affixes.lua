-- Q26.6位置在原移动之后、原判定之前变换；关闭词条时不进入Lua回调。
local A=dofile('mod/GAME/original/ssg/api.lua');local N=dofile('mod/GAME/original/rogue_affix_bridge.lua')
local F={}
function F.start(e)
 local a=RogueAffixes
 if not(a and lstg.var.rogue_run)then return end
 e.affix_rows={}
 e.affix_callback=A.ffi.cast('BRSSG_MOVE',function(motion)
  local v=motion[0];local phase,id,x,y,ox,oy,radius,laser,spawn=v.phase,v.id,v.x,v.y,v.old_x,v.old_y,v.radius,v.laser,v.spawn
  local q=e.affix_rows[id];if not q then q={};e.affix_rows[id]=q end
  q.x,q.y=tonumber(x[0]),tonumber(y[0])
  if phase==0 then
   if spawn~=0 then N.spawn(q)else N.position(100,q)end
  else
   if spawn~=0 then N.spawn(q)end
   N.move(100,q,tonumber(ox),tonumber(oy),tonumber(radius),laser~=0)
  end
  x[0],y[0]=q.x,q.y
 end)
 e.lib.BRSSG_SetMove(e.affix_callback)
 F.update(e)
end
function F.update(e)
 local a=RogueAffixes;local active=a and a.enabled()
 e.lib.BRSSG_SetAffixes(active and a.giant_bullets and 1 or 0)
end
function F.stop(e)
 e.lib.BRSSG_SetMove(nil);e.lib.BRSSG_SetAffixes(0)
 if e.affix_callback then e.affix_callback:free();e.affix_callback=nil end
 N.pending[100]=nil;e.affix_rows=nil
end
function F.beginDraw()return N.beginDraw(100)end
function F.endDraw(target)N.endDraw(target)end
function F.note()
 if not(RogueAffixes and RogueAffixes.enabled())then return end
 local s=N.stats[100];if not s then return end
 s.draws=s.draws+1
 if RogueAffixes.black_bullets or RogueAffixes.white_bullets then s.tints=s.tints+1 end
end
function F.giant(c)
 SetImageState('ball_huge'..COLOR.BLUE,'mul+add',255,255,255,255)
 Render('ball_huge'..COLOR.BLUE,c.vertex[0].x-320,240-c.vertex[0].y,0,1,1)
 local s=N.stats[100];if s then s.giants=s.giants+1 end
end
return F
