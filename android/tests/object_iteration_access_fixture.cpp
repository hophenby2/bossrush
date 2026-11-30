// 使用引擎原FirstObject/NextObject函数体，模型只替代对象池和Lua注册。
#include <array>
#include <set>
#include <cstdint>
#include <cstdio>
#include <cstdarg>
#include <vector>
#include <string>
#include "object_iteration.h"
extern "C" {
#include "lua.h"
#include "lauxlib.h"
}
static std::vector<std::string> errors;
static void fixtureError(const char* format,...){char message[256];va_list args;va_start(args,format);
    vsnprintf(message,sizeof(message),format,args);va_end(args);errors.emplace_back(message);}
#define XERROR fixtureError
namespace lstg {
constexpr int capacity=32768;
struct Collision {int group=0;};
struct Component {Collision data;Collision* getDataColli(){return &data;}};
struct GameObject {std::size_t luaID=0;std::uint64_t uid=0;Component* cm;bool live=false;};
struct Pool {std::array<GameObject,capacity> objects;std::array<Component,capacity> components;
    Pool(){for(int i=0;i<capacity;++i){objects[i].luaID=i;objects[i].cm=&components[i];}}
    GameObject* atLua(std::size_t id){return id<capacity?&objects[id]:nullptr;}};
struct Less {bool operator()(GameObject* a,GameObject* b)const{return a->uid<b->uid;}};
struct GameObjectManager {
    Pool pool;std::set<GameObject*,Less> objList;
    std::array<std::set<GameObject*,Less>,16> colliList;
    bossrush::ObjectGroupIndex<decltype(colliList),capacity> androidObjectGroups;
    int reference=LUA_NOREF;std::uint64_t serial=0;
    bool checkGroupID(int group){return group>=0&&group<16;}
    int GetObjectTable(lua_State* L){lua_rawgeti(L,LUA_REGISTRYINDEX,reference);return 1;}
    int NextObject(int groupId,int id);int NextObject(lua_State* L);int FirstObject(int groupId);
};
}
using namespace lstg;
static GameObjectManager manager;
#define LPOOL manager
#define LUA_REGISTER_FUNC_DEF(ns,name) static int native_##name(lua_State* L)
#define LuaFunc_lstg_NextObject native_NextObject
#include "iteration_methods.inc"
static int native_NextObject(lua_State* L){return manager.NextObject(L);}
#include "iteration_factory.inc"
#include "object_iteration_access.inc"
static void retire(lua_State* L,GameObject* o){
    if(!o||!o->live)return;
    manager.androidObjectGroups.erase(manager.colliList,o->cm->data.group,o);manager.objList.erase(o);o->live=false;
    manager.GetObjectTable(L);lua_pushnil(L);lua_rawseti(L,-2,(int)o->luaID+1);lua_pop(L,1);
}
static int create(lua_State* L){
    const auto id=luaL_checkinteger(L,1),group=luaL_checkinteger(L,2);
    luaL_argcheck(L,id>=0&&id<capacity,1,"slot");luaL_argcheck(L,group>=0&&group<16,2,"group");
    auto* o=manager.pool.atLua(id);retire(L,o);o->uid=manager.serial++;o->live=true;o->cm->data.group=group;
    manager.objList.insert(o);manager.androidObjectGroups.insert(manager.colliList,group,o);
    lua_newtable(L);lua_pushinteger(L,id);lua_rawseti(L,-2,2);lua_pushinteger(L,id);lua_setfield(L,-2,"slot");
    lua_pushinteger(L,o->uid);lua_setfield(L,-2,"birth");
    manager.GetObjectTable(L);lua_pushvalue(L,-2);lua_rawseti(L,-2,(int)id+1);lua_pop(L,1);return 1;
}
static int remove(lua_State* L){retire(L,manager.pool.atLua(luaL_checkinteger(L,1)));return 0;}
static int move(lua_State* L){auto* o=manager.pool.atLua(luaL_checkinteger(L,1));int group=luaL_checkinteger(L,2);
    luaL_argcheck(L,o&&o->live,1,"slot");luaL_argcheck(L,group>=0&&group<16,2,"group");
    manager.androidObjectGroups.erase(manager.colliList,o->cm->data.group,o);o->cm->data.group=group;
    manager.androidObjectGroups.insert(manager.colliList,group,o);return 0;}
static int reset(lua_State* L){for(auto& o:manager.pool.objects)retire(L,&o);manager.serial=0;errors.clear();return 0;}
static int lastErrors(lua_State* L){lua_createtable(L,(int)errors.size(),0);for(std::size_t i=0;i<errors.size();++i){
    lua_pushlstring(L,errors[i].data(),errors[i].size());lua_rawseti(L,-2,(int)i+1);}return 1;}
extern "C" int luaopen_android_iteration_fixture(lua_State* L){
    lua_newtable(L);manager.reference=luaL_ref(L,LUA_REGISTRYINDEX);lua_newtable(L);
#define REGISTER(name,fn) lua_pushcfunction(L,fn);lua_setfield(L,-2,name)
    REGISTER("ObjList",native_ObjList);REGISTER("NextObject",native_NextObject);
    REGISTER("AndroidObjectIteration",native_AndroidObjectIteration);
    REGISTER("Create",create);REGISTER("Remove",remove);REGISTER("Move",move);REGISTER("Reset",reset);REGISTER("Errors",lastErrors);
#undef REGISTER
    return 1;
}
