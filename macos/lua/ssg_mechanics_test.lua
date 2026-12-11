-- 从正式关卡入口检查真实Bomb和受弹；关闭诊断无敌，不写敌机HP或生成测试弹。
local T={}
function T.install()
 local f=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local q=DeSerialize(f:read('*a'));f:close()
 local r={run_id=q.run_id,source_fingerprint=q.source_fingerprint,machine=q.machine,errors={}}
 local frames,started,done=0,false,false;local initial,bombFrame,root,returning
 local function save()local o=assert(io.open('User/ssg-mechanics.json','wb'));o:write(Serialize(r));o:close()end
 GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end;ext.Debugging=function()end;AndroidFocus=function()end
 cc.Director:getInstance():setAnimationInterval(1/1000);SaveResume.INTERVAL=math.huge
 local input,frame,render=GetInput,FrameFunc,RenderFunc
 function GetInput()
  input();if not started then return end
  KeyState.shoot,KeyState.spell,KeyState.slow=false,false,true
  KeyState.left,KeyState.right,KeyState.up,KeyState.down=false,false,false,false
  lstg.var.cheat=false
  local m=TH50.session.active;local e=m and m.root
  if e and not e.stopped then
   root=e;local s=e.lib.BRSSG_State()[0]
   if not initial then
    assert((m.project==true)==(q.machine:match('^project:')~=nil),'自机标记不一致')
    initial={lives=tonumber(s.lives),bombs=tonumber(s.bombs),dead=lstg.var.dead or 0,project=m.project==true}
    r.initial=initial
   end
   if not bombFrame and s.bullets>=20 and s.invincible==0 then
    KeyState.spell=true;bombFrame=frames;r.bomb_before=tonumber(s.bombs)
   end
  end
 end
 local function one()
  local ok,err=xpcall(function()
   assert(not frame(),'验收前退出');frames=frames+1;assert(frames<20000,'真实受弹/Bomb检查超时')
   local scene=stage.current_stage
   if not started then
    if scene and scene.stage_name=='menu'and scene.timer>=90 then
     GameDebug.enabled=true;assert(OriginalSequence.start('ssg_lunatic',q.machine,nil,'1'));started=true;save()
    end;return
   end
   local m=TH50.session.active;local e=m and m.root
   if e and IsValid(e)and not e.stopped then
    local s=e.lib.BRSSG_State()[0]
    if bombFrame and not r.bomb and s.bombs<r.bomb_before then
     r.bomb={before=r.bomb_before,after=tonumber(s.bombs),ticks=e.ticks};save()
    end
    local hit=initial and(initial.project and(lstg.var.dead or 0)>initial.dead or not initial.project and s.lives<initial.lives)
    if r.bomb and hit and not returning then
     r.hit={lives=tonumber(s.lives),dead=lstg.var.dead or 0,ticks=e.ticks};r.ticks,r.renders=e.ticks,e.renders
     assert(e.renders>0 and r.bomb.after==r.bomb.before-1,'Bomb未按一次扣库存')
     returning=true;OriginalSequence.finish(scene,true);save()
    end
   end
   if returning and scene and scene.stage_name=='menu'and scene.timer>=90 then
    assert(root.stopped and not IsValid(root),'受弹退出后残留执行体')
    local n=0;for _,g in ipairs({GROUP.ENEMY,GROUP.ENEMY_BULLET,GROUP.ENEMY_BULLET2,GROUP.LASER})do for _ in ObjList(g)do n=n+1 end end
    assert(n==0,'受弹退出后残留敌机或弹幕')
    r.remaining,r.window,r.passed,r.finished=0,lstg.MacWindowState(),true,true;done=true;save()
   end
  end,debug.traceback)
  if not ok then r.errors[#r.errors+1]=err;r.finished,r.passed,done=true,false,true;save()end
  return done
 end
 function FrameFunc()for _=1,16 do if one()then return true end end;return false end
 function RenderFunc()if not done then render()end end
end
return T
