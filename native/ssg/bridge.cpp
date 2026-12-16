#include "std.hpp"
#include <unordered_set>
#include "bridge.h"
#include "ssg/internal/SSG.hpp"
#include "ssg/ECL.h"
#include "ssg/Gian.h"
#include "ssg/SCL.h"
#include "GameDraw.h"
#include "SCROLL.H"
#include "EFFECT.H"
#include "BossHPG.h"
#include "ECLFront.h"
#include "HUD.H"
#include "source_hooks.hpp"
#include "hatoyama/engine/graphics_backend.h"
#include "hatoyama/logic/endian.h"

C_SSG SSG;
extern std::vector<BRSSG_DRAW> BRSSG_Draws;
extern int BRSSG_Layer, BRSSG_EnemyTexture;
static BRSSG_STATE state;
static bool running=false, project=false;
static bool project_bomb=false;
static const uint8_t* ecl_base=nullptr;
static std::array<uint32_t,BOSS_MAX> branch_limits;
static std::array<uint32_t,BOSS_MAX+ENEMY_MAX> generations;
static std::vector<BRSSG_ENEMY> enemies;
static std::vector<BRSSG_SOUND> sounds;
struct PROJECT_HIT {int index,damage;uint32_t generation;bool bomb;};
static std::vector<PROJECT_HIT> project_hits;
static std::unordered_set<const TAMA_DATA*> tama_spawned;
void DebugOut(std::u8string_view s) { std::fwrite(s.data(),1,s.size(),stderr);std::fputc('\n',stderr); }
void MTitleRender(WINDOW_POINT p,const PIXEL_LTWH& src) {
    BRSSG_DRAW c={};c.kind=4;c.layer=4;c.texture=state.music;
    c.vertex[0]={float(p.x),float(p.y),0xffffffff};
    c.uv[0]=src.left;c.uv[1]=src.top;c.uv[2]=src.w;c.uv[3]=src.h;
    BRSSG_Draws.push_back(c);
}
static BUFFER_OWNED copy_buffer(const void* p,size_t n) {
    BUFFER_OWNED b(n, BUFFER_HEAP_LOGIC);
    if(n) std::memcpy(b.get(),p,n);
    return b;
}
static BRSSG_MOVE move_callback=nullptr;
static int affix_mask=0;
void BRSSG_EnemySpawn(const ENEMY_DATA* e) {
    int i=0;for(const auto& b:SSG.Boss.Data()){if(&b.Edat==e){++generations[i];return;}++i;}
    for(const auto& actor:SSG.Enemy.Data()){if(&actor==e){++generations[i];return;}++i;}
}
void BRSSG_DamageApplied(const ENEMY_DATA* e,int damage) {
    for(const auto& b:SSG.Boss.Data())if(&b.Edat==e){if(damage>0)state.damage+=std::min(e->hp,uint32_t(damage));return;}
}
void BRSSG_SetMove(BRSSG_MOVE f) {move_callback=f;}
void BRSSG_SetAffixes(int mask) {affix_mask=mask;}
void BRSSG_MoveEntity(int id,int* x,int* y,int ox,int oy,int radius,int laser,int spawn) {
    if(move_callback) {BRSSG_MOTION m={1,id,x,y,ox,oy,radius,laser,spawn};move_callback(&m);}
}
void BRSSG_TamaBefore(TAMA_DATA* t,int id) {
    const bool spawn=tama_spawned.erase(t)>0||t->count==0;
    if(move_callback) {BRSSG_MOTION m={0,id,&t->x,&t->y,t->x,t->y,2,0,spawn};move_callback(&m);}
}
void BRSSG_TamaSpawn(const TAMA_DATA* t) {tama_spawned.insert(t);}
void BRSSG_TamaAfter(TAMA_DATA* t,int id,int x,int y) {BRSSG_MoveEntity(id,&t->x,&t->y,x,y,2,0,0);}
static void translate_laser(LASER_DATA* l,int x,int y) {
    const int dx=(l->x>>6)-(x>>6),dy=(l->y>>6)-(y>>6);
    for(auto& p:l->p) {p.x+=dx;p.y+=dy;}
}
void BRSSG_LaserBefore(LASER_DATA* l,int id) {
    const int x=l->x,y=l->y;
    if(move_callback) {BRSSG_MOTION m={0,10000+id,&l->x,&l->y,x,y,4,1,l->count==0};move_callback(&m);}
    translate_laser(l,x,y);
}
void BRSSG_LaserAfter(LASER_DATA* l,int id,int ox,int oy) {
    const int x=l->x,y=l->y;
    BRSSG_MoveEntity(10000+id,&l->x,&l->y,ox,oy,4,1,0);translate_laser(l,x,y);
}
bool BRSSG_DrawTama(int,const TAMA_DATA& t) {
    BRSSG_Layer=t.effect==TE_NONE?3:2;
    if(!(affix_mask&1)||t.effect!=TE_NONE) return false;
    BRSSG_DRAW c={};c.kind=3;c.layer=3;c.vertex[0]={float(t.x)/64,float(t.y)/64,0xffffffff};
    BRSSG_Draws.push_back(c);return true;
}
void Snd_SEPlay(uint8_t id,int x,bool loop) { sounds.push_back({0,id,x,loop}); }
void Snd_SEStop(uint8_t id) { sounds.push_back({1,id,0,0}); }
bool BRSSG_ProjectDead() {
    if(!project) return false;
    ++state.project_hit;
    return true;
}
static void frontend(const uint8_t* cmd,bool8_t error,HOOKS*) {
    if(error) { state.error=cmd[0]+1; return; }
    if(cmd[0]==SCL_BOSS) { ++state.boss_serial; BossHPG_Open(SSG.Boss.GetHPSum()); }
    else if(cmd[0]==SCL_SSP) ScrollSpeed(I16LEAt(cmd+1));
    else if(cmd[0]==SCL_MUSIC) { state.music=cmd[1];state.music_fade=0;sounds.push_back({2,cmd[1],0,0}); }
    else if(cmd[0]==SCL_EFC) {
        switch(cmd[1]) {
        case SEFC_WARN: Snd_SEPlay(8,GX_MID,true); WarningEffectSet(); break;
        case SEFC_WARNSTOP: Snd_SEStop(8); break;
        case SEFC_MUSICFADE: state.music_fade=120;sounds.push_back({3,120,0,0}); break;
        case SEFC_STG2BOSS: ScrollCommand(SCMD_STG2BOSS); break;
        case SEFC_RASTERON: ScrollCommand(SCMD_RASTER_ON); break;
        case SEFC_RASTEROFF: ScrollCommand(SCMD_RASTER_OFF); break;
        case SEFC_STG3BOSS: ScrollCommand(SCMD_STG3BOSS); break;
        case SEFC_STG3RESET: ScrollCommand(SCMD_STG3RESET); break;
        case SEFC_CFADEIN: ScreenEffectSet(SCNEFC_CFADEIN); break;
        case SEFC_CFADEOUT: ScreenEffectSet(SCNEFC_CFADEOUT); break;
        case SEFC_WHITEIN: ScreenEffectSet(SCNEFC_WHITEIN); break;
        case SEFC_WHITEOUT: ScreenEffectSet(SCNEFC_WHITEOUT); break;
        case SEFC_STG6CUBE: ScrollCommand(SCMD_STG6CUBE); break;
        case SEFC_STG6RNDECL: ScrollCommand(SCMD_STG6RNDECL); break;
        case SEFC_STG4ROCK: ScrollCommand(SCMD_STG4ROCK); break;
        case SEFC_STG6RASTER: ScrollCommand(SCMD_STG6RASTER); break;
        case SEFC_LOADEX01: BRSSG_EnemyTexture=29; break;
        case SEFC_LOADEX02: BRSSG_EnemyTexture=30; break;
        }
    }
}
static void refresh() {
    const auto& v=SSG.Viv;
    state.seed=SSG.RNG.seed; state.stage_clock=SSG.Stage.SCLCount();
    state.boss_hp=SSG.Boss.GetHPSum(); state.boss_count=SSG.Boss.NumAlive();
    state.x=v.x;state.y=v.y;state.invincible=v.muteki;state.lives=v.left;
    state.bombs=v.bomb;state.power=v.exp;state.score=v.score;state.graze=v.evade_sum;
    state.rank=SSG.PlayRank.Rank();state.difficulty=SSG.PlayRank.LevelRanked();
    state.gameover=v.GameOverTimer;state.enemies=SSG.Enemy.NumAlive();
    state.bullets=SSG.Tama.Inds1().size()+SSG.Tama.Inds2().size();
    state.lasers=SSG.Laser.Inds().size();state.enemy_texture=BRSSG_EnemyTexture;
}
int BRSSG_Begin(const BRSSG_REQUEST* request) {
    if(!request)return 0;
    const auto& q=*request;const auto ecl=q.ecl,scl=q.scl,map=q.map;
    const auto en=q.ecl_size,sn=q.scl_size,mn=q.map_size;
    const int stage=q.stage,difficulty=q.difficulty,weapon=q.weapon;const auto seed=q.seed;
    BRSSG_Stop();
    if(!ecl||!scl||!map||en<4||sn<1||mn<16||difficulty<0||difficulty>3||weapon<0||weapon>2) return 0;
    SSG.~C_SSG();std::memset(&SSG,0,sizeof(SSG));new(&SSG)C_SSG();state={};state.stage=stage;state.music=-1;branch_limits.fill(UINT32_MAX);generations.fill(0);
    const ROUND_PARAMS round={seed,uint8_t(difficulty),2,2,INPF_Z_MSKIP_ENABLE, uint8_t(weapon),0,false};
    SSG.RoundInit(round,stage);
    auto ecl_buffer=copy_buffer(ecl,en);ecl_base=ecl_buffer.get();
    if(!SSG.StageLoadFromBuffers(std::move(ecl_buffer),copy_buffer(scl,sn),stage)) return 0;
    ScrollInfo.DataHead=copy_buffer(map,mn);ScrollInit();
    CEffectInit();ObjectLockOnInit();ScreenEffectInit();ScreenEffectSet(SCNEFC_CFADEIN);WarningEffectInit();BossHPG_Init();
    SSG.Hooks.SCL_Op=frontend;
    SSG.Hooks.Stage_Clear=[](HOOKS*){state.ended=1;};
    SSG.Hooks.Snd_SEPlay=[](uint8_t id,int x,bool8_t loop,HOOKS*){Snd_SEPlay(id,x,loop);};
    SSG.Hooks.Snd_SEStop=[](uint8_t id,HOOKS*){Snd_SEStop(id);};
    SSG.Hooks.Boss_Defeat=[](const BOSS_DATA*,HOOKS*){ScrollCommand(SCMD_QUAKE);};
    SSG.Hooks.Boss_HPSumAtStart=[](uint32_t hp,HOOKS*){BossHPG_Move(hp);};
    SSG.Hooks.ECL_Op=[](const uint8_t* c,const ENEMY_DATA* e,bool8_t error,HOOKS*){
        if(error) state.error=256+c[0]+1;
        ECL_Frontend(c,e,error,&SSG.Hooks);
        int index=0;for(const auto& b:SSG.Boss.Data()) {
            if(&b.Edat==e) {
                if((c[0]==ECL_SETUP && e->hp>0) || (c[0]==ECL_STI && c[5]==ECLVECT_HP) || (c[0]==ECL_CLI && c[1]==ECLVECT_HP)) {
                    state.phase=state.phase_slots[index]=int(c-ecl_base);branch_limits[index]=UINT32_MAX;
                }
                if(c[0]==ECL_JHPS || c[0]==ECL_JHPL) {
                    const uint32_t hp=U32LEAt(c+5);
                    if((c[0]==ECL_JHPS?e->hp<hp:e->hp<=hp)&&hp<branch_limits[index]) {state.phase=state.phase_slots[index]=int(c-ecl_base);branch_limits[index]=hp;}
                }
            }
            ++index;
        }
    };
    SSG.Hooks.ecl_hook_flag[ECL_SETUP]=true;
    SSG.Hooks.ecl_hook_flag[ECL_STI]=true;
    SSG.Hooks.ecl_hook_flag[ECL_CLI]=true;
    SSG.Hooks.ecl_hook_flag[ECL_BOSSSET]=true;
    SSG.Hooks.ecl_hook_flag[ECL_CEFC]=true;
    SSG.Hooks.ecl_hook_flag[ECL_STG3EFC]=true;
    SSG.Hooks.ecl_hook_flag[ECL_JHPL]=true;
    SSG.Hooks.ecl_hook_flag[ECL_JHPS]=true;
    BRSSG_EnemyTexture=stage==STAGE_EXTRA?28:stage;
    project=false;running=true;sounds.clear();refresh();return 1;
}
void BRSSG_Stop() {
    running=false;project=false;project_bomb=false;project_hits.clear();tama_spawned.clear();move_callback=nullptr;affix_mask=0;sounds.clear();BRSSG_Draws.clear();enemies.clear();
    ScrollInfo.DataHead=nullptr;SSG.StageFree();
}
int BRSSG_Next(const void* ecl,size_t en,const void* scl,size_t sn,const void* map,size_t mn,int stage) {
    if(!running||!state.ended||SSG.Stage.Number()+1!=stage||stage>6) return 0;
    project_hits.clear();tama_spawned.clear();
    auto ecl_buffer=copy_buffer(ecl,en);ecl_base=ecl_buffer.get();
    if(!SSG.StageLoadFromBuffers(std::move(ecl_buffer),copy_buffer(scl,sn),stage)) return 0;
    ScrollInfo.DataHead=copy_buffer(map,mn);ScrollInit();
    CEffectInit();ObjectLockOnInit();ScreenEffectInit();ScreenEffectSet(SCNEFC_CFADEIN);WarningEffectInit();BossHPG_Init();
    const int music=state.music,fade=state.music_fade;
    state={};state.stage=stage;state.music=music;state.music_fade=fade;branch_limits.fill(UINT32_MAX);generations.fill(0);BRSSG_EnemyTexture=stage;sounds.clear();refresh();return 1;
}
// 拖动只覆盖这一次 Move 的方向增量。限位、复活锁定、子机及碰撞仍由原作更新。
static struct { bool active; int dx,dy; } touch;
bool BRSSG_TouchDelta(int& dx,int& dy) {
    if(!touch.active || project) return false;
    dx=touch.dx;dy=touch.dy;
    return true;
}
void BRSSG_StepTouch(int keys,int invincible,int dx,int dy) {
    touch={true,dx,dy};
    BRSSG_Step(keys,invincible);
    touch={};
}
void BRSSG_Step(int keys,int invincible) {
    if(!running||state.ended||state.error) return;
    state.project_hit=0;sounds.clear();
    if(SSG.Viv.GameOverTimer) { SSG.MoveGameOver();refresh();return; }
    if(invincible&&SSG.Viv.muteki<150) SSG.Viv.muteki=1;
    ScrollMove();SSG.Move(keys);
    // 与原MaidTama.Move相同的帧尾命中位置，保留HP中断下一帧才执行的顺序。
    for(const auto& hit:project_hits)if(hit.index>=0&&hit.index<int(generations.size())&&generations[hit.index]==hit.generation) {
        const auto time=SSG.Viv.bomb_time;if(hit.bomb)SSG.Viv.bomb_time=1;
        BRSSG_ActorDamage(hit.index,hit.damage);SSG.Viv.bomb_time=time;
    }
    project_hits.clear();CEffectMove();ObjectLockMove();WarningEffectMove();ScreenEffectMove();
    if(state.music_fade>0&&--state.music_fade==0) state.music=-1;
    ++state.frame;refresh();
}
const BRSSG_STATE* BRSSG_State(){return &state;}
void BRSSG_Project(int enabled,int x,int y,int protection) {
    project=enabled;project_bomb=(protection&2)!=0;
    if(enabled) {SSG.Viv.x=x;SSG.Viv.y=y;SSG.Viv.muteki=(protection&1)?1:0;}
}
void BRSSG_Loadout(int weapon,int power,int lives,int bombs,int clear_shots) {
    assert(weapon>=0&&weapon<3&&power>=0&&power<=255&&lives>=0&&lives<=255&&bombs>=0&&bombs<=255);
    SSG.Round.Weapon=SSG.Viv.weapon=weapon;SSG.Round.Exp=SSG.Viv.exp=power;
    SSG.Viv.left=lives;SSG.Viv.bomb=bombs;
    if(clear_shots) SSG.MaidTama.IndSet();
    refresh();
}
void BRSSG_Cancel(int x,int y,int radius) {
    const int64_t rr=int64_t(radius)*radius;
    auto cancel=[&](auto ids){for(auto id:ids) {
        auto& t=const_cast<TAMA_DATA&>(SSG.Tama.Data()[id]);
        int64_t dx=t.x-x,dy=t.y-y;
        if(dx*dx+dy*dy<=rr && !(t.flag&TF_DELETE) && t.effect!=TE_DELETE) {t.effect=TE_DELETE;t.count=0;t.d=0;}
    }};cancel(SSG.Tama.Inds1());cancel(SSG.Tama.Inds2());
    auto intersect=[&](int ax,int ay,int bx,int by) {
        double dx=bx-ax,dy=by-ay,len=dx*dx+dy*dy;
        double f=len>0?std::clamp(((x-ax)*dx+(y-ay)*dy)/len,0.,1.):0.;
        dx=ax+f*dx-x;dy=ay+f*dy-y;return dx*dx+dy*dy<=double(rr);
    };
    for(auto i:SSG.Laser.Inds()) {
        auto& l=const_cast<LASER_DATA&>(SSG.Laser.Data()[i]);
        if(intersect(l.x,l.y,l.x+l.lx*64,l.y+l.ly*64)&&!(l.flag&(LF_CLEAR|LF_DELETE))) {l.flag=LF_CLEAR;l.count=0;}
    }
    for(const auto& l:SSG.LLaser.Data()) if(l.e&&intersect(l.x,l.y,l.x+l.infx*64,l.y+l.infy*64)) SSG.LLaser.Close(l.e,l.EnemyID);
    for(auto* l=SSG.HLaser.Data().Next;l;l=l->Next)for(const auto& p:l->p)if(int64_t(p.x-x)*(p.x-x)+int64_t(p.y-y)*(p.y-y)<=rr){l->State=HLS_DEAD;break;}
}
bool BRSSG_ActorDamage(int index,int damage) {
    if(index<0||index>=BOSS_MAX+ENEMY_MAX||damage<=0)return false;
    if(index<BOSS_MAX) {
        auto& b=const_cast<BOSS_DATA&>(SSG.Boss.Data()[index]);auto& e=b.Edat;
        damage-=(SSG.Bit.GetNum()>>1);if(damage<=0)return false;
        if((b.ExState==BEXST_SHILD1||b.ExState==BEXST_SHILD2)&&SSG.Viv.bomb_time)return false;
        if(b.IsUsed&&(e.flag&EF_DAMAGE)&&e.flag!=EF_BOMB)return SSG.Boss.BossDamageApply(b,e,damage);
    }else {
        auto& e=const_cast<ENEMY_DATA&>(SSG.Enemy.Data()[index-BOSS_MAX]);
        if((e.flag&EF_DAMAGE)&&e.flag!=EF_BOMB)return SSG.Enemy.DamageApply(e,damage);
    }
    return false;
}
void BRSSG_Hit(int index,uint32_t generation,int damage) {
    if(running&&project&&damage>0)project_hits.push_back({index,damage,generation,project_bomb});
}
const BRSSG_ENEMY* BRSSG_Enemies(int* count) {
    enemies.clear();int i=0;
    for(const auto& b:SSG.Boss.Data()) {
        const auto& e=b.Edat;
        if(b.IsUsed) enemies.push_back({i,1,e.x,e.y,e.g_width,e.g_height,e.flag,e.hp,e.cmd,generations[i]});
        ++i;
    }
    for(auto id:SSG.Enemy.Inds()) {const auto& e=SSG.Enemy.Data()[id];enemies.push_back({int(id)+4,0,e.x,e.y,e.g_width,e.g_height,e.flag,e.hp,e.cmd,generations[id+4]});}
    *count=enemies.size();return enemies.data();
}
const BRSSG_SOUND* BRSSG_Sounds(int* n){*n=sounds.size();return sounds.data();}
const BRSSG_DRAW* BRSSG_Draw(int* n,int project_player) {
    BRSSG_Draws.clear();GrpBackend_SetClip(PLAYFIELD_CLIP);BRSSG_Layer=0;GrpBackend_Clear();
    ScrollDraw(SSG.Effect3D);CEffectDraw();
    BRSSG_Layer=1;
    BitLineDraw(SSG.Bit.Data());BossDraw(SSG.Boss.Data(),SSG.Enemy.Data(),SSG.Enemy.AnimeData(),SSG.Viv);
    if(!project_player) WideBombDraw(SSG.Viv);
    ExBombEfcDraw(SSG.BombEfc.Data());enemy_draw(SSG.Enemy.Data(),SSG.Enemy.Inds(),SSG.Enemy.AnimeData());
    if(!project_player) {MaidTamaDraw(SSG.MaidTama.Data(),SSG.MaidTama.Inds(),SSG.Viv);MaidDraw(SSG.Viv);}
    ObjectLockDraw();fragment_draw(SSG.Fragment.Data());ItemDraw(SSG.Item.Data(),SSG.Item.Inds());
    BRSSG_Layer=2;
    LLaserDraw(SSG.LLaser.Data());HLaserDraw(SSG.HLaser.Data());laser_draw(SSG.Laser.Data(),SSG.Laser.Inds());
    tama_draw(SSG.Tama.Data(),SSG.Tama.Inds1(),SSG.Tama.Inds2());BRSSG_Layer=4;
    WarningEffectDraw();SEffectDraw(SSG.SEffect.Data());StateDraw(SSG.Viv);BossHPG_Draw();ScreenEffectDraw();
    *n=BRSSG_Draws.size();return BRSSG_Draws.data();
}
uint64_t BRSSG_Checksum() {
    uint64_t h=1469598103934665603ULL;
    auto hash=[&](auto span){for(auto x:std::as_bytes(span)){h^=uint8_t(x);h*=1099511628211ULL;}};
    hash(std::span(static_cast<const MAID*>(&SSG.Viv),1));hash(SSG.Boss.Data());hash(SSG.Enemy.Data());hash(SSG.Tama.Data());
    hash(std::span(&SSG.RNG.seed,1));const auto clock=SSG.Stage.SCLCount();hash(std::span(&clock,1));
    hash(SSG.Laser.Data());
    for(const auto& l:SSG.LLaser.Data()) {
        hash(std::span(l.p));hash(std::span(&l.x,1));hash(std::span(&l.y,1));hash(std::span(&l.w,1));hash(std::span(&l.d,1));hash(std::span(&l.flag,1));
    }
    for(const auto* l=SSG.HLaser.Data().Next;l;l=l->Next) {hash(std::span(l->p));hash(std::span(&l->Current,1));hash(std::span(&l->v,1));hash(std::span(&l->Count,1));}
    return h;
}
uint64_t BRSSG_DrawChecksum() {
    int count;const auto* rows=BRSSG_Draw(&count,0);uint64_t h=1469598103934665603ULL;
    for(int i=0;i<count;++i) {
        auto row=rows[i];if(row.layer==3)row.layer=2;
        for(auto byte:std::as_bytes(std::span(&row,1))) {h^=uint8_t(byte);h*=1099511628211ULL;}
    }
    return h;
}
