-- 从 native/ssg/bridge.h 生成；正式客户端延迟加载原生核心。
local ffi=require('ffi')
if not pcall(ffi.typeof,'BRSSG_STATE')then ffi.cdef[[









typedef struct { float x, y; uint32_t color; } BRSSG_VERTEX;
typedef struct {
    int kind, texture, layer, blend;
    float uv[4];
    BRSSG_VERTEX vertex[4];
    int clip[4];
} BRSSG_DRAW;
typedef struct {
    uint32_t frame, seed, stage_clock, boss_hp;
    int stage, ended, gameover, error, project_hit;
    int x, y, invincible, lives, bombs, power, rank, difficulty, music;
    int boss_count, enemies, bullets, lasers;
    int phase, boss_serial, enemy_texture;
    int64_t score;
    uint32_t graze;
    int phase_slots[4];
    uint64_t damage;
    int music_fade;
} BRSSG_STATE;
typedef struct { int index, boss, x, y, width, height, flags; uint32_t hp, command, generation; } BRSSG_ENEMY;
typedef struct { int kind, id, x, loop; } BRSSG_SOUND;
typedef struct {
    const void *ecl; size_t ecl_size;
    const void *scl; size_t scl_size;
    const void *map; size_t map_size;
    int stage, difficulty, weapon;
    uint32_t seed;
} BRSSG_REQUEST;
 int BRSSG_Begin(const BRSSG_REQUEST*);
 void BRSSG_Stop(void);
 int BRSSG_Next(const void*, size_t, const void*, size_t, const void*, size_t, int);
 void BRSSG_Step(int keys, int invincible);
 void BRSSG_StepTouch(int keys, int invincible, int dx, int dy);
 const BRSSG_STATE* BRSSG_State(void);
 const BRSSG_DRAW* BRSSG_Draw(int* count, int project);
 const BRSSG_ENEMY* BRSSG_Enemies(int* count);
 const BRSSG_SOUND* BRSSG_Sounds(int* count);
 void BRSSG_Project(int enabled, int x, int y, int protection);
 void BRSSG_Loadout(int weapon, int power, int lives, int bombs, int clear_shots);
 void BRSSG_Cancel(int x, int y, int radius);
typedef struct {int phase, id;int *x, *y;int old_x, old_y, radius, laser, spawn;} BRSSG_MOTION;
typedef void (*BRSSG_MOVE)(BRSSG_MOTION*);
 void BRSSG_SetMove(BRSSG_MOVE);
 void BRSSG_SetAffixes(int mask);
 void BRSSG_Hit(int index, uint32_t generation, int damage);
 uint64_t BRSSG_Checksum(void);
 uint64_t BRSSG_DrawChecksum(void);

]]end
local M={ffi=ffi}
-- ARM64下用单一请求指针跨越FFI，避免多参数热调用的栈传参差异。
function M.begin(lib,ecl,scl,map,stage,difficulty,weapon,seed)
 local q=ffi.new('BRSSG_REQUEST')
 q.ecl,q.ecl_size=ffi.cast('const void*',ecl),#ecl
 q.scl,q.scl_size=ffi.cast('const void*',scl),#scl
 q.map,q.map_size=ffi.cast('const void*',map),#map
 q.stage,q.difficulty,q.weapon,q.seed=stage,difficulty,weapon,seed
 local result=lib.BRSSG_Begin(q)
 assert(result==1 and lib.BRSSG_State()[0].seed==seed,'秋霜玉FFI请求或随机种子不一致')
 return result
end
jit.off(M.begin,true)
function M.library()
 if M.lib then return M.lib end
 local path=os.getenv('BOSSRUSH_SSG_LIBRARY')
 if path then M.lib=ffi.load(path)
 elseif ffi.os=='Windows'then
  -- Sub 直接导出核心，LuaJIT 从主程序解析 C 符号。
  M.lib=ffi.C
 elseif ffi.os=='Linux'and AndroidPlatform then M.lib=ffi.load('libbossrush_ssg.so')
 elseif ffi.os=='OSX'then M.lib=ffi.load('@executable_path/../Frameworks/libbossrush_ssg.dylib')
 else error('当前平台尚未构建秋霜玉原生核心')end
 assert(M.lib.BRSSG_Begin and M.lib.BRSSG_Draw and M.lib.BRSSG_SetMove,'秋霜玉原生接口不完整')
 return M.lib
end
return M
