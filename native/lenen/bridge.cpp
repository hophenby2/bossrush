// Isolated Le01/Le02 1.20a numerical routines. The installer checks each input
// before the build embeds its three PE sections. No host Windows calls or filesystem.
#include <unicorn/unicorn.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <stdexcept>
#include <string>
#include <vector>
#include "images.h"

#ifdef _WIN32
#define API extern "C" __declspec(dllexport)
#else
#define API extern "C" __attribute__((visibility("default")))
#endif

namespace {
using U = uint32_t;
constexpr U M=0x2000000, B=M+0x5000, XY=B+0x200, PLAYER=XY+16, POOL=B+0x400,
    FIELD=POOL+0x120, OTHER=M+0x7800, LASER=M+0x8000, SLOTS=M+0x10000, LASERS=M+0x20000,
    OBJECTS=M+0x30000, BEAMS=M+0x240000, HEAP=M+0x400000, SETTINGS=M+0x600000,
    STACK=M+0x7ff000, END=0x400100, MAX_BULLETS=8192, MAX_LASERS=4096;
struct Layout {
    U assign, step, motion, seed, auxiliary, radii, radiiEnd, vtable;
    U alloc, release, effect, item, clearEffect, options, errorSlot, atExit;
    U effectsReady, soundReady, itemsReady, screenReady;
};
constexpr Layout layouts[] = {
    {0x432eb0,0x42f8b0,0x42f470,0x5f4070,0x42cdc0,0x4c8c15,0x4c8d3f,0x8448a0,
     0x6c91cf,0x6c88c9,0x404ab0,0x486060,0x40a770,0x402000,0x6ccc4e,0x6c84e7,
     0xee7774,0xee5e20,0xee77bc,0xee5e1c},
    {0x42c2a0,0x428920,0x4284e0,0x5e9710,0x4263c0,0x4bdab5,0x4bdbdf,0x839abc,
     0x6be85f,0x6bdf59,0x404aa0,0x477400,0x40a8a0,0,0x6c22de,0x6bdb77,
     0xeddfdc,0xedc6e0,0xede024,0xedc6dc}
};
struct Shot {
    double angle,rotation;
    float x,y,speed,radius,scale,alpha,blend;
    int age,kind,color,phase,slot,flags,damage;
};
struct Beam {float corners[8]; int slot,color,active,damage,kind;float alpha;};
// Data at a live update boundary, in source logical pixels and ticks.
struct Spawn {
    float x,y,speed,radius;
    int kind,solid,time,delay,hp,move,fire;
    int a,b;
    float moveArg;
    int extra[7];
};
struct Enemy { float x,y,radius,angle; int slot,kind,hp,age,solid,row; };
struct Pickup {float x,y,angle;int slot,kind,age;};
struct Frame {
    float x,y,x2,y2;
    int second,count,beams,tick,invalid;
    const Shot* shots;
    const Beam* lasers;
    const Enemy* enemies;
    int live,activated,bombDamage;
    int sound[54];
    int kills,drops,collected,bombPickups,power,score,points,pickupCount;
    const Pickup* pickups;
    int lives,flower,bonus,phaseDrops,cancelDrops,hits,captures,totalPoints;
};
thread_local std::string error;
void check(uc_err e) {
    if(e!=UC_ERR_OK) throw std::runtime_error(uc_strerror(e));
}
struct Machine {
    const Layout& p;
    std::unique_ptr<uc_engine,decltype(&uc_close)> vm{nullptr,uc_close};
    std::unique_ptr<void,decltype(&std::free)> storage{nullptr,std::free};
    uint8_t* state=nullptr;
    std::vector<Shot> shots;
    std::vector<Beam> lasers;
    std::vector<Enemy> enemies;
    static constexpr U ROAD=M+0x610000, ARRAY=ROAD+0x1000, REFS=ROAD+0x6000, ENEMY=M+0x620000;
    int enemyCount=0;
    std::vector<U> freeVec;
    U next=HEAP;
    // Only collect the argument list while the original phase drop routine
    // runs. Its stack is owned by this VM, the pickup pool by the pilot.
    bool settling=false,settled=false;
    std::array<int,15> rewards{};
    int rewardCount=0;
    int exchangeCount=0,exchangeTick=0;
    int stage,slot,limit,hp,tick=0;
    Frame output{};
    char failure[180]{};

