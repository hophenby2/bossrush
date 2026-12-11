local A=dofile('mod/GAME/original/ssg/api.lua')
local F={cases=dofile('mod/GAME/original/ssg/catalogue.lua'),by_id={},roads={}}
local count=A.ffi.new('int[1]')
for _,row in ipairs(F.cases)do
 F.by_id[row.id]=row
 if row.role=='road'and row.serial==0 then F.roads[row.rank..':'..row.stage]=row end
end
function F.target(lib,policy,slot)
 local rows=lib.BRSSG_Enemies(count)
 local target
 for i=0,count[0]-1 do local e=rows[i];if e.boss~=0 and bit.band(e.flags,4)~=0 and(slot==nil or e.index==slot)then
  target=e;if policy~=1 then break end
 end end
 return target
end
function F.matches(lib,row)
 local s=lib.BRSSG_State()[0];if s.ended~=0 or s.error~=0 then return false end
 if s.boss_serial~=row.serial then return false end
 if row.role=='road'then return s.boss_count==0 end
 local slot=row.slot or 0
 if s.phase_slots[slot]~=row.phase then return false end
 local rows=lib.BRSSG_Enemies(count)
 for i=0,count[0]-1 do if rows[i].boss~=0 and rows[i].index==slot then return true end end
 return false
end
function F.keys(lib,policy)
 local s=lib.BRSSG_State()[0];local t=F.target(lib,policy);local keys=16+64
 if t then if s.x<t.x-64 then keys=keys+8 elseif s.x>t.x+64 then keys=keys+4 end end
 return keys
end
function F.prepare(lib,row)
 local ticks=0
 while not F.matches(lib,row)do
  local s=lib.BRSSG_State()[0]
  assert(s.error==0 and s.ended==0 and ticks<300000,'秋霜玉未到达原脚本入口：'..row.id)
  lib.BRSSG_Step(F.keys(lib,row.policy),1);ticks=ticks+1
 end
 return ticks
end
function F.finished(lib,row)
 local s=lib.BRSSG_State()[0]
 if s.ended~=0 then return true,'clear' end
 if s.gameover~=0 then return false end
 if row.role=='road'then return s.boss_serial~=row.serial or F.target(lib)~=nil,'script_boundary'end
 if s.boss_serial~=row.serial or s.phase_slots[row.slot or 0]~=row.phase then return true,'script_boundary'end
 local rows=lib.BRSSG_Enemies(count)
 for i=0,count[0]-1 do if rows[i].boss~=0 and rows[i].index==(row.slot or 0)then return false end end
 return true,'script_boundary'
end
F.api=A
return F
