-- 从完整原关卡的原生执行轨迹导出入口，覆盖三种武器和双人战的两种击破顺序。
local A=dofile('mod/GAME/original/ssg/api.lua');local ffi=A.ffi;local lib=A.library();local count=ffi.new('int[1]')
local function read(i)local f=assert(io.open(string.format('Resources/SSG/data/%02d.bin',i),'rb'));local v=f:read('*a');f:close();return v end
local map_path='tools/ssg-tests/card_ids.lua';local probe=io.open(map_path,'rb');local id_map={};local maximum=500000
if probe then probe:close();id_map=dofile(map_path)end
for _,id in pairs(id_map)do maximum=math.max(maximum,id)end
local collected,seen={},{}
for rank=0,4 do for stage=1,rank==4 and 1 or 6 do
 local st=rank==4 and 131 or stage;local chapter=st==131 and 'EX' or tostring(stage)
 local a,b,c=read(st==131 and 24 or st-1),read(st==131 and 25 or st+5),read(st==131 and 26 or st+11)
 local max_serial=0
 for policy=0,1 do for weapon=0,2 do
  assert(A.begin(lib,a,b,c,st,rank==4 and 2 or rank,weapon,1)==1)
  local runs,current={},{};local s=lib.BRSSG_State()[0]
  local function track(slot,key,boss,phase,frame,vulnerable)
   local r=current[slot]
   if not r or r.key~=key then
    r={key=key,first=frame,last=frame,serial=tonumber(s.boss_serial),phase=phase,boss=boss,slot=slot,policy=policy,prefix_weapon=weapon,vulnerable=false}
    current[slot]=r;runs[#runs+1]=r
   end
   r.last=frame
   r.vulnerable=r.vulnerable or vulnerable
  end
  for frame=0,300000 do
   assert(s.error==0,'原脚本错误');if s.ended~=0 then break end
   local actors=lib.BRSSG_Enemies(count);local target
   for i=0,count[0]-1 do local e=actors[i]
    if e.boss~=0 then
     local slot=tonumber(e.index);local phase=tonumber(s.phase_slots[slot])
     local vulnerable=bit.band(e.flags,4)~=0
     track(slot,'boss:'..tonumber(s.boss_serial)..':'..phase,true,phase,frame,vulnerable)
     if vulnerable and(not target or policy==1)then target=e end
    end
   end
   if s.boss_count==0 then track(-1,'road:'..tonumber(s.boss_serial),false,0,frame)end
   local keys=16+64
   if target then if s.x<target.x-64 then keys=keys+8 elseif s.x>target.x+64 then keys=keys+4 end end
   lib.BRSSG_Step(keys,1);assert(frame<300000,'原生轨迹未完成')
  end
  max_serial=math.max(max_serial,tonumber(s.boss_serial))
  for _,r in ipairs(runs)do
   if r.boss and r.vulnerable or not r.boss and r.serial<tonumber(s.boss_serial)then
    local key=table.concat({rank,st,r.serial,r.boss and r.phase or 'road'},':')
    if not seen[key]then
     if not id_map[key]then maximum=maximum+1;id_map[key]=maximum end
     seen[key]=true;r.id=id_map[key];r.stage=st;r.rank=rank;r.chapter=chapter;r.role=r.boss and(r.serial<max_serial and 'midboss'or'boss')or'road'
     collected[#collected+1]=r
    end
   end
  end
  lib.BRSSG_Stop()
 end end
 print('已导出章节',rank,st,'累计入口',#collected)
end end
local output=assert(io.open(assert(arg[1]),'wb'));output:write('-- 原生完整关卡轨迹生成，三武器及双人战两种击破顺序共用来源入口。\nreturn {\n')
table.sort(collected,function(a,b)if a.rank~=b.rank then return a.rank<b.rank end;if a.stage~=b.stage then return a.stage<b.stage end;if a.serial~=b.serial then return a.serial<b.serial end;if a.first~=b.first then return a.first<b.first end;return a.id<b.id end)
local attacks={}
for _,r in ipairs(collected)do
 local group=table.concat({r.rank,r.stage,r.serial},':');attacks[group]=(attacks[group]or 0)+(r.boss and 1 or 0)
 local title=r.boss and string.format('头目%d · 第%d段攻击',r.serial,attacks[group])or string.format('道中%d',r.serial+1)
 output:write(string.format(' {id=%d,stage=%d,rank=%d,chapter=%q,role=%q,kind=%q,title=%q,serial=%d,phase=%d,slot=%d,policy=%d,prefix_weapon=%d,first=%d,last=%d,source=%q},\n',r.id,r.stage,r.rank,r.chapter,r.role,r.boss and'nonspell'or'road',title,r.serial,r.phase,r.slot,r.policy,r.prefix_weapon,r.first,r.last,string.format('ENEMY.DAT:%d/ECL:0x%X',r.stage==131 and 24 or r.stage-1,r.phase)))
end
output:write('}\n');output:close()
local map=assert(io.open(map_path,'wb'));map:write('-- 来源边界与历史槽位的固定映射；新增入口追加编号，不重排既有成绩。\nreturn {\n')
local keys={};for k in pairs(id_map)do keys[#keys+1]=k end;table.sort(keys)
for _,k in ipairs(keys)do map:write(string.format(' [%q]=%d,\n',k,id_map[k]))end;map:write('}\n');map:close()
print('合计',#collected)
