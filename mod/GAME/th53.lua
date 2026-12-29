-- 东方潮圣书 v1.01a，使用 ph3sx 独立解释器。未导入媒体时保留旧版绘制路径。
local catalog=dofile('Resources/SP/catalog.lua')
local pilots={{'reimu','博丽灵梦'},{'marisa','雾雨魔理沙'},{'shou','寅丸星'},{'hecatia','赫卡提亚'}}
local function music(case,id)
 local track=id
 if not track then
  local mid=case.source:find('/mid',1,true) or case.role=='road'
  track=case.stage*2-(mid and 1 or 0)+(case.stage>6 and 1 or 0)
  if case.lastword then track=23 elseif case.source:find('stg6/boss/main_spell06',1,true)then track=13 end
 end
 local t=catalog.music[track]
 if t then return t.file,{t.first,t.last}end
end
local function backdrop(e,resource)
 SetImageState('white','',Color(255,10,16,37))
 RenderRect('white',-192,192,-224,224)
 SetImageState('white','',Color(255,255,255,255))
 if catalog.media then
  -- 道中与顺序模式由原关卡启动背景任务。单独进头目时补上同一关的底图。
  if e.case.role~='road' then
   local stage=e.case.stage
   local suffix=(stage==1 or stage==3 or stage==5)and''or'0'
   local tex=resource(e,('img/stage/stage%02d/st%02dwl_lite%s.png'):format(stage,stage,suffix),1)
   local c=Color(255,255,255,255)
   RenderTexture(tex,'',{-192,224,.5,0,0,c},{192,224,.5,384,0,c},{192,-224,.5,384,448,c},{-192,-224,.5,0,448,c})
  end
  return
 end
 -- 以游戏时钟驱动星点，避免消耗关卡的随机数。
 for i=1,56 do
  local x,y=(i*713)%384-192,224-(i*157+e.ticks*(.15+i%3*.28))%448
  Render('star_small9',x,y,e.ticks*.25+i*45,.07+i%4*.025)
 end
end
local function draw(e,name,cmd,v)
 local a,b,c,d=v[1],v[2],v[3],v[4]
 local x,y=(a[1]+c[1])*.5,(a[2]+c[2])*.5
 local frame=1+math.floor(e.ticks/8)%4
 if name=='@player'then
  local craft=e.session.weapon
  if craft<2 then Render(pilots[craft+1][1]..'_player'..frame,x,y)
  else
   Render('star_big'..(craft==2 and 13 or 5),x,y,e.ticks*2,.9)
   Render('arrow_big16',x,y,90,.65)
  end
  return
 elseif name=='@boss'then
  Render('ball_light9',x,y,e.ticks,1.25)
  Render('enemy9_'..frame,x,y)
  return
 elseif name=='@enemy'then
  Render('enemy'..(1+(e.case.stage-1)%4)..'_'..frame,x,y)
  return
 end
 local sprite=name:sub(2)
 SetImageState(sprite,cmd.blend==1 and 'mul+add' or '',a[6])
 Render4V(sprite,a[1],a[2],.5,b[1],b[2],.5,c[1],c[2],.5,d[1],d[2],.5)
 SetImageState(sprite,'',Color(255,255,255,255))
end
local function overlay(e,layer)
 if layer~=2 then return end
 local s=e.lib.BRBSM_Read()[0]
 if s.maxhp>0 and s.hp>0 then
  SetImageState('white','',Color(216,105,213,253))
  RenderRect('white',-188,-188+376*math.min(1,s.hp/s.maxhp),218,221)
  SetImageState('white','',Color(255,255,255,255))
 end
 if not catalog.media and not e.session.project and s.down==0 then
  Render('ball_small16',s.x-192,224-s.y,0,.52)
 end
end
local Session=dofile('mod/GAME/original/ph3_session.lua')({
 name='sp',title='潮圣书',level=51,game=103,base='Resources/SP/',catalog=catalog,
 track=music,sx=true,draw=draw,backdrop=backdrop,overlay=overlay
})
local W={code='TH53',level=51,session=Session,rows={},cards={}}
TH53=W;_editor_class.TH53=W;GameContent.ports[51]=W
local machines={}
for i,pilot in ipairs(pilots)do
 machines[i]={id=pilot[1],name=pilot[2],art=pilot[1],weapon=i-1}
end
NativePlayers.register(51,'TH53@BossRush',machines,{spawn=Session.spawn,reset=function(s,v,spell)
 s.life,s.power,s.bombs=spell and 0 or 2,400,spell and 0 or 3
 v.lifeleft,v.power,v.bomb=s.life,s.power,s.bombs
end})
return dofile('mod/GAME/original/ph3_work.lua')(W,'潮圣书','sp')
