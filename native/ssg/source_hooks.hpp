#pragma once
#include "ssg/Tama.h"
#include "ssg/Laser.h"
#include "ssg/Enemy.h"
void BRSSG_EnemySpawn(const ENEMY_DATA*);
void BRSSG_DamageApplied(const ENEMY_DATA*,int);
bool BRSSG_ActorDamage(int,int);
void BRSSG_TamaBefore(TAMA_DATA*,int);
void BRSSG_TamaSpawn(const TAMA_DATA*);
void BRSSG_TamaAfter(TAMA_DATA*,int,int,int);
void BRSSG_LaserBefore(LASER_DATA*,int);
void BRSSG_LaserAfter(LASER_DATA*,int,int,int);
void BRSSG_MoveEntity(int,int*,int*,int,int,int,int,int);
bool BRSSG_DrawTama(int,const TAMA_DATA&);