    template<class T=U> T get(U addr) const {
        if (addr<M || addr-M>0x800000-sizeof(T)) throw std::runtime_error("invalid scene pointer");
        T v;
        std::memcpy(&v,state+addr-M,sizeof v);
        return v;
    }
    template<class T=U> void set(U addr,T v) {
        if(addr<M || addr-M>0x800000-sizeof(T)) throw std::runtime_error("invalid scene offset");
        std::memcpy(state+addr-M,&v,sizeof v);
    }
    void reg(int r,U v){check(uc_reg_write(vm.get(),r,&v));}
    U read(int r){U v=0;check(uc_reg_read(vm.get(),r,&v));return v;}
    void word(U a,U v){check(uc_mem_write(vm.get(),a,&v,4));}
    void call(U pc,U target=M,U stop=END,U arg=0) {
        set(STACK,END);set(STACK+4,arg);
        reg(UC_X86_REG_ESP,STACK);reg(UC_X86_REG_ECX,target);
        uc_err e=uc_emu_start(vm.get(),pc,stop,2000000,0);
        if(*failure) throw std::runtime_error(failure);
        if(e!=UC_ERR_OK || read(UC_X86_REG_EIP)!=stop) {
            char msg[128];
            std::snprintf(msg,sizeof msg,"Le%u tick %d at %x: %s",unsigned(&p-layouts+1),tick,
                          read(UC_X86_REG_EIP),e==UC_ERR_OK?"timeout":uc_strerror(e));
            throw std::runtime_error(msg);
        }
    }
    static void hook(uc_engine* vm,uint64_t address,uint32_t,void* user) noexcept {
        auto& s=*static_cast<Machine*>(user);
        if(address==s.p.item && s.spawning)return;
        try {s.external(U(address));}
        catch(const std::exception& e) {
            std::snprintf(s.failure,sizeof s.failure,"Le%u tick %d, call %x: %s",
                          unsigned(&s.p-layouts+1),s.tick,unsigned(address),e.what());
            uc_emu_stop(vm);
        }
    }
    U popup() const{return &p==layouts?0x4c4a30:0x4b8870;}
    void external(U address) {
        U sp=read(UC_X86_REG_ESP), ret=get(sp), arg=get(sp+4), pop=0;
        if(address==p.item && settling){
            int count=get<int>(sp+8);
            if(rewardCount || (count!=1 && count!=15))throw std::runtime_error("unexpected phase drops");
            for(int i=0;i<count;i++)rewards[i]=get<int>(arg+4*i);
            rewardCount=count;
        }
        if(address==p.alloc){
            if(arg==0 || arg>4096) throw std::runtime_error("unexpected allocation size "+std::to_string(arg));
            U ptr=next;
            if(arg==8 && !freeVec.empty()){ptr=freeVec.back();freeVec.pop_back();}
            else {next+=(arg+7)&~7u;if(next>=SETTINGS) throw std::runtime_error("heap");}
            reg(UC_X86_REG_EAX,ptr);
        }else if(address==p.release){
            if(arg>=HEAP && arg<next) freeVec.push_back(arg);
        }else if(address==p.effect) pop=28;
        else if(address==p.item || address==p.clearEffect) pop=8;
        // The host draws the score. Do not allocate the original renderer's
        // transient point labels; the pickup function advances its own chain.
        else if(address==popup())pop=4;
        else if(address==p.options) reg(UC_X86_REG_EAX,SETTINGS);
        else if(address==p.errorSlot) reg(UC_X86_REG_EAX,SETTINGS+0x10000);
        else if(address==p.atExit) reg(UC_X86_REG_EAX,0);
        reg(UC_X86_REG_ESP,sp+4+pop);
        reg(UC_X86_REG_EIP,ret);
    }

