#pragma once
#ifdef _WIN32
#define BSM_PUBLIC extern "C" __declspec(dllexport)
#else
#define BSM_PUBLIC extern "C" __attribute__((visibility("default")))
#endif

typedef struct {
    int phases, music, tick, done, hit, shots, timer, graze, lives, bombs, deaths, boss, enemies, bullets, sounds, down;
    double x,y,hp,maxhp,score,fast,slow;
} BRBSM_State;
typedef struct {int id,boss; double x,y,r,hp;} BRBSM_Enemy;
typedef struct {float x,y,u,v; unsigned int color;} BRBSM_Vertex;
typedef struct {const char* texture;int layer,blend,bullet;BRBSM_Vertex vertices[4];} BRBSM_Draw;

BSM_PUBLIC const char* BRBSM_Open(const char* bytes,int length);
BSM_PUBLIC const char* BRBSM_Start(const char* path,int rank,int craft,int nativePlayer,unsigned int seed,int lives,int bombs,int sequence);
BSM_PUBLIC const char* BRBSM_Step(int keys,int safe,int position,double x,double y);
BSM_PUBLIC const BRBSM_State* BRBSM_Read(void);
BSM_PUBLIC const BRBSM_Enemy* BRBSM_Targets(int* count);
BSM_PUBLIC const BRBSM_Draw* BRBSM_Render(int* count);
BSM_PUBLIC const char* BRBSM_Sound(int index);
BSM_PUBLIC void BRBSM_Hit(int id,double damage);
BSM_PUBLIC void BRBSM_Cancel(double x,double y,double radius);
typedef void (*BRBSM_Move)(int,int,double*,double*,double,double,double,int);
BSM_PUBLIC void BRBSM_Modifier(BRBSM_Move callback);
BSM_PUBLIC void BRBSM_Stop(void);

#ifndef BR_PH3SX
BSM_PUBLIC const char* BRSP_Open(const char* bytes,int length);
BSM_PUBLIC const char* BRSP_Start(const char* path,int rank,int craft,int nativePlayer,unsigned int seed,int lives,int bombs,int sequence);
BSM_PUBLIC const char* BRSP_Step(int keys,int safe,int position,double x,double y);
BSM_PUBLIC const BRBSM_State* BRSP_Read(void);
BSM_PUBLIC const BRBSM_Enemy* BRSP_Targets(int* count);
BSM_PUBLIC const BRBSM_Draw* BRSP_Render(int* count);
BSM_PUBLIC const char* BRSP_Sound(int index);
BSM_PUBLIC void BRSP_Hit(int id,double damage);
BSM_PUBLIC void BRSP_Cancel(double x,double y,double radius);
BSM_PUBLIC void BRSP_Modifier(BRBSM_Move callback);
BSM_PUBLIC void BRSP_Stop(void);
BSM_PUBLIC int BRSP_Power(int initial);
BSM_PUBLIC void BRSP_SoundMix(int index,float* gain,float* pan);
#endif
