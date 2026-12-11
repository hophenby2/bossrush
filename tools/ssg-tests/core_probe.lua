-- 独立核心的原始输入轨迹；生成练习边界前先验证七章可实际完成。
local ffi=require('ffi')
local function read(p)local f=assert(io.open(p,'rb'));local b=f:read('*a');f:close();return b end
local header=read('native/ssg/bridge.h'):gsub('#ifdef __cplusplus.-#endif',''):gsub('#[^\n]*',''):gsub('BRSSG_API','')
ffi.cdef(header)
local A=dofile('mod/GAME/original/ssg/api.lua');local lib=ffi.load(assert(arg[1]));local n=ffi.new('int[1]')
for _,stage in ipairs({1,2,3,4,5,6,131})do
 local e,s,m=stage==131 and 24 or stage-1,stage==131 and 25 or stage+5,stage==131 and 26 or stage+11
 local function data(i)return read(string.format('Resources/SSG/data/%02d.bin',i))end
 local a,b,c=data(e),data(s),data(m)
 assert(A.begin(lib,a,b,c,stage,stage==131 and 2 or 3,0,1)==1)
 local previous='';local maxbullets,draws=0,0
 for tick=1,300000 do
  local state=lib.BRSSG_State()[0];assert(state.error==0,'脚本错误：'..tonumber(state.error))
  if state.ended~=0 then print('END',stage,tonumber(state.frame),maxbullets,draws);break end
  local actors=lib.BRSSG_Enemies(n);local target
  for i=0,n[0]-1 do if actors[i].boss~=0 and bit.band(actors[i].flags,4)~=0 then target=actors[i];break end end
  local keys=16+64
  if target then if state.x<target.x-64 then keys=keys+8 elseif state.x>target.x+64 then keys=keys+4 end end
  lib.BRSSG_Step(keys,1)
  local signature=tonumber(state.boss_serial)..':'..tonumber(state.phase)
  if signature~=previous then print('PHASE',stage,tonumber(state.frame),signature,tonumber(state.boss_hp));previous=signature end
  maxbullets=math.max(maxbullets,tonumber(state.bullets))
  if tick%180==0 then lib.BRSSG_Draw(n,0);draws=draws+n[0] end
  assert(tick<300000,'未通关：'..stage)
 end
 lib.BRSSG_Stop()
end
