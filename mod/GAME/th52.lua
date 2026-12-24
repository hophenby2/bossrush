-- 东方真珠岛 1.12。原作脚本与素材由本机导入。
local catalog=dofile('Resources/HSOB/catalog.lua')
local Session=dofile('mod/GAME/original/ph3_session.lua')({
 name='hsob',title='真珠岛',level=50,game=102,base='Resources/HSOB/',catalog=catalog,
 track=function(case,id)
  local mid=case.source:match('/%d%da_') or case.source:match('/05b_')
  local index=id or case.stage*2+((case.role=='road' or mid)and 0 or 1)
  local track=catalog.music[index]
  if track then return track.file,{track.first,track.last}end
 end
})
local W={code='TH52',level=50,session=Session,rows={},cards={}}
TH52=W;_editor_class.TH52=W;GameContent.ports[50]=W
local pilots={{'reimu','博丽灵梦'},{'marisa','雾雨魔理沙'},{'sakuya','十六夜咲夜'},{'kaguya','蓬莱山辉夜'}}
local colors={'红','紫','蓝','水','绿','黄','橙','虹','黑','白'}
local machines={}
for _,color in ipairs({0,1,2,3,4,5,6,8,9,7})do
 for n,pilot in ipairs(pilots)do
  machines[#machines+1]={id=pilot[1]..'_'..color,weapon=n-1+4*color,
   pilot=pilot[2],name=pilot[2]..' · '..colors[color+1],art=pilot[1],color=color}
 end
end
-- 原版 ScenePlayerSelect 从七种颜色中任选两种，按色号排序。红紫使用原有的虹色编号。
local function rainbowID(art,a,b)
 if a==0 and b==1 then return art..'_7' end
 return art..'_7_'..a..'_'..b
end
for a=0,5 do for b=a+1,6 do
 if a~=0 or b~=1 then
  for n,pilot in ipairs(pilots)do
   machines[#machines+1]={id=rainbowID(pilot[1],a,b),weapon=40+4*(7*a+b)+n-1,
    pilot=pilot[2],name=pilot[2]..' · 虹 '..colors[a+1]..colors[b+1],art=pilot[1],color=7,pair=true}
  end
 end
end end
NativePlayers.register(50,'TH52@BossRush',machines,{spawn=Session.spawn,reset=function(s,v,spell)
 s.life,s.power,s.bombs=spell and 0 or 2,400,spell and 0 or 3
 v.lifeleft,v.power,v.bomb=s.life,s.power,s.bombs
end})
-- 将同一角色的不同装备分在第二页，避免移动端将 36 种组合挤在同一屏。
function W.selectMachine(source,route,group,launch)
 if not route then
  local card=_sc_pr_table[W.level][group[2]].sc_group[1].card
  route={level=W.level,native='hsob',difficulty=card.bsm_case.rank>=4 and 'extra' or 'normal'}
 end
 local saved=scoredata.practice_machines and scoredata.practice_machines[tostring(W.level)]
 local selector,rows,groups=nil,{},{}
 local function back()menu.FadeOut(selector);menu.FadeIn(source)end
 local function choose(menuObject,id)
  scoredata.practice_machines=scoredata.practice_machines or {}
  scoredata.practice_machines[tostring(W.level)]=id
  launch(menuObject,id)
 end
 local function show(previous,title,list,cancel)
  list[#list+1]={'返回',cancel,'Back',key='back'}
  local view=New(main_menu,title,list,cancel)
  view.practice_players=true
  for i,row in ipairs(list)do
   if row.key==saved then view.pos,view._pos,view.pos_pre=i,i,i end
  end
  menu.FadeOut(previous);menu.FadeIn(view)
  return view
 end
 local function selectPair(previous,art,first)
  local view,items=nil,{}
  local function cancel()menu.FadeOut(view);menu.FadeIn(previous)end
  for index=0,6 do
   if index~=first then
    local color=index
    items[#items+1]={colors[color+1],function()
     if first then choose(view,rainbowID(art,math.min(first,color),math.max(first,color)))
     else selectPair(view,art,color)end
    end,''}
   end
  end
  local label=first and ('虹 · '..colors[first+1]..' + 选择第二色') or '虹 · 选择第一色'
  view=show(previous,label,items,cancel)
 end
 for _,machine in ipairs(OriginalSequence.machines(route))do
  local id=machine.id
  if machine.kind=='project'then
   rows[#rows+1]={machine.name,function()choose(selector,id)end,'',key=id}
  else
   local group=groups[machine.art]
   if not group then
    group={choices={}}
    groups[machine.art]=group
    group.row={machine.pilot,function()
     local equipment,items=nil,{}
     local function cancel()menu.FadeOut(equipment);menu.FadeIn(selector)end
     for _,choice in ipairs(group.choices)do
      local key=choice.id
      local rainbow=choice.color==7
      local selected=rainbow and saved and saved:match('^'..key..'_')
      items[#items+1]={choice.name,function()
       if rainbow then selectPair(equipment,machine.art)else choose(equipment,key)end
      end,'',key=selected and saved or key}
     end
     equipment=show(selector,'选择装备',items,cancel)
    end,'',key=machine.art}
    rows[#rows+1]=group.row
   end
   if not machine.pair then group.choices[#group.choices+1]=machine end
   if id==saved then group.row.key=id end
  end
 end
 selector=show(source,'选择机体',rows,back)
end
return dofile('mod/GAME/original/ph3_work.lua')(W,'真珠岛','hsob')
