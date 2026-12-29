-- 私有诊断入口；正式发行包不包含本文件，存档由专用根目录隔离。
local ffi=require('ffi');local V={}
function V.state()
 assert(not BossRushDesktop and AndroidPlatform and ffi.os=='Linux','六作安卓验收运行在错误的平台')
 local renderer=assert(lstg.AndroidRendererInfo)()
 assert(type(renderer)=='string'and #renderer>0,'缺少实际GPU状态')
 return {platform='Android',renderer=renderer,ffi_os=ffi.os,ffi_arch=ffi.arch,jit_enabled=jit.status(),width=screen.width,height=screen.height,portrait=AndroidPortrait.enabled()}
end
function V.install()
 assert(AndroidPlatform.writable:match('/bossrush%-six%-validation/'),'六作验收没有使用独立存档目录')
 AndroidSixValidation=V
 local f=assert(io.open('User/official-six-request.json','rb'));local q=DeSerialize(f:read('*a'));f:close()
 assert(q.kind=='practice'or q.kind=='sequence'or q.kind=='war','未知六作验收入口')
 local display_frame,last_input_frame=0,-1
 local pending,views
 local function save_views()
  local f=assert(io.open('User/official-six-capture-views.json','wb'));f:write(Serialize(views));f:close()
 end
 if q.capture then
  views={}
  Snapshot=function(path)
   assert(not pending,'前一张安卓画面尚未确认')
   pending={path=path,frame=display_frame}
   views[path]={capture_method='adb-screencap',held_frames=0};save_views()
  end
 end
 -- 仅定位渲染状态的对照运行；汇总工具拒绝把这些开关计入正式矩阵。
 if q.probe_no_depth then
  local depth=SetZBufferEnable
  SetZBufferEnable=function()return depth(false,false)end;lstg.SetZBufferEnable=SetZBufferEnable
 end
 if q.probe_no_clip then lstg.AndroidSpriteClipping(false)end
 if q.probe_no_uniform_cache then lstg.AndroidSharedUniforms(false)end
 if q.probe_no_ia_cache then lstg.AndroidReuseInputAssemblers(false)end
 setting.androidPortrait=q.portrait==true
 if AndroidPortrait then AndroidPortrait.configure(setting)end
 local name=q.kind=='practice'and'official_six_test.lua'or q.kind=='war'and'official_six_war_test.lua'
 if q.kind=='practice'and(q.game==101 or q.game==102 or q.game==103) then name='bsm_test.lua'
 elseif q.kind=='sequence'and(q.key:match('^bsm_')or q.key:match('^hsob_')or q.key:match('^sp_'))then name='bsm_sequence_test.lua'
 elseif q.kind=='practice'and q.game==100 then name='ssg_test.lua'
 elseif q.kind=='sequence'and q.key:match('^ssg_')then name='ssg_sequence_test.lua'
 elseif q.kind=='sequence'then
  local game=assert(tonumber(q.key:match('^th(%d+)_')))
  name=game<6 and'official_pc98_sequence_test.lua'or'official_six_sequence_test.lua'
 end
 dofile('android/'..name).install()
 local input,frame=AndroidInput.render,FrameFunc
 AndroidInput.render=function()
  last_input_frame=display_frame;input()
  if pending and display_frame>pending.frame then
   local w=lstg.world;local portrait=AndroidPortrait.enabled();local buttons
   if portrait then
    local sx,sy=AndroidPortrait.slowButton();local bx,by=AndroidPortrait.bombButton()
    buttons={{sx,sy},{bx,by}}
   else buttons={{52,210},{52,50},{920,518}}end
   views[pending.path]={capture_method='adb-screencap',held_frames=display_frame-pending.frame,
    width=screen.width,height=screen.height,world={w.scrl,w.scrr,w.scrb,w.scrt},buttons=buttons,
    input_loading=AndroidInput.loading(),input_menu=AndroidInput.menuMode(),portrait=portrait,
    input_rendered=display_frame==last_input_frame,end_scene_canonical=EndScene==lstg.EndScene}
   save_views()
  end
 end
 FrameFunc=function()
  display_frame=display_frame+1
  if pending then
   -- 保持同一逻辑帧并继续实际绘制；宿主等完整GPU帧后用安卓系统截图，再确认继续。
   local f=io.open('User/official-six-capture-ack.json','rb')
   local ack;if f then ack=DeSerialize(f:read('*a'));f:close()end
   if not ack or ack.path~=pending.path then return false end
   pending=nil
  end
  return frame()
 end
 if q.probe_touch then
  local previous=FrameFunc;local samples={}
  local function sample()
   if not player or not IsValid(player)or AndroidInput.loading()or AndroidInput.menuMode()then return end
   local works={[11]=TH44,[12]=TH45,[16]=TH46,[2]=TH47,[4]=TH48,[5]=TH49}
   local game=q.game or q.works[1].game;local work=game==100 and TH50 or game==101 and TH51 or game==103 and TH53 or game==102 and TH52 or works[game]
   local m=work.session.active;local root=m and m.root
   if not root or not IsValid(root)then return end
   local x,y
   if game==101 or game==102 or game==103 then local s=root.lib.BRBSM_Read()[0];x,y=s.x-192,224-s.y
   elseif game==100 then local s=root.lib.BRSSG_State()[0];x,y=s.x/64-320,240-s.y/64
   elseif game==11 then x,y=m.controller.player.x,224-m.controller.player.y
   elseif game==12 then local p=root.runtime.controller.player;x,y=p.x,224-p.y
   elseif game==16 then local p=root.runtime.player.pos;x,y=p.x,224-p.y
   elseif game==2 then local p=root.session.world.player;x,y=p.x-208,176-p.y
   elseif game==4 then local p=root.session.world.movement;x,y=p.x/16-192,184-p.y/16
   else local p=root.session.world.player;x,y=p.x/16-192,184-p.y/16 end
   samples[#samples+1]={frame=display_frame,x=x,y=y,carrier_x=player.x,carrier_y=player.y,
    target_x=KeyState.touch_x,target_y=KeyState.touch_y}
   if game<6 and root.audio and PC98NativeAudio then samples[#samples].audio=PC98NativeAudio.stats(root.audio)end
   if #samples>900 then table.remove(samples,1)end
   local w=lstg.world
   local f=assert(io.open('User/official-six-touch.json.tmp','wb'))
   f:write(Serialize({samples=samples,width=screen.width,height=screen.height,world={w.scrl,w.scrr,w.scrb,w.scrt},
    window=V.state(),ready=#samples>=30}));f:close()
   os.rename('User/official-six-touch.json.tmp','User/official-six-touch.json')
  end
  FrameFunc=function()local done=previous();if display_frame%6==0 then sample()end;return done end
 end
 if q.probe_no_mesh or q.probe_no_background then
  local render=RenderFunc
  function RenderFunc()
   local m=TH44 and TH44.session.active;local root=m and m.root;local meshes={};local layer=root and root.background_layer;local hidden=layer and layer.hide
   if root and q.probe_no_mesh then for a in pairs(root.scene.actors)do if a.mesh then meshes[a]=a.mesh;a.mesh=nil end end end
   if layer and q.probe_no_background then layer.hide=true end
   render()
   for a,mesh in pairs(meshes)do a.mesh=mesh end
   if layer then layer.hide=hidden end
  end
 end
 if q.render_probe then
  ffi.cdef[[void glGetIntegerv(unsigned int,int*);void glGetIntegeri_v(unsigned int,unsigned int,int*);
   unsigned int glGetError(void);unsigned int glCheckFramebufferStatus(unsigned int);
   void glBindBuffer(unsigned int,unsigned int);void* glMapBufferRange(unsigned int,intptr_t,intptr_t,unsigned int);unsigned char glUnmapBuffer(unsigned int);
   void glActiveTexture(unsigned int);int glGetUniformLocation(unsigned int,const char*);void glGetUniformiv(unsigned int,int,int*);
   void glGetVertexAttribiv(unsigned int,unsigned int,int*);]]
  local gl=ffi.load('libGLESv2.so');local render=RenderFunc;local count=0
  local function values(code,n)local a=ffi.new('int[4]');gl.glGetIntegerv(code,a);local out={};for i=0,n-1 do out[#out+1]=tonumber(a[i])end;return out end
  function RenderFunc()
   render();count=count+1
   if count%30==0 then
    local row={stage=stage.current_stage and stage.current_stage.stage_name,window=V.state(),
     viewport=values(0xba2,4),scissor=values(0xc10,4),scissor_enabled=values(0xc11,1),
     depth=values(0xb71,1),depth_write=values(0xb72,1),color_mask=values(0xc23,4),
     framebuffer=values(0x8ca6,1),program=values(0x8b8d,1),framebuffer_status=tonumber(gl.glCheckFramebufferStatus(0x8d40)),
     cull=values(0xb44,1),cull_mode=values(0xb45,1),front_face=values(0xb46,1),
     blend=values(0xbe2,1),blend_src=values(0x80c9,1),blend_dst=values(0x80c8,1),blend_eq=values(0x8009,1),
     stencil=values(0xb90,1),stencil_func=values(0xb92,1),stencil_ref=values(0xb97,1),stencil_mask=values(0xb93,1),raster_discard=values(0x8c89,1),
     error=tonumber(gl.glGetError()),mask_time=mask_fader.time,world=lstg.world,offset=lstg.worldoffset}
    local id=ffi.new('int[1]');gl.glGetIntegeri_v(0x8a28,0,id);row.uniform_buffer=tonumber(id[0])
    if id[0]~=0 then
     local previous=values(0x8a28,1)[1];gl.glBindBuffer(0x8a11,id[0]);local data=gl.glMapBufferRange(0x8a11,0,64,1)
     if data~=nil then local p=ffi.cast('float*',data);row.matrix={};for i=0,15 do row.matrix[#row.matrix+1]=tonumber(p[i])end;gl.glUnmapBuffer(0x8a11)end
     gl.glBindBuffer(0x8a11,previous)
    end
    row.probe_error=tonumber(gl.glGetError())
    local location=gl.glGetUniformLocation(row.program[1],'u_texture');row.texture_location=location
    if location>=0 then
     gl.glGetUniformiv(row.program[1],location,id);row.texture_unit=tonumber(id[0]);local previous=values(0x84e0,1)[1]
     gl.glActiveTexture(0x84c0+id[0]);row.texture=values(0x8069,1);gl.glActiveTexture(previous)
    end
    row.attributes={}
    for i=0,2 do local attr={};for _,code in ipairs({0x8622,0x8623,0x8624,0x8625,0x886a,0x889f})do gl.glGetVertexAttribiv(i,code,id);attr[#attr+1]=tonumber(id[0])end;row.attributes[#row.attributes+1]=attr end
    local m=TH44 and TH44.session.active;local root=m and m.root
    if root then row.meshes=0;for a in pairs(root.scene.actors)do if a.mesh then row.meshes=row.meshes+1 end end;row.field_capture=root.field_capture or false end
    local f=assert(io.open('User/official-six-gl.json','wb'));f:write(Serialize(row));f:close()
   end
  end
 end
 if q.profile then
  local sampler=require('jit.profile');local samples={};local section='idle';local last=lstg.AndroidClock();local sampling=false
  local function sample(thread,count,state)
   local key=section..'/'..state..'/'..sampler.dumpstack(thread,'pl;',8)
   samples[key]=(samples[key]or 0)+count
   local now=lstg.AndroidClock()
   if now-last>5 then
    last=now;local f=assert(io.open('User/official-six-profile-partial.json','wb'));f:write(Serialize({section=section,state=state,stack=key,samples=samples}));f:close()
   end
  end
  jit.off(sample,true)
  local frame,render=FrameFunc,RenderFunc
  function FrameFunc()
   section='logic';local done=frame();section='idle'
   if not sampling and stage.current_stage and stage.current_stage.stage_name=='Spell Practice@Spell Practice'and not(ui.ResourceLoading and ui.ResourceLoading.state)then
    samples={};sampling=true;last=lstg.AndroidClock();sampler.start('fi20',sample)
   end
   if done then
    sampler.stop();local f=assert(io.open('User/official-six-profile.json','wb'));f:write(Serialize(samples));f:close()
   end
   return done
  end
  function RenderFunc()section='render';render();section='idle'end
 end
 lstg.SystemLog('BOSSRUSH_ANDROID_SIX: '..q.run_id..' '..q.kind)
end
return V
