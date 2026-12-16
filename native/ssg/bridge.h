#pragma once
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
#if defined(_WIN32)
#define BRSSG_API __declspec(dllexport)
#else
#define BRSSG_API __attribute__((visibility("default")))
#endif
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
BRSSG_API int BRSSG_Begin(const BRSSG_REQUEST*);
BRSSG_API void BRSSG_Stop(void);
BRSSG_API int BRSSG_Next(const void*, size_t, const void*, size_t, const void*, size_t, int);
BRSSG_API void BRSSG_Step(int keys, int invincible);
BRSSG_API void BRSSG_StepTouch(int keys, int invincible, int dx, int dy);
BRSSG_API const BRSSG_STATE* BRSSG_State(void);
BRSSG_API const BRSSG_DRAW* BRSSG_Draw(int* count, int project);
BRSSG_API const BRSSG_ENEMY* BRSSG_Enemies(int* count);
BRSSG_API const BRSSG_SOUND* BRSSG_Sounds(int* count);
BRSSG_API void BRSSG_Project(int enabled, int x, int y, int protection);
BRSSG_API void BRSSG_Loadout(int weapon, int power, int lives, int bombs, int clear_shots);
BRSSG_API void BRSSG_Cancel(int x, int y, int radius);
typedef struct {int phase, id;int *x, *y;int old_x, old_y, radius, laser, spawn;} BRSSG_MOTION;
typedef void (*BRSSG_MOVE)(BRSSG_MOTION*);
BRSSG_API void BRSSG_SetMove(BRSSG_MOVE);
BRSSG_API void BRSSG_SetAffixes(int mask);
BRSSG_API void BRSSG_Hit(int index, uint32_t generation, int damage);
BRSSG_API uint64_t BRSSG_Checksum(void);
BRSSG_API uint64_t BRSSG_DrawChecksum(void);
#ifdef __cplusplus
}
#endif
