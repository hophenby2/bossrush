-- 同帧真实GPU参考：项目原64像素大玉 vs PC98预乘像素合成，含黑白词条。
local T={}
function T.install()
 ext.Debugging=function()end;AndroidFocus=function()end;GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
 local f=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local q=DeSerialize(f:read('*a'));f:close()
 local N=dofile('mod/GAME/original/rogue_affix_bridge.lua');local P=dofile('mod/GAME/original/pc98/rogue_raster.lua')
 local Pixels=dofile('mod/GAME/original/pc98/pixels.lua');local ffi=require('ffi')
 local report={run_id=q.run_id,source_fingerprint=q.source_fingerprint,records={},passed=false,finished=false}
 local scene=stage.New('WarPixelsTest');local started,complete=false,false;local textures={}
 local function save()local out=assert(io.open('User/war-pixels.json','wb'));out:write(Serialize(report));out:close()end
 local function configure(index)
  RogueAffixes.giant_bullets=true;RogueAffixes.black_bullets=index==2;RogueAffixes.white_bullets=index==3
 end
 function scene:init()
  ext.notUIdraw=true;lstg.var.rogue_run={mode='affixed'};report.window=lstg.MacWindowState()
  assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2)
  plus.CreateDirectory('snapshot');cc.Director:getInstance():setAnimationInterval(1/1000)
  local colors={};for i=0,15 do colors[i]={0,0,0}end
  for index=1,3 do
   configure(index);local page=ffi.new('uint8_t[?]',32768*8);local labels=ffi.new('uint8_t[?]',32768*8)
   P.begin(page,5,index,labels);assert(P.giant(page,320,200,false))
   local rgba=ffi.new('uint32_t[?]',640*400)
   for y=0,399 do for x=0,639 do rgba[y*640+x]=P.resolve(page,y*640+x,colors,'foreground')or 0 end end
   local pixels=Pixels.new('war:giant:fixture:'..index,640,400,ffi.string(rgba,640*400*4));textures[index]=pixels
   LoadImage(pixels.image..':crop',pixels.name,288,168,64,64)
  end
  save()
 end
 function scene:render()
  if complete then return end
  SetViewMode('ui');SetImageScale(1/screen.scale);RenderClear(Color(255,0,0,0));lstg.SetZBufferEnable(false)
  for index=1,3 do
   configure(index);local y=screen.height/2+150-(index-1)*150;local left,right=math.floor((screen.width/2-85)*screen.scale+.5)/screen.scale,math.floor((screen.width/2+85)*screen.scale+.5)/screen.scale;y=math.floor(y*screen.scale+.5)/screen.scale
   for _,x in ipairs({left,right})do
    SetImageState('white','',Color(255,40,60,80));RenderRect('white',x-32/screen.scale,x+32/screen.scale,y-32/screen.scale,y+32/screen.scale)
    SetImageState('white','',Color(255,90,30,140));RenderRect('white',x-8/screen.scale,x+8/screen.scale,y-28/screen.scale,y+28/screen.scale)
   end
   local target=N.beginDraw(90+index);assert(N.giant(90+index,{state=1,x=left,y=224-y},255,true));N.endDraw(target)
   SetImageState(textures[index].image..':crop',P.blend(),Color(255,255,255,255));Render(textures[index].image..':crop',right,y)
   report.records[index]={mode=index,reference={left*screen.scale+screen.dx-32,setting.resy-y*screen.scale-screen.dy-32},actual={right*screen.scale+screen.dx-32,setting.resy-y*screen.scale-screen.dy-32},size={64,64}}
  end
  if self.timer>=8 then report.path='snapshot/war-pixels.png';Snapshot(report.path);report.passed,report.finished,complete=true,true,true;save()end
 end
 local frame,render=FrameFunc,RenderFunc
 local function fail(err)report.error=tostring(err);report.finished,complete=true,true;save()end
 FrameFunc=function()
  if complete then return true end
  local ok,err=xpcall(function()assert(not frame());local s=stage.current_stage
   if not started and s and s.stage_name=='menu'and s.timer>=90 then started=true;stage.Set('none','WarPixelsTest')end
  end,debug.traceback);if not ok then fail(err)end;return complete
 end
 RenderFunc=function()if not complete then local ok,err=xpcall(render,debug.traceback);if not ok then fail(err)end end end
end
return T
