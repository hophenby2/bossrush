-- 与没有插入项目回调的固定上游核心对照：原作三武器、两种双人击破顺序、全难度。
local F=dofile('mod/GAME/original/ssg/practice.lua');local A=F.api;local ffi=A.ffi
local lib=A.library();local oracle=ffi.load(assert(arg[1]));assert(ffi.cast('void*',lib.BRSSG_State)~=ffi.cast('void*',oracle.BRSSG_State),'对照误用了同一个库')
local function read(i)local f=assert(io.open(string.format('Resources/SSG/data/%02d.bin',i),'rb'));local v=f:read('*a');f:close();return v end
local frames,samples,draws,routes=0,0,0,{}
local fields={'frame','seed','stage_clock','boss_hp','stage','ended','gameover','error','x','y','invincible','lives','bombs','power','rank','difficulty','boss_count','enemies','bullets','lasers','phase','boss_serial','enemy_texture','score','graze'}
for rank=0,4 do for stage=1,rank==4 and 1 or 6 do for weapon=0,2 do for policy=0,1 do
 local st=rank==4 and 131 or stage
 local a,b,c=read(st==131 and 24 or st-1),read(st==131 and 25 or st+5),read(st==131 and 26 or st+11)
 for _,core in ipairs({lib,oracle})do assert(A.begin(core,a,b,c,st,rank==4 and 2 or rank,weapon,1)==1)end
 local s,t=lib.BRSSG_State()[0],oracle.BRSSG_State()[0]
 local ticks=0
 while s.ended==0 do
  local keys=F.keys(lib,policy);lib.BRSSG_Step(keys,1);oracle.BRSSG_Step(keys,1)
  ticks=ticks+1;frames=frames+1
  for _,key in ipairs(fields)do assert(s[key]==t[key],string.format('标量差异 %d/%d/%d/%d frame=%d %s %s/%s',rank,st,weapon,policy,ticks,key,tostring(s[key]),tostring(t[key])))end
  if ticks%60==0 then assert(lib.BRSSG_Checksum()==oracle.BRSSG_Checksum(),'原对象池字节/轨迹差异：'..rank..'/'..st..'/'..weapon..'/'..policy..'/'..ticks);samples=samples+1 end
  if ticks%180==0 then assert(lib.BRSSG_DrawChecksum()==oracle.BRSSG_DrawChecksum(),'原绘制命令差异：'..rank..'/'..st..'/'..ticks);draws=draws+1 end
  assert(ticks<300000,'原作对照未通关')
 end
 routes[#routes+1]=string.format('{"rank":%d,"stage":%d,"weapon":%d,"policy":%d,"frames":%d}',rank,st,weapon,policy,ticks)
 lib.BRSSG_Stop();oracle.BRSSG_Stop()
end end;print('源码对照章节',rank,stage,'累计帧',frames);io.stdout:flush()end end
local out=assert(io.open(assert(arg[2]),'wb'));out:write(string.format('{"passed":true,"frames":%d,"pool_samples":%d,"draw_samples":%d,"routes":[%s]}\n',frames,samples,draws,table.concat(routes,',')));out:close()
print('上游核心对照通过',frames,samples,draws)
