#pragma once
#ifdef BR_PH3SX
#include "sx/Script.hpp"
#else
#include "ph3/Script.hpp"
#endif
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <deque>
#include <map>
#include <memory>
#include <random>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <vector>

namespace bsm {
#ifdef BR_PH3SX
using namespace sxstd;
#else
using namespace gstd;
#endif
using std::string;
using std::vector;
using std::map;
using std::unique_ptr;
using V = value;
using Values = std::unordered_map<string,V>;
constexpr double rad = 3.14159265358979323846/180;
inline double cs(double a){return cos(a*rad);}
inline double sn(double a){return sin(a*rad);}
inline double angle(double x,double y){return atan2(y,x)/rad;}
enum Api {
    First=100,
#define PH3_CONST(k) k,
#define PH3_FUNC(k,n) k,
#include "bindings.inc"
#include "hsob.inc"
#undef PH3_CONST
#undef PH3_FUNC
#ifdef BR_PH3SX
#define SX_CONST(k) k,
#define SX_FUNC(k) k,
#include "sx/extra.inc"
#undef SX_FUNC
#undef SX_CONST
#endif
};
string path(string s);
inline string directory(const string& p){return p.substr(0,p.rfind('/')+1);}
struct Rect { double l=0,t=0,r=0,b=0; };
struct Circle { double x=0,y=0,r=0; };
struct Shot {
    string image;
    Rect src,delay;
    Circle hit;
    int alpha=255,add=0,fixed=0,spin=0;
    vector<std::pair<int,Rect>> animation;
};
struct Motion {
    enum Kind {Polar,XY,Line,Weight} kind=Polar;
    double speed=0,dir=0,acc=0,omega=0,limit=0,limitY=0;
    double x=0,y=0,weight=0;
    int stop=0,relative=-1,graphic=-1;
};
struct Vertex { bool normalized=false; double x=0,y=0,z=0,u=0,v=0,r=255,g=255,b=255,a=255; };
struct Obj {
    int id=0,owner=0,kind=0,priority=50;
    enum Type {Player=1,Scene,Sprite,Enemy,Boss,Bullet,Straight,Loose,Curve,Sound,Text,Item,Spell,Mesh};
    bool grazed=false,removed=false,visible=true,active=true,enabled=true,clip=true,resist=false,change=true;
    double x=0,y=0,z=0,rx=0,ry=0,rz=0,sx=1,sy=1,sz=1;
    double red=255,green=255,blue=255,alpha=255;
    int blend=BLEND_ALPHA,primitive=0;
    string texture,text;
#ifdef BR_PH3SX
    double gain=1,pan=0;
#endif
    int fontSize=16,pitch=0,linePitch=0;
    Rect src,dst;
    vector<Vertex> vertices;
    Values values;
    Motion motion;
    std::multimap<int,Motion> patterns;
    int age=0,moves=0,delay=0,graphic=-1,erase=-1,fade=-1,penetration=5;
    double life=1,rate=100,bombRate=100,damage=1,radius=-1;
    Circle toPlayer,toShot;
    bool friendly=false,hit=false;
    vector<int> contacts;
    int shotHits=0;
    bool lineActive=false,spellFactor=false;
    double lineX=0,lineY=0,lineX2=0,lineY2=0,lineWidth=0;
    double laserAngle=0,length=0,width=0,hitWidth=-1,start=-1,end=-1;
    std::deque<Circle> trail;
    bool bullet() const {return kind>=Bullet&&kind<=Curve;}
    bool enemy() const {return kind==Enemy||kind==Boss;}
    double speed() const {return motion.kind==Motion::XY?hypot(motion.speed,motion.dir):motion.speed;}
    double direction() const {return motion.kind==Motion::XY?angle(motion.speed,motion.dir):motion.dir;}
};
struct Program {
    unique_ptr<script_engine> code;
    map<int,string> locations;
    string location(int line) const;
};
struct Pack {
    bool hsob=false;
    bool scriptedPlayer() const {
#ifdef BR_PH3SX
        return true;
#else
        return hsob;
#endif
    }
#ifdef BR_PH3SX
    inline static script_type_manager types;
#else
    script_type_manager types;
#endif
    map<string,string> files;
    map<string,Program> programs;
    map<int,Shot> shots[3]; // Enemy shots, player shots, items.
    bool spMedia=false;
    std::set<string> assets;
    map<string,std::pair<int,int>> sizes;
    explicit Pack(string blob);
    Program& compile(const string& file);
};
struct World;
struct Script {
    World& w;
    int id;
    string file;
    Program& program;
    script_machine vm;
    bool started=false,closed=false;
    int event=0;
    V argument,result,argument2;
#ifdef BR_PH3SX
    vector<V> eventArgs;
    V dispatch(int evt,const V* values,int count);
#endif
    map<int,V> args;
    Script(World& w,int id,string file,Program& p):w(w),id(id),file(file),program(p),vm(p.code.get()){vm.data=this;}
    void call(const string& entry);
    void start();
    V notify(int evt,const V& arg=V());
    V api(Api key,int count,const V* a);
    V objectApi(Api key,int count,const V* a);
};
struct World {
    Pack& pack;
    std::mt19937 rng;
    std::map<int,Obj> objects;
    std::map<int,unique_ptr<Script>> scripts;
    std::set<int> enemyIds;
    map<string,Values> areas;
#ifdef BR_PH3SX
    std::vector<std::pair<string,string>> refs;
    int invincible=0,scope=22,collectLine=120;
    vector<V> grazedIds;
    vector<std::pair<float,float>> soundMix;
    std::mt19937 effectRng{0};
#endif
    map<int,vector<string>> groups;
    vector<string> sounds;
    Rect clip{64,64,64,64};
    using Modifier=void(*)(int,int,double*,double*,double,double,double,int);
    Modifier modifier=nullptr;
    Rect playerClip{6,24,378,432};
    int frameWidth=384,frameHeight=448,frameLeft=32,frameTop=16;
    bool requestSpell=false;
    int music=0;
    int item=0,phase=0,phaseCount=0,activeGroup=0;
    size_t groupIndex=0;
    bool forbidShot=false,forbidSpell=false,sequence=false;
    vector<string> history;
    std::deque<int> pendingGroups;
    int down=0,downFrames=0,rebirth=0,hitFrames=0,spellManager=0;
    int tick=0,rank=0,player=0,stage=1,keys=0,previous=0,serial=0,boss=-1,main=0,pl=0,scene=0;
    int timer=-1,original=-1,age=0,shots=0,kills=0,hits=0,graze=0,bombs=0,life=2,stock=2;
    int priorityShot=50,priorityItem=40;
    bool hit=false,done=false,spell=false,durable=false,last=false,road=false,inspect=false;
    double hp=0,score=0,slow=2,fast=4,px=192,py=384,hitRadius=0,grazeRadius=0;
    string file;
    explicit World(Pack& pack,unsigned seed):pack(pack),rng(seed){}
#ifdef BR_PH3SX
    V number(double n){return V(pack.types.get_float_type(),n);}
    V integer(int64_t n){return V(pack.types.get_int_type(),n);}
#else
    V number(double n){return V(pack.types.get_real_type(),(long double)n);}
#endif
    V boolean(bool b){return V(pack.types.get_boolean_type(),b);}
    V str(const string& s){return V(pack.types.get_string_type(),to_wide(s));}
    V array(const vector<V>& items) {
        auto type=pack.types.get_array_type(items.empty()?pack.types.get_real_type():items.front().get_type());
        V out(type,std::wstring());
        for(auto& v:items) out.append(type,v);
        return out;
    }
    Obj& create(int kind,int owner);
    Obj* find(int id);
    Script& load(const string& file);
    void begin(string entry,int difficulty,int craft,bool withPlayer,bool continuous=false);
    void nextPhase();
    void enter(Script& s);
    void step(int input);
    void move(Obj& o);
    void collide();
    void activate(Obj& o,Motion m);
    void broadcast(int event,const V& argument);
    Shot* sprite(const Obj& o);
};
}
