-- 与秋霜玉共用各平台原生模块，Windows 由主程序导出。
local ffi=require('ffi')
local declarations=[[
typedef struct {
    int phases, music, tick, done, hit, shots, timer, graze, lives, bombs, deaths, boss, enemies, bullets, sounds, down;
    double x,y,hp,maxhp,score,fast,slow;
} BRBSM_State;
typedef struct {int id,boss; double x,y,r,hp;} BRBSM_Enemy;
typedef struct {float x,y,u,v; unsigned int color;} BRBSM_Vertex;
typedef struct {const char* texture;int layer,blend,bullet;BRBSM_Vertex vertices[4];} BRBSM_Draw;

const char* BRBSM_Open(const char* bytes,int length);
const char* BRBSM_Start(const char* path,int rank,int craft,int nativePlayer,unsigned int seed,int lives,int bombs,int sequence);
const char* BRBSM_Step(int keys,int safe,int position,double x,double y);
const BRBSM_State* BRBSM_Read(void);
const BRBSM_Enemy* BRBSM_Targets(int* count);
const BRBSM_Draw* BRBSM_Render(int* count);
const char* BRBSM_Sound(int index);
void BRBSM_Hit(int id,double damage);
void BRBSM_Cancel(double x,double y,double radius);
typedef void (*BRBSM_Move)(int,int,double*,double*,double,double,double,int);
void BRBSM_Modifier(BRBSM_Move callback);
void BRBSM_Stop(void);
]]
if not pcall(ffi.typeof,'BRBSM_State')then
 ffi.cdef(declarations)
 ffi.cdef('int BRSP_Power(int initial); void BRSP_SoundMix(int index,float* gain,float* pan);')
 for declaration in declarations:gmatch('[^\n]+')do
  if declaration:match('BRBSM_%w+%(') then ffi.cdef((declaration:gsub('BRBSM_(%w+)%(','BRSP_%1('))) end
 end
end
local A={ffi=ffi}
function A.library()
 if A.lib then return A.lib end
 if ffi.os=='Windows'then A.lib=ffi.C
 else A.lib=dofile('mod/GAME/original/ssg/api.lua').library()end
 assert(A.lib.BRBSM_Start and A.lib.BRBSM_Render and A.lib.BRBSM_Modifier,'魔宝城原生接口不完整')
 return A.lib
end
function A.sxLibrary()
 local lib=A.library()
 return setmetatable({},{__index=function(t,name)
  local value=lib[(name:gsub('^BRBSM_','BRSP_'))]
  t[name]=value
  return value
 end})
end
return A