    Machine(int game,int scene,int index,int rank,int character,int health,int timeout,U seed,U routine)
       : p(layouts[game-1]),stage(scene),slot(index),limit(timeout),hp(health) {
        const auto& image=images[game-1];
        if(!image.text) throw std::runtime_error("game not installed");
        uc_engine* raw=nullptr;check(uc_open(UC_ARCH_X86,UC_MODE_32,&raw));vm.reset(raw);
        const U rw=UC_PROT_READ|UC_PROT_WRITE;
        check(uc_mem_map(raw,0,0x1000,rw));
        check(uc_mem_map(raw,0x400000,image.ro-0x400000,UC_PROT_READ|UC_PROT_EXEC));
        check(uc_mem_map(raw,image.ro,image.rw-image.ro,UC_PROT_READ));
        check(uc_mem_map(raw,image.rw,0xf60000-image.rw,rw));
        check(uc_mem_write(raw,0x401000,image.text,image.codeSize));
        check(uc_mem_write(raw,image.ro,image.data,image.constSize));
        check(uc_mem_write(raw,image.rw,image.vars,image.dataSize));
        storage.reset(std::calloc(1,0x800000+0x4000));
        if(!storage) throw std::bad_alloc();
        state=(uint8_t*)((uintptr_t(storage.get())+0x3fff)&~uintptr_t(0x3fff));
        check(uc_mem_map_ptr(raw,M,0x800000,rw,state));
        reg(UC_X86_REG_FPCW,0x37f);reg(UC_X86_REG_MXCSR,0x1f80);
        for(U a:{p.alloc,p.release,p.effect,p.item,p.clearEffect,p.options,p.errorSlot,p.atExit,popup()}) if(a) {
            uc_hook h;
            check(uc_hook_add(raw,&h,UC_HOOK_CODE,reinterpret_cast<void*>(hook),this,a,a));
        }
        for(U a:{p.effectsReady,p.soundReady,p.itemsReady,p.screenReady}) word(a,1);
        set(M,B);set(M+4,OTHER);set(M+8,FIELD);set(M+12,POOL);set(M+16,PLAYER);
        set(M+20,PLAYER+8);set(PLAYER+8,PLAYER+16);set(M+24,LASER);
        set(M+28,384.f);set(M+32,448.f);set(M+36,PLAYER+32);set(M+0xf8,PLAYER+40);
        set(M+0x28,stage);set(M+0x2c,character);set(M+0x30,rank);
        set(M+0x387c,M+0x4000);call(p.auxiliary,M+0x4000);
        if(index>=0) call(p.assign);
        if(index>=0 && get(M+0x38a0+4*(30*stage+slot))!=routine)throw std::runtime_error("catalogue mismatch");
        set(FIELD,32.f);set(FIELD+4,16.f);set(FIELD+8,416.f);set(FIELD+12,464.f);
        for(U actor:{B,OTHER}){
            set(actor,actor+0x200);set(actor+4,actor+0x220);set(actor+0xb4,actor+0x100);
            set(actor+0x38,25.f);
        }
        set(B+8,1);set(B+0x44,std::max(slot,0));set(B+0x54,1);set(B+0x58,hp);set(B+0x5c,hp);set(B+0x64,limit);
        // 42fe10 / 428e70 call the phase transition before the attack clock starts.
        // Begin a practice segment at that destination, without replaying the entrance.
        if(index>=0) call(game==1?0x42ff10:0x428f60);
        set(XY,get<float>(B+0x150));set(XY+4,get<float>(B+0x154));set(B+0x100,0);
        set(OTHER+0x200,get<float>(XY));set(OTHER+0x204,get<float>(XY+4));
        set(POOL,p.vtable);set(POOL+4,SLOTS);set(POOL+8,SLOTS+4*MAX_BULLETS);
        set(POOL+12,SLOTS+4*MAX_BULLETS);set(POOL+16,FIELD);set(POOL+20,POOL+0x100);
        set(POOL+28,MAX_BULLETS);
        set(POOL+0x100,-50.f);set(POOL+0x104,-50.f);set(POOL+0x108,434.f);set(POOL+0x10c,498.f);
        reg(UC_X86_REG_ESI,POOL);call(p.radii,POOL,p.radiiEnd);
        for(U i=0;i<MAX_BULLETS;i++){
            U obj=OBJECTS+i*0x100;
            set(SLOTS+i*4,obj);set(obj,obj+0x30);
        }
        set(LASER,FIELD);set(LASER+4,LASERS);
        set(LASER+8,LASERS+4*MAX_LASERS);set(LASER+12,LASERS+4*MAX_LASERS);set(LASER+16,-1);
        for(U i=0;i<MAX_LASERS;i++){
            U obj=BEAMS+i*0x120;
            set(LASERS+i*4,obj);set(obj,obj+0xb8);set(obj+4,obj+0xc0);
            set(obj+0x58,obj+0xc8);set(obj+0x5c,obj+0xe8);set(obj+0x60,.6f);set(obj+0x64,1);
        }
        call(p.seed,M,END,seed);
    }
    ~Machine(){vm.reset();}
    // A separate item pool lives with the pilot so that drops can cross phases.
    // Le01 485f30/486060, Le02 477400. Six signed drop IDs at enemy+0x80.
    static constexpr U ITEMS=M+0x700000, INDEX=ITEMS+0x1000, PICKUPS=ITEMS+0xe000;
    static constexpr int maxDrops=12288;
    static_assert(INDEX+maxDrops*4<=PICKUPS && PICKUPS+maxDrops*0x48<STACK-0x4000);
    std::vector<Pickup> pickups;
    void initDrops(){
        set(ITEMS+4,INDEX);set(ITEMS+8,INDEX+maxDrops*4);set(ITEMS+12,INDEX+maxDrops*4);
        set(ITEMS+16,FIELD);set(ITEMS+20,XY);set(ITEMS+0x1c,-1);
        for(int i=0;i<maxDrops;i++)set(INDEX+i*4,PICKUPS+i*0x48);
    }
    int addScore(int value){
        int before=get<int>(B+0x58);
        if(&p==layouts){
            set(B+0x58,get(B+0x58)+U(value));
            if(!get<uint8_t>(M+0x24c))call(0x4c4b80);
        }else call(0x4b89c0,M,END,value);
        return get<int>(B+0x58)-before;
    }
    void flower(int delta){
        if(&p!=layouts)set(B+0x8c,std::clamp(get<int>(B+0x8c)+delta,0,5000));
    }
    bool beginExchange(){
        if(slot!=-2 || &p==layouts || exchangeCount || get<int>(B+0x8c)<3000)return false;
        exchangeCount=get<int>(B+0x8c)/1000;
        exchangeTick=0;
        return true;
    }
    void exchange(){
        // 4c58f1..4c5a41. Use the saved pre-extension gauge, once per run.
        if(!exchangeCount || exchangeTick>=600)return;
        ++exchangeTick;
        for(int i=0;i<exchangeCount;i++){
            if(exchangeTick==100+i*60)flower(-1000);
            if(exchangeTick==200+i*60){
                set(B+0x48,get(B+0x48)+1);
                word(p.soundReady+12+38*16,1);
                word(p.soundReady+24+38*16,255);
            }
        }
    }
    void readTotals(){
        output.power=get<int>(B+0x7c);
        output.score=get<int>(B+0x58);
        // The HUD displays both counters. Type 7 only advances the latter.
        output.totalPoints=get<int>(B+0x80);
        output.points=get<int>(B+0x84);
        // The VM counts newly earned lives. The host owns the initial stock
        // and the death controller deducts spent lives.
        output.lives=get<int>(B+0x48);
        output.flower=(&p==layouts)?0:get<int>(B+0x8c);
    }
    void spawn(Machine& road,int index){
        if(slot!=-2||road.slot!=-1||&p!=&road.p||index<0||index>=road.enemyCount)
            throw std::runtime_error("invalid drop source");
        U src=ENEMY+256*index;
        if(road.get<int>(src+8)<=0)return;
        int n=0;
        for(int i=0;i<6;i++){
            int kind=road.get<int>(src+0x80+i*4);
            if(kind<-1||kind>7)throw std::runtime_error("invalid drop kind");
            set(ITEMS+0x100+4*i,kind);
            if(kind!=-1)n++;
        }
        // 4ce29b / 4c305e. The score uses the gauge *before* this kill.
        addScore(100);
        flower(10);
        output.kills++;
        U pos=road.get(src);
        if(n)emit(road.get<float>(pos),road.get<float>(pos+4),6,n);
    }
    int miss(float x,float y,int power){
        // Standard rules: 4c5812..4c58c3 / 4b98b3..4b9964. The ten zero
        // IDs use the same generator as enemy drops, 20 pixels above the pilot.
        if(slot!=-2||power<0||power>500||!std::isfinite(x)||!std::isfinite(y))
            throw std::runtime_error("invalid pilot miss");
        for(int i=0;i<10;i++)set(ITEMS+0x100+4*i,0);
        emit(x,y-20.f,10,10);
        flower(-333);
        return std::max(0,power-100);
    }
    void emit(float px,float py,int count,int n){
        if(get<int>(ITEMS+0x1c)+n>=maxDrops)throw std::runtime_error("pickup pool exhausted");
        float x[4]={px}, y[4]={py};
        check(uc_reg_write(vm.get(),UC_X86_REG_XMM1,x));
        check(uc_reg_write(vm.get(),UC_X86_REG_XMM2,y));
        set(STACK+8,count);
        spawning=true;
        call(p.item,ITEMS,END,ITEMS+0x100);
        spawning=false;
        output.drops+=n;
    }
    void cancelDrop(float x,float y){
        // 42ca4f / 42604f: one type 6 item per live bullet, no laser item.
        set(ITEMS+0x100,6);
        emit(x,y,1,1);
        output.cancelDrops++;
    }
    void finish(Machine& phase,int value,bool captured,bool survival){
        if(slot!=-2 || &p!=&phase.p || phase.slot<0 || phase.settled || value<0)
            throw std::runtime_error("invalid phase settlement");
        phase.settled=true;
        const bool first=&p==layouts;
        const U offset=4*(phase.stage*30+phase.slot);
        // The active frame has already advanced its clock. Both 1.20a
        // clients use the phase's remaining time and the original base award.
        output.bonus=0;
        if(value){
            phase.set(B+8,survival?2:1);
            phase.set(B+0x64,std::max(0,phase.limit-phase.tick));
            phase.set(M+0x624+offset,phase.limit);
            phase.set(M+0xad4+offset,value);
            phase.set<uint8_t>(M+0xf0,!captured);
            phase.call(first?0x4318f0:0x42a940);
            output.bonus=addScore(phase.get<int>(M+0xe0));
            flower(phase.get<int>(M+0xe4));
            if(captured)output.captures++;
        }
        // 42cbe0 / 4261e0 clear even indestructible bullets at a phase
        // boundary. Check the current slot again after player collisions.
        for(const auto& shot:phase.shots){
            U c=OBJECTS+shot.slot*0x100+0x30;
            if(phase.get<int>(c+8)>0 && phase.get<int>(c+12)==shot.age)
                cancelDrop(shot.x,shot.y);
        }
        phase.settling=true;
        phase.call(first?0x430090:0x429050);
        phase.settling=false;
        if(!phase.rewardCount)throw std::runtime_error("missing phase drops");
        for(int i=0;i<phase.rewardCount;i++){
            int kind=phase.rewards[i];
            if(kind<0 || kind>7)throw std::runtime_error("unknown phase drop");
            set(ITEMS+0x100+4*i,kind);
        }
        emit(phase.output.x,phase.output.y-20.f,phase.rewardCount,phase.rewardCount);
        output.phaseDrops+=phase.rewardCount;
        readTotals();
    }
    bool spawning=false;
    void moveDrops(float x,float y){
        bool first=&p==layouts;
        pickups.clear();
        // Source auto-collect line and the independent near-player attraction test.
        if(get<int>(ITEMS+0x1c)>=0){
            if(y<100)call(first?0x485970:0x476d00,ITEMS);
            call(first?0x486560:0x477900,ITEMS);
        }
        int last=get<int>(ITEMS+0x1c);
        if(last>=maxDrops)throw std::runtime_error("invalid item count");
        int character=get<int>(M+0x90);
        const float collect=10+(character==0?2.5f:3.f);
        const float pull=10+(!first&&character==2?100.f:80.f);
        for(int i=0;i<=last;i++){
            U a=PICKUPS+i*0x48;
            if(!get<uint8_t>(a+0x3c))continue;
            float px=get<float>(a),py=get<float>(a+4);
            if(!std::isfinite(px)||!std::isfinite(py))throw std::runtime_error("invalid item coordinate");
            int type=get<int>(a+0x34);
            float dx=px-x,dy=py-y,d2=dx*dx+dy*dy;
            if(get<int>(a+0x38)!=2)set(a+0x38,d2<=pull*pull?1:0);
            if(d2<=collect*collect) {
                int before=get<int>(B+0x60);
                call(first?0x4c5ab0:0x4b9b70,M,END,type);
                output.bombPickups+=get<int>(B+0x60)-before;
                output.collected++;
                set<uint8_t>(a+0x3c,0);
            }else pickups.push_back({px,py,float(get<double>(a+0x28)),i,type,get<int>(a+0x30)});
        }
        while(last>=0&&!get<uint8_t>(PICKUPS+last*0x48+0x3c))--last;
        set(ITEMS+0x1c,last);
        readTotals();
        output.pickups=pickups.data();output.pickupCount=int(pickups.size());
    }

