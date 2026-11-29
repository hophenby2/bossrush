// 仅供本机接口对照：真实 Lua C 元方法、正式 FFI 内核，组件用最小存储桩替代。
#include <cstdint>
#include <cstring>
#include <array>
#include <string>
#include <unordered_map>
extern "C" {
#include "lua.h"
#include "lauxlib.h"
}
constexpr auto LRAD2DEGREE_D=57.295779513082320876;
constexpr auto LDEGREE2RAD=0.0174532925f;
constexpr int capacity=4096;
enum class XColliderType { Circle };
namespace lstg {
enum GAMEOBJECTSTATUS { STATUS_FREE, STATUS_DEFAULT };
struct GameObjectPool;
struct Collider { float a=0,b=0;int group=0;XColliderType type=XColliderType::Circle; };
struct Component {
    GameObjectPool* pool;size_t luaID;int ani=0,dirty=0;Collider collider;
    void setX(float);void setY(float);void setRot(float);void setHScale(float);void setVScale(float);
    int getAniTimer() const {return ani;}void setAniTimer(int v){ani=v;}
    Collider* getDataColli(){return &collider;}void updateColli(){}
};
struct GameObject { size_t id=0,luaID=0;Component* cm;lua_Integer timer=0;double layer=0;
    bool hide=false,bound=false,colli=false;GAMEOBJECTSTATUS status=STATUS_FREE; };
struct GameObjectPool {
    std::array<float,capacity> x{},y{},vx{},vy{},ax{},ay{},rot{},omega{},hscale{},vscale{},dx{},dy{};
    std::array<bool,capacity> navi{};std::array<GameObject,capacity> objects;std::array<Component,capacity> components;
    std::array<GameObject*,capacity> physical;size_t count=0;
    GameObjectPool(){for(int i=0;i<::capacity;++i){objects[i].id=objects[i].luaID=i;objects[i].cm=&components[i];
        components[i].pool=this;components[i].luaID=i;physical[i]=&objects[i];}}
    GameObject* atLua(size_t i){return i<::capacity?&objects[i]:nullptr;}
    size_t capacity()const{return ::capacity;}
    void make(size_t i){auto* o=atLua(i);o->id=count;physical[count++]=o;o->status=STATUS_DEFAULT;
        const auto j=o->id;x[j]=y[j]=vx[j]=vy[j]=ax[j]=ay[j]=rot[j]=omega[j]=dx[j]=dy[j]=0;
        hscale[j]=vscale[j]=1;navi[j]=false;o->timer=0;o->layer=0;o->hide=o->bound=o->colli=false;}
    void retire(size_t i){auto* o=atLua(i);const auto j=o->id,last=--count;auto* tail=physical[last];
        if(j!=last){
#define MOVE(field) field[j]=field[last]
            MOVE(x);MOVE(y);MOVE(vx);MOVE(vy);MOVE(ax);MOVE(ay);MOVE(rot);MOVE(omega);MOVE(dx);MOVE(dy);
            MOVE(hscale);MOVE(vscale);MOVE(navi);
#undef MOVE
            tail->id=j;physical[j]=tail;
        }o->id=last;physical[last]=o;o->status=STATUS_FREE;}
};
#define SET(name,field) void Component::name(float v){pool->field[pool->objects[luaID].id]=v;++dirty;}
SET(setX,x) SET(setY,y) SET(setRot,rot) SET(setHScale,hscale) SET(setVScale,vscale)
#undef SET
struct GameObjectManager {
    GameObjectPool pool;int reference=LUA_NOREF;float scale=1;
    GameObjectPool& androidObjectPool(){return pool;}
    float getColliderScale(){return scale;}
    void androidZeroVelocity(GameObject* o){pool.vx[o->id]=pool.vy[o->id]=0;}
    void setObjectLayer(GameObject* o,double v){o->layer=v;}
    void setObjectGroup(GameObject* o,lua_Integer v){o->cm->collider.group=(int)v;}
    int GetObjectTable(lua_State* L){lua_rawgeti(L,LUA_REGISTRYINDEX,reference);return 1;}
};
}
using namespace lstg;
static GameObjectManager manager;
#define LPOOL manager
#define LUA_REGISTER_FUNC_DEF(ns,name) static int native_##name(lua_State* L)
#include "selected_properties.inc"
#include "project_kernel.inc"
#include "object_access.inc"
static GameObject* getObject(lua_State* L,int index){lua_rawgeti(L,index,2);const auto id=(size_t)lua_tonumber(L,-1);lua_pop(L,1);return manager.pool.atLua(id);}
static int oldGet(lua_State* L){auto* p=getObject(L,1);if(!p)return luaL_error(L,"invalid object");
    auto& pool=manager.pool;const auto id=p->id;const auto cm=p->cm;const auto key=luaL_checkstring(L,2);
    if(!strcmp(key,"x")){lua_pushnumber(L,pool.x[id]);return 1;}
    if(!strcmp(key,"y")){lua_pushnumber(L,pool.y[id]);return 1;}
    switch(GameObjectPropertyHash(key)){
#include "old_get_cases.inc"
    default:lua_pushnil(L);break;}return 1;}
