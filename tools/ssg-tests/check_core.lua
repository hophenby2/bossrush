-- 全入口可达性、三武器原始击破、原计时出口及无计时观察；不直接写敌机HP。
local F=dofile('mod/GAME/original/ssg/practice.lua');local A=F.api;local lib=A.library()
local function read(i)local f=assert(io.open(string.format('Resources/SSG/data/%02d.bin',i),'rb'));local v=f:read('*a');f:close();return v end
local records,metrics={},{}
for index,row in ipairs(F.cases)do for weapon=0,2 do for _,mode in ipairs({'defeat','timeout'})do
 local st=row.stage;local a,b,c=read(st==131 and 24 or st-1),read(st==131 and 25 or st+5),read(st==131 and 26 or st+11)
 assert(A.begin(lib,a,b,c,st,row.rank==4 and 2 or row.rank,row.prefix_weapon,1)==1)
 local preroll=F.prepare(lib,row);assert(F.matches(lib,row),'来源入口不匹配')
 lib.BRSSG_Loadout(weapon,255,8,2,1)
 local s=lib.BRSSG_State()[0];local ticks,active,damage=0,0,tonumber(s.damage)
 local delayed=false
 while not F.finished(lib,row)do
  local target=F.target(lib,0,row.slot>=0 and row.slot or nil)
  local shoot=mode=='defeat'or ticks>=6000
  local keys=64+(shoot and 16 or 0)
  if target then
   if shoot and bit.band(target.flags,4)~=0 then active=active+1 end
   if s.x<target.x-64 then keys=keys+8 elseif s.x>target.x+64 then keys=keys+4 end
  end
  lib.BRSSG_Step(keys,1);ticks=ticks+1
  assert(s.error==0 and s.gameover==0 and ticks<120000,'原作流程没有正常完成：'..row.id..'/'..weapon..'/'..mode)
  if mode=='timeout'and ticks>=6000 then delayed=true end
 end
 local dealt=tonumber(s.damage)-damage
 records[#records+1]=string.format('{"id":%d,"weapon":%d,"mode":%q,"preroll":%d,"ticks":%d,"active":%d,"damage":%.0f,"observed_no_timeout":%s}',row.id,weapon,mode,preroll,ticks,active,dealt,tostring(delayed))
 if mode=='defeat'and row.rank>=3 and row.role~='road'and active>=60 and dealt>0 then metrics[#metrics+1]=dealt/active*62.5 end
 lib.BRSSG_Stop()
end end
 if index%20==0 then print('核心已验证入口',index,'/',#F.cases);io.stdout:flush()end
end
table.sort(metrics);local median=metrics[math.floor((#metrics+1)/2)];assert(median and median>0)
local out=assert(io.open(assert(arg[1]),'wb'));out:write('{"cases":'..#F.cases..',"flows":'..#records..',"native_median_dps":'..median..',"damage_unit":'..(median/115.5)..',"records":['..table.concat(records,',')..']}\n');out:close()
local hp=assert(io.open('mod/GAME/original/ssg/hp.lua','wb'));hp:write(string.format('-- check_core.lua生成：Lunatic/Extra可受伤活动帧、三武器满火力低速实际命中。\nreturn {unit=%.17g,native_dps=%.17g,project_dps=115.5,samples=%d}\n',median/115.5,median,#metrics));hp:close()
print('完成',#records,'条原生核心流程，原作低速中位DPS',median)
