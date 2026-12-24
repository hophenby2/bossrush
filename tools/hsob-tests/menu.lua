-- 在仓库根目录用 LuaJIT 验证菜单数据和回调。仅模拟 UI 容器，游戏内验收使用 headless.py。
local load=dofile
local installed=false
FileExist=function(f)return installed end
assert(not load('mod/sequence_catalog.lua').get('hsob_normal'))
assert(not load('mod/original_practice.lua').allowed(50))
installed=true
local active,machines
main_menu={}
New=function(cls,title,rows)assert(cls==main_menu)return {title=title,rows=rows}end
menu={FadeIn=function(o)active=o end,FadeOut=function(o)end}
scoredata={}
stage={group={New=function()return {}end,AddStage=function()return {}end}}
_editor_class={}
GameContent={ports={}}
SequenceResources={gameByLevel={}}
NativePlayers={register=function(level,stage,m)assert(level==50)machines=m end,machines=function(level)assert(level==50)return machines end}
player_list={{'灵梦','reimu_player',1}}
dofile=function(p)
 if p:match('ph3_session.lua')then return function()return{}end end
 if p:match('ph3_work.lua')then return function(w)return w end end
 if p:match('sequence_clock.lua')or p:match('sequence_media.lua')or p:match('card_ids.lua')then return{}end
 return load(p)
end
local w=load('mod/GAME/th52.lua')
local o=load('mod/original_sequence.lua')
local cases=load('Resources/HSOB/catalog.lua').cases
_sc_pr_table={[50]={}}
for i,case in ipairs(cases)do _sc_pr_table[50][i]={sc_group={{card={bsm_case=case}}}}end
for _,rank in ipairs({'easy','normal','hard','lunatic','extra','extra_easy'})do
 local route=assert(o.catalog.get('hsob_'..rank))
 local extra=rank:match('^extra')
 local expected=extra and 3 or 9
 assert(#o.machines(route)==(extra and 93 or 37))
 local picked={}
 local function pick(_,id)assert(not picked[id],id)picked[id]=true end
 w.selectMachine({},route,nil,pick)
 assert(#active.rows==6)
 for i=1,4 do
  active.rows[i][2]()
  assert(#active.rows==expected+1)
  for j=1,expected do
   active.rows[j][2]()
   if extra and j==3 then
    assert(#active.rows==8)
    for a=1,6 do
     active.rows[a][2]()
     assert(#active.rows==7)
     for b=a,6 do active.rows[b][2]()end
     active.rows[7][2]()
    end
    active.rows[8][2]()
   end
  end
  active.rows[#active.rows][2]()
 end
 active.rows[5][2]()
 for _,m in ipairs(o.machines(route))do assert(picked[m.id],m.id)end
 w.selectMachine({},nil,{50,extra and 279 or 1},pick)
 active.rows[1][2]()
 assert(#active.rows==expected+1)
 print(route.key,#o.machines(route))
end
