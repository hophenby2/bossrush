-- Independent of the host renderer. Exercise ABI layout, object dispatch and lifetime.
local A=dofile('mod/GAME/original/bsm/api.lua')
local sp=os.getenv('BOSSRUSH_SP_TEST')=='1'
local lib,ffi=sp and A.sxLibrary() or A.library(),A.ffi
local hsob=os.getenv('BOSSRUSH_HSOB_TEST')=='1'
local f=assert(io.open(sp and 'Resources/SP/script.bin' or hsob and 'Resources/HSOB/script.bin' or 'Resources/BSM/script.bin','rb'))
local bytes=f:read('*a');f:close()
local function check(err)if err~=nil then error(ffi.string(err))end end
check(lib.BRBSM_Open(bytes,#bytes))
local counts=ffi.new('int[1]')
local moves=0
local cb=ffi.cast('BRBSM_Move',function(phase,id,x,y,oldx,oldy,radius,laser)
 if phase==1 then moves=moves+1 end
end)
local function run(path,craft,sequence,keys,stage)
 local prefix=sp and 'stg/stg' or 'stg/stage'
 local rank=sp and (stage or 1)>6 and stage-3 or hsob and stage==7 and 4 or 3
 check(lib.BRBSM_Start(prefix..(stage or 1)..'/'..path,rank,craft,1,1,8,2,sequence))
 lib.BRBSM_Modifier(cb)
 local s=lib.BRBSM_Read()[0]
 local drawn,objects=0,0
 while s.done==0 do
  assert(s.tick<120000,path)
  check(lib.BRBSM_Step(keys,1,0,0,0))
  if s.tick%120==0 then
   local rows=lib.BRBSM_Render(counts)
   for i=0,counts[0]-1 do
    local row=rows[i]
    assert(#ffi.string(row.texture)>0 and row.layer>=0 and row.layer<=2)
    drawn=drawn+1
   end
   lib.BRBSM_Targets(counts);objects=objects+counts[0]
  end
 end
 assert(drawn>0 and objects>0 and s.shots>0 and s.tick>0,path)
 if sequence==1 then assert(s.phases>=6)end
 print(path,craft,s.tick,s.shots,s.phases,drawn)
 lib.BRBSM_Modifier(nil);lib.BRBSM_Stop()
end
jit.off(run,true)
if arg and arg[1]then
 local stage=assert(tonumber(arg[1]))
 run((sp and 'stage0' or 'road0')..stage..'.dnh',(hsob or sp) and (stage-1)%4 or stage-1,1,48,stage)
 cb:free();assert(moves>0)
 print('ph3 moves',moves)
 return
end
if sp then
 run('stage01.dnh',0,0,0)
 run('boss/main_non01.dnh',1,0,0)
 run('boss/main_spell01.dnh',2,0,48)
 run('stage01.dnh',3,1,48)
else
run('road01.dnh',0,0,0)
run(hsob and 'boss/01a_attack01.dnh' or 'boss/01a_attack01b.dnh',1,0,0)
run('boss/01b_spell01.dnh',2,0,48)
run('road01.dnh',hsob and 3 or 4,1,48)
end
cb:free();assert(moves>0)
print('ph3 moves',moves)