    void initPilot(int character){
        initDrops();
        set(B+0x48,0);set(B+0x58,0);set(B+0x5c,0);
        // 4c5200 / 4b911a. The shot controller owns eight auxiliary emitters.
        set(M,B);set(M+4,LASER);set(M+8,POOL);
        set(M+12,M+0x4100);set(M+16,M+0x4120);set(M+20,M+0x4120);
        set(M+0x90,character);set(B+0x44,character);set(B+0x54,0);
        set(B+0x74,B+0x180);set(B+0x64,0);
        word(p.effectsReady+4,1);
        word(p.screenReady-4,1);
        for(U i=0;i<8;i++){
            U emitter=M+0x4200+i*128;
            set(M+0x4100+4*i,emitter);set(emitter+0x60,192.f);set(emitter+0x64,380.f);
        }
    }
    int bomb(int rank,int stock){
        if(slot!=-2 || rank<0 || rank>6 || stock<=0 || get<int>(B+0x54)==5)
            throw std::runtime_error("invalid bomb state");
        set(M+0x94,rank);set(B+0x60,stock);
        call(&p==layouts?0x4c63b0:0x4ba450);
        flower(0);
        if(get<int>(B+0x60)!=stock-1) throw std::runtime_error("unexpected bomb cost");
        return get<int>(B+0x64);
    }
    void pilotFrame(float x,float y,int power,bool fire,bool slow){
        bool first=&p==layouts;
        set(XY,x);set(XY+4,y);set(B+12,tick);set(B+0x7c,power);
        output.bombDamage=0;
        if(get<int>(B+0x54)==5){
            call(first?0x4c6a20:0x4ba9d0);
            if(get<uint8_t>(M+(first?0xd4:0xe8))){
                call(first?0x4cd510:0x4c23a0);
                output.bombDamage=int(read(UC_X86_REG_EAX));
            }
            fire=false;slow=true;
            if(get<int>(B+0x64)<0)set(B+0x54,0);
        }
        set<uint8_t>(M+(first?0x240:0x254),slow);
        call(first?0x4c8100:0x4bc9b0);
        if(fire)call(first?0x489860:0x47add0);
        set(B+0x90,fire?get(B+0x90)+1:0);
        call(first?0x488af0:0x479e90);
        // 4c899a / 4bd83a. Reset the cancel-item chain after 50 idle ticks.
        U chain=M+(first?0x260:0x274);
        int idle=get<int>(chain+4)+1;
        set(chain+4,idle);
        if(idle>=50)set(chain,100);
        set(B+0x84,std::min(9999,get<int>(B+0x84)));
        set(B+0x58,std::min(999999999,get<int>(B+0x58)));
        exchange();
        moveDrops(x,y);
    }
    void initRoad(int start,const Spawn* rows,int size) {
        if(!rows || size<1 || size>4096 || start<0)throw std::runtime_error("invalid scene");
        bool first=&p==layouts;
        set(ROAD,ARRAY);set(ROAD+4,ARRAY+4*size);set(ROAD+8,ARRAY+4*size);
        set(ROAD+12,POOL);set(ROAD+16,LASER);set(ROAD+20,FIELD);
        set(ROAD+24,ROAD+0x800);set(ROAD+28,ROAD+0x840);set(ROAD+0x840,ROAD+0x860);
        set(ROAD+32,384.f);set(ROAD+36,448.f);
        set(ROAD+0x800,-118.f);set(ROAD+0x804,-134.f);
        set(ROAD+0x808,566.f);set(ROAD+0x80c,614.f);
        set(ROAD+0x238,PLAYER);set(ROAD+0x23c,get(M+0x30));set(ROAD+0x240,stage);
        for(U i=0;i<10;i++)set(ROAD+0x210+i*4,5.f);
        call(first?0x493710:0x487400,ROAD);
        call(first?0x49c8a0:0x490590,ROAD);
        call(first?0x49b070:0x48ed60,ROAD);
        // Scene pool and count of surviving shots by enemy, 492190 / 485e90.
        set(POOL,first?0x84587cu:0x83ab34u);
        set(POOL+0xec,REFS);set(POOL+0xf0,REFS+4*size);set(POOL+0xf4,REFS+4*size);
        for(int i=0;i<size;i++){
            const auto& v=rows[i];
            if(v.move<0||v.move>=100||v.fire< -1||v.fire>=81||v.kind<0||v.kind>9||
               !get(ROAD+0x244+v.move*4)||(v.fire>=0&&!get(ROAD+0x3d4+v.fire*4)))
                throw std::runtime_error("invalid enemy dispatch");
            U o=ENEMY+i*256;
            set(ARRAY+i*4,o);set(o,o+0xc0);set(o+4,o+0xc8);
            set(o+0xc0,v.x);set(o+0xc4,v.y);
            set(o+0x28,v.speed);set(o+0x38,v.radius);set(o+0x44,v.kind);
            set(o+0x48,i);set(o+0x4c,v.solid);set(o+0x58,v.time);set(o+0x5c,v.delay);
            set(o+0x60,v.hp);set(o+0x64,v.hp);set(o+0x68,v.move);set(o+0x6c,v.fire);
            set(o+0x70,v.a);set(o+0x74,v.b);set(o+0x7c,v.moveArg);
            for(int j=0;j<7;j++)set(o+0x80+4*j,v.extra[j]);
            set(o+0x9c,1);
            if(v.time<start)set(o+8,-1);
        }
        tick=start;enemyCount=size;
    }
    void roadFrame(){
        set(ROAD+0x208,tick);
        bool first=&p==layouts;
        call(first?0x492e60:0x486b50,ROAD);
        call(first?0x493180:0x486e70,ROAD);
        enemies.clear();
        // Activation follows the two updates in 4d5f10 / 4cb080.
        for(int i=0;i<enemyCount;i++){
            U o=ENEMY+i*256;
            if(get<int>(o+0x58)==tick){set(o+8,1);output.activated++;}
            if(get<int>(o+8)<=0)continue;
            U pos=get(o);
            float x=get<float>(pos),y=get<float>(pos+4);
            if(!std::isfinite(x)||!std::isfinite(y))throw std::runtime_error("non-finite enemy");
            enemies.push_back({x,y,get<float>(o+0x38),float(get<double>(o+0x18)),i,
                get<int>(o+0x44),get<int>(o+0x60),get<int>(o+12),get<uint8_t>(o+0x4c),get<int>(o+0x9c)});
        }
        output.enemies=enemies.data();output.live=int(enemies.size());
    }
    const Frame* step(float x,float y,int health,bool fire=false,bool slow=false){
        if(slot==-2) pilotFrame(x,y,health,fire,slow);
        else{
        set(PLAYER,x);set(PLAYER+4,y);set(B+12,tick);set(B+0x58,health);set(B+0x64,limit-tick);
        if(get(B+0x100))call(p.motion,M,END,B);
        if(get(OTHER+0x100))call(p.motion,M,END,OTHER);
        if(enemyCount) roadFrame(); else call(p.step);
        }
        // The sound manager queues requests in a table of 16-byte records.
        // Read each flag once, like the source mixer, and leave gain and handles alone.
        U requests[54][4];
        U queue=p.soundReady+12;
        check(uc_mem_read(vm.get(),queue,requests,sizeof requests));
        for (U i=0;i<54;++i) {
            output.sound[i]=0;
            if(requests[i][0]==1) {
                output.sound[i]=int(requests[i][3]);
                word(queue+16*i,0);
            }
        }
        shots.clear();lasers.clear();
        int top=get<int>(POOL+32),last=get<int>(LASER+16);
        if(top>=int(MAX_BULLETS)||last>=int(MAX_LASERS))throw std::runtime_error("pool overflow");
        for(int i=0;i<=top;i++){
            U c=OBJECTS+i*0x100+0x30;
            if(get(c+8)!=1)continue;
            U pos=get(c);
            float sx=get<float>(pos),sy=get<float>(pos+4);
            double angle=get<double>(c+0x18);
            if(!std::isfinite(sx)||!std::isfinite(sy)||!std::isfinite(angle)){
                // Le01 46f510 can divide by zero at tick 2600. Never send NaNs to the host.
                if(&p!=layouts || stage!=7 || slot!=19 || tick!=2600)
                    throw std::runtime_error("non-finite projectile");
                set(c+8,0);output.invalid++;continue;
            }
            int kind=get<int>(c+0x44);
            if(kind<0||kind>=50) throw std::runtime_error("unknown bullet type");
            // Le01 4c936a..4c9493. The sprite's own rotation is on the wrapper.
            // 0x10 is a blend setting. The draw scale is a double at core+0x30.
            U wrapper=c-0x30;
            double rot=get<double>(wrapper+0x20);
            if(get<uint8_t>(wrapper+0x18)!=1)rot+=angle+1.5707963267945;
            double scale=get<double>(c+0x30);
            if(!std::isfinite(rot)||!std::isfinite(scale))throw std::runtime_error("invalid shot transform");
            shots.push_back({angle,rot,sx,sy,get<float>(c+0x28),get<float>(POOL+36+kind*4),
                float(scale),get<float>(c+20),get<float>(c+16),get<int>(c+12),kind,get<int>(c+0x3c),
                get<int>(c+0x54),i,int(get<uint8_t>(c+0x4c))|(get<uint8_t>(c+0x83)?2:0),
                slot==-2?get<int>(c+0x5c):0});
        }
        for(int i=0;i<=last;i++){
            U c=BEAMS+i*0x120;
            if(get(c+8)!=1)continue;
            Beam beam{};
            U rect=get(c+0x5c);
            for(int j=0;j<8;j++)beam.corners[j]=get<float>(rect+j*4);
            beam.slot=i;beam.color=get<int>(c+0x3c);beam.kind=get<int>(c+0x44);beam.active=get<uint8_t>(c+0x64);
            beam.damage=slot==-2?get<int>(c+0xac):0;
            beam.alpha=get<float>(c+20);
            lasers.push_back(beam);
        }
        output.x=get<float>(XY);output.y=get<float>(XY+4);
        output.x2=get<float>(OTHER+0x200);output.y2=get<float>(OTHER+0x204);
        output.second=get<int>(OTHER+8);output.tick=++tick;
        output.shots=shots.data();output.count=int(shots.size());
        output.lasers=lasers.data();output.beams=int(lasers.size());
        return &output;
    }
};
}
API const char* BRLE_Error(){return error.c_str();}
API int BRLE_Version(){return 7;}
API int BRLE_Available(int game){return game>=1 && game<=int(std::size(images)) && images[game-1].text!=nullptr;}
API Machine* BRLE_Open(int game,int stage,int slot,int rank,int character,int hp,int limit,U seed,U routine) {
    try {
        if(!BRLE_Available(game) || stage<1 || stage>7 || slot<0 || slot>=30 || rank<0 || rank>6)
            throw std::runtime_error("invalid case");
        return new Machine(game,stage,slot,rank,character,hp,limit,seed,routine);
    }catch(const std::exception& e){error=e.what();return nullptr;}
}
API Machine* BRLE_OpenPilot(int game,int character,U seed){
    try{
        if(!BRLE_Available(game)||character<0||character>=game+2)throw std::runtime_error("invalid pilot");
        auto m=std::make_unique<Machine>(game,1,-2,0,character,1,0,seed,0);
        m->initPilot(character);
        return m.release();
    }catch(const std::exception& e){error=e.what();return nullptr;}
}
API const Frame* BRLE_Finish(Machine* pilot,Machine* phase,int value,int captured,int survival){
    try{
        if(!pilot||!phase)throw std::runtime_error("missing phase");
        pilot->finish(*phase,value,captured!=0,survival!=0);
        return &pilot->output;
    }catch(const std::exception& e){error=e.what();return nullptr;}
}
API int BRLE_Exchange(Machine* pilot){
    return pilot && pilot->beginExchange();
}
API int BRLE_Hit(Machine* pilot){
    try{
        if(!pilot||pilot->slot!=-2)throw std::runtime_error("invalid hit source");
        pilot->output.hits++;
        return pilot->addScore(10);
    }catch(const std::exception& e){error=e.what();return -1;}
}
API int BRLE_Miss(Machine* m,float x,float y,int power){
    try{return m->miss(x,y,power);}
    catch(const std::exception& e){error=e.what();return -1;}
}
API int BRLE_Bomb(Machine* m,int rank,int stock){
    try{return m->bomb(rank,stock);}
    catch(const std::exception& e){error=e.what();return -1;}
}
API const Frame* BRLE_Pilot(Machine* m,float x,float y,int power,int fire,int slow){
    try{
        if(!m||m->slot!=-2||power<0||power>500)throw std::runtime_error("invalid pilot state");
        return m->step(x,y,power,fire!=0,slow!=0);
    }catch(const std::exception& e){error=e.what();return nullptr;}
}
API Machine* BRLE_OpenRoad(int game,int stage,int rank,int character,int start,U seed,const Spawn* rows,int size){
    try{
        if(!BRLE_Available(game)||stage<1||stage>7||rank<0||rank>6)throw std::runtime_error("invalid road");
        auto m=std::make_unique<Machine>(game,stage,-1,rank,character,1,0,seed,0);
        m->initRoad(start,rows,size);
        return m.release();
    }catch(const std::exception& e){error=e.what();return nullptr;}
}
API int BRLE_Drop(Machine* pilot,Machine* road,int index){
    if(!pilot||!road)return 0;
    try{pilot->spawn(*road,index);return 1;}
    catch(const std::exception& e){error=e.what();return 0;}
}
API void BRLE_Defeat(Machine* m,int index){
    if(m && index>=0 && index<m->enemyCount){
        U o=Machine::ENEMY+index*256;
        if(m->get<int>(o+8)>0)m->set(o+8,-2);
    }
}
API const Frame* BRLE_Step(Machine* m,float x,float y,int hp) {
    try { return m->step(x,y,hp); }
    catch(const std::exception& e){error=e.what();return nullptr;}
}
// Enemy bullets affected by the player bomb, and Kuroji's directional flash
// (4c3675..4c36e5). The source updates both direction fields and velocity.
API int BRLE_Cancel(Machine* m,Machine* pilot,int index,int reverse){
    if(!m || m->slot==-2 || !pilot || pilot->slot!=-2 || &pilot->p!=&m->p ||
       index<0 || index>=int(MAX_BULLETS))return 0;
    U c=OBJECTS+index*0x100+0x30;
    if(!reverse){
        if(m->get<uint8_t>(c+0x4c)||!m->get(c+8))return 0;
        try{
            U pos=m->get(c);
            pilot->cancelDrop(m->get<float>(pos),m->get<float>(pos+4));
            m->set(c+8,0);
            return 1;
        }catch(const std::exception& e){error=e.what();return -1;}
    }
    constexpr double pi=3.14159265358979323846;
    m->set(c+0x18,m->get<double>(c+0x18)+pi);
    m->set(c+0x60,m->get<double>(c+0x60)+pi);
    U ptr=m->get(c+4);
    if(ptr>=M && ptr<M+0x800000-8){
        m->set(ptr,-m->get<float>(ptr));
        m->set(ptr+4,-m->get<float>(ptr+4));
    }
    return 0;
}
API void BRLE_Remove(Machine* m,int slot,int age){
    if(slot<0 || slot>=int(MAX_BULLETS))return;
    U c=OBJECTS+slot*0x100+0x30;
    if(m->get<int>(c+12)==age && !m->get<uint8_t>(c+0x4c)) m->set(c+8,0);
}
API void BRLE_Close(Machine* m){delete m;}
