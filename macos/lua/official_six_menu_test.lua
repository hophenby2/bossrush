-- 六作筛选入口与原始预览纹理；真实绘制三个高级选项布局。
local T={}
function T.install()
 local f=assert(io.open(assert(os.getenv('BOSSRUSH_MAC_CASE_CONFIG')),'rb'));local q=DeSerialize(f:read('*a'));f:close()
 local report={run_id=q.run_id,source_fingerprint=q.source_fingerprint,records={},passed=false,finished=false};local U=dofile('THlib/UI/rogue_pool.lua');local index,age,started,complete=1,0,false,false;local finishing=false;local modes={'single','staged','affixed'}
 local scene=stage.New('OfficialSixMenuTest');scene.is_menu=true;local menu
 local function save()local out=assert(io.open('User/official-six-menu.json','wb'));out:write(Serialize(report));out:close()end
 local function next_menu()
  if index>3 then
   local level=index+38;local entry
   for _,candidate in ipairs(OriginalSequence.catalog.entries)do if candidate.level==level then entry=candidate;break end end
   assert(entry,'顺序作品缺少入口')
   local rows={};local projects=0
   for _,machine in ipairs(OriginalSequence.machines(entry))do
    rows[#rows+1]={machine.name,function()end,'',key=machine.id}
    if machine.kind=='project'then projects=projects+1 end
   end
   assert(projects==4,'完整顺序缺少项目机体')
   rows[#rows+1]={'返回',function()end,'Back'}
   menu={alpha=1,timer=60,text={},sub_title={},nopos={},pos=#rows-4,_pos=#rows-4,pos_changed=0,tri_alpha=1,content=rows}
   for i,row in ipairs(rows)do menu.text[i]=row[1];menu.sub_title[i]=row[3]end
   age=0;report.records[index]={variant='machines-'..level,level=level,machines=#rows-1,project=projects};return
  end
  menu={alpha=1,timer=60,pool_expanded=true,pool_variant=modes[index],pool_options=RogueTen.defaultFilters(modes[index]),pool_focus=2,fixed_player=true,pool_notice_time=0};age=0
  local entries=U.entries(menu);local count=0;local found={}
  for i,e in ipairs(entries)do
   if e.group=='stages'then count=count+1;found[e.key]=true end
   local h=e.height or 14
   for j=1,i-1 do local b=entries[j];local bh=b.height or 14;assert(e.x>=b.x+(b.width or 200)or b.x>=e.x+(e.width or 200)or e.y-h>=b.y+bh or b.y-bh>=e.y+h,'筛选按钮重叠')end
  end
  for level=42,47 do assert(found['TH'..(level+2)]and CheckRes('tex','stage_pic'..level),'缺少六作筛选/预览')end
  assert(count==(index==1 and 17 or 16));report.records[index]={variant=modes[index],stages=count}
 end
 function scene:init()
  report.window=lstg.MacWindowState();assert(not report.window.visible and not report.window.focused and report.window.activation_policy==2);plus.CreateDirectory('snapshot')
  local export=assert(loadfile(q.exporter))();report.names=export('User/boss-name-catalog.lua');next_menu()
 end
 function scene:frame()age=age+1 end
 function scene:render()
  SetViewMode('ui');RenderClear(Color(255,12,22,32));if index>3 then main_menu.render(menu)else U.render(menu)end
  if finishing then
   local ready=true
   for _,row in ipairs(report.records)do local f=io.open(row.path,'rb');if f then ready=ready and f:seek('end')>0;f:close()else ready=false end end
   assert(age<180,'原生截图写入未完成')
   if age>=30 and ready then report.passed,report.finished,complete=true,true,true;save()end
   return
  end
  if age>=3 then local row=report.records[index];row.path='snapshot/six-menu-'..row.variant..'.png';Snapshot(row.path)
   if index==9 then finishing=true;age=0 else index=index+1;next_menu()end
  end
 end
 ext.Debugging=function()end;AndroidFocus=function()end;GetLastKey=function()return KEY.NULL end;GetMouseState=function()return false end
 local frame,render=FrameFunc,RenderFunc
 local function fail(err)report.error=tostring(err);report.finished,complete=true,true;save()end
 FrameFunc=function()local ok,err=xpcall(function()if complete then return end;assert(not frame(),'菜单检查提前退出');local s=stage.current_stage;if not started and s and s.stage_name=='menu'and s.timer>=90 then started=true;stage.Set('none','OfficialSixMenuTest')end end,debug.traceback);if not ok then fail(err)end;return complete end
 RenderFunc=function()if not complete then local ok,err=xpcall(render,debug.traceback);if not ok then fail(err)end end end
end
return T