static int oldSet(lua_State* L){auto* p=getObject(L,1);if(!p)return luaL_error(L,"invalid object");
    auto& pool=manager.pool;const auto id=p->id;const auto cm=p->cm;const auto key=luaL_checkstring(L,2);
    if(!strcmp(key,"x")){cm->setX(luaL_checknumber(L,3));return 0;}
    if(!strcmp(key,"y")){cm->setY(luaL_checknumber(L,3));return 0;}
    switch(GameObjectPropertyHash(key)){
#include "old_set_cases.inc"
    default:lua_rawset(L,1);break;}return 0;}
static int oldValid(lua_State* L){if(!lua_istable(L,-1)){lua_pushboolean(L,0);return 1;}
    const auto index=lua_gettop(L);auto* p=getObject(L,index);bool valid=false;
    if(p){manager.GetObjectTable(L);lua_rawgeti(L,-1,(int)p->luaID+1);valid=lua_rawequal(L,index,-1)!=0;lua_pop(L,2);}
    lua_pushboolean(L,valid);return 1;}
static int oldProject(lua_State* L){auto* o=getObject(L,1);if(!o||o->status==STATUS_FREE)return luaL_error(L,"invalid object");
    const double x=luaL_checknumber(L,3),y=luaL_checknumber(L,4),rot=luaL_checknumber(L,5);
    const double hs=luaL_checknumber(L,6),vs=luaL_checknumber(L,7),a=luaL_checknumber(L,8),b=luaL_checknumber(L,9);
    const auto layer=luaL_checknumber(L,10);const auto group=luaL_checkinteger(L,11);
    if((float)a*manager.scale<0||(float)b*manager.scale<0)return luaL_error(L,"negative radius");
    if(!lua_isnil(L,2))return luaL_error(L,"fixture has no images");
    androidProjectBullet(manager,o,x,y,rot,hs,vs,a,b,layer,group,lua_toboolean(L,12)!=0);return 0;}
static int makeObject(lua_State* L){const auto id=(int)luaL_checkinteger(L,1);auto* o=manager.pool.atLua(id);
    if(!o||o->status!=STATUS_FREE)return luaL_error(L,"invalid fixture allocation");manager.pool.make(id);
    manager.GetObjectTable(L);const auto table=lua_gettop(L);lua_newtable(L);lua_pushinteger(L,id);lua_rawseti(L,-2,2);
    lua_getfield(L,table,"mt");lua_setmetatable(L,-2);lua_pushvalue(L,-1);lua_rawseti(L,table,id+1);return 1;}
static int retireObject(lua_State* L){auto* o=getObject(L,1);if(!o||o->status==STATUS_FREE)return luaL_error(L,"invalid retirement");
    manager.GetObjectTable(L);lua_pushnil(L);lua_rawseti(L,-2,(int)o->luaID+1);manager.pool.retire(o->luaID);return 0;}
static int setScale(lua_State* L){manager.scale=(float)luaL_checknumber(L,1);return 0;}
extern "C" __declspec(dllexport) int luaopen_android_object_fixture(lua_State* L){
    lua_newtable(L);const auto objects=lua_gettop(L);lua_newtable(L);
    lua_pushcfunction(L,oldGet);lua_setfield(L,-2,"__index");lua_pushcfunction(L,oldSet);lua_setfield(L,-2,"__newindex");
    lua_setfield(L,objects,"mt");manager.reference=luaL_ref(L,LUA_REGISTRYINDEX);
    lua_newtable(L);
#define REGISTER(key,fn) lua_pushcfunction(L,fn);lua_setfield(L,-2,key)
    REGISTER("GetAttr",oldGet);REGISTER("SetAttr",oldSet);REGISTER("IsValid",oldValid);
    REGISTER("AndroidObjectAccess",native_AndroidObjectAccess);REGISTER("AndroidProjectBullet",oldProject);
    REGISTER("MakeObject",makeObject);REGISTER("Retire",retireObject);REGISTER("SetScale",setScale);
#undef REGISTER
    const auto api=lua_gettop(L);manager.GetObjectTable(L);lua_getfield(L,-1,"mt");
    lua_getfield(L,api,"GetAttr");lua_setfield(L,-2,"__index");
    lua_getfield(L,api,"SetAttr");lua_setfield(L,-2,"__newindex");lua_pop(L,2);
    return 1;
}
