// 仅供本机接口对照：真实 Lua C 元方法、正式 FFI 内核，组件用最小存储桩替代。
#include <cstdint>
#include <cstring>
#include <array>
#include <string>
#include <unordered_map>
#include <memory>
#include <set>
#include <cmath>
#include <cstdio>
#include "source_draw_order.h"
extern "C" {
#include "lua.h"
#include "lauxlib.h"
}
constexpr auto LRAD2DEGREE_D=57.295779513082320876;
constexpr auto LDEGREE2RAD=0.0174532925f;
constexpr int capacity=4096;
enum class XColliderType { Circle, Ellipse };
namespace cocos2d {
struct Color4B { uint8_t r=0,g=0,b=0,a=255;Color4B()=default;
    Color4B(uint8_t r,uint8_t g,uint8_t b,uint8_t a):r(r),g(g),b(b),a(a){} };
struct Vertex { Color4B colors;float u=0,v=0; };
struct V3F_C4B_T2F_Quad { Vertex tl,tr,bl,br; };
}
namespace lstg {
enum GAMEOBJECTSTATUS { STATUS_FREE, STATUS_DEFAULT };
enum class ResourceType { Sprite, Animation };
struct Resource { std::string name;ResourceType kind=ResourceType::Sprite;
    ResourceType getType()const{return kind;}const std::string& getName()const{return name;} };
struct ResSprite:Resource { int id=0;cocos2d::V3F_C4B_T2F_Quad quad;
    auto getVertex()const{return quad;}ResSprite* getSprite(){return this;} };
static ResSprite* fixtureSprite(const char* name){
    static std::unordered_map<std::string,std::unique_ptr<ResSprite>> sprites;
    auto& p=sprites[name];if(!p){p=std::make_unique<ResSprite>();p->name=name;p->id=(int)sprites.size();
        p->quad.tl.u=.125f;p->quad.tr.u=.875f;p->quad.bl.v=.25f;p->quad.br.v=.75f;}
    return p.get();
}
struct RenderMode { int id=0;static RenderMode* getByName(const char* s){
    static RenderMode normal{0},add{1};return !strcmp(s,"")?&normal:!strcmp(s,"mul+add")?&add:nullptr;} };
struct XRenderer {
    std::array<float,20> last{};size_t calls=0,modeChanges=0;int mode=-1;
    size_t visibleCalls=0,emptyCalls=0;bool capture=false;uint64_t visibleHash=14695981039346656037ull;
    void hashBytes(const void* data,size_t size){const auto* p=static_cast<const uint8_t*>(data);
        for(size_t i=0;i<size;++i){visibleHash^=p[i];visibleHash*=1099511628211ull;}}
    static XRenderer* getInstance(){static XRenderer instance;return &instance;}
    void updateRenderMode(RenderMode* m){if(mode!=m->id){++modeChanges;mode=m->id;}}
    void render(ResSprite* s,const cocos2d::V3F_C4B_T2F_Quad* q,float x,float y,float rot,float hs,float vs,float z){
        ++calls;last={(float)s->id,(float)mode,x,y,rot,hs,vs,z,(float)q->tl.colors.a,(float)q->tl.colors.r,
            (float)q->tl.colors.g,(float)q->tl.colors.b,q->tl.u,q->tl.v,q->tr.u,q->tr.v,q->bl.u,q->bl.v,q->br.u,q->br.v};
        if(hs==0||vs==0||(q->tl.colors.a==0&&q->tr.colors.a==0&&q->bl.colors.a==0&&q->br.colors.a==0)){++emptyCalls;return;}
        ++visibleCalls;
        // 只比较可见提交；资源创建顺序产生的夹具编号不属于实际绘制参数。
        if(capture){hashBytes(s->name.c_str(),s->name.size()+1);hashBytes(last.data()+1,(last.size()-1)*sizeof(float));}
    }
};
struct GameObjectPool;
struct Collider { float a=0,b=0;int group=0;XColliderType type=XColliderType::Circle; };
struct Component {
    GameObjectPool* pool;size_t luaID;int ani=0,dirty=0;Collider collider;
    void setX(float);void setY(float);void setRot(float);void setHScale(float);void setVScale(float);
    int getAniTimer() const {return ani;}void setAniTimer(int v){ani=v;}
    Collider* getDataColli(){return &collider;}void updateColli(){}
};
struct GameObject { size_t id=0,luaID=0;Component* cm;lua_Integer timer=0;double layer=0;
    bool hide=false,bound=false,colli=false;GAMEOBJECTSTATUS status=STATUS_FREE;Resource* res=nullptr;uint64_t uid=0; };
struct GameObjectPool {
    std::array<float,capacity> x{},y{},vx{},vy{},ax{},ay{},rot{},omega{},hscale{},vscale{},dx{},dy{};
    std::array<bool,capacity> navi{};std::array<GameObject,capacity> objects;std::array<Component,capacity> components;
    std::array<GameObject*,capacity> physical;size_t count=0;uint64_t nextUid=0;
    GameObjectPool(){for(int i=0;i<::capacity;++i){objects[i].id=objects[i].luaID=i;objects[i].cm=&components[i];
        components[i].pool=this;components[i].luaID=i;physical[i]=&objects[i];}}
    GameObject* atLua(size_t i){return i<::capacity?&objects[i]:nullptr;}
    size_t capacity()const{return ::capacity;}
    void make(size_t i){auto* o=atLua(i);o->id=count;physical[count++]=o;o->status=STATUS_DEFAULT;
        o->uid=nextUid++;bossrush::sourceDrawOrders[i]={};
        const auto j=o->id;x[j]=y[j]=vx[j]=vy[j]=ax[j]=ay[j]=rot[j]=omega[j]=dx[j]=dy[j]=0;
        hscale[j]=vscale[j]=1;navi[j]=false;o->timer=0;o->layer=0;o->hide=o->bound=o->colli=false;o->res=nullptr;}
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
    struct LessRender { bool operator()(GameObject* a,GameObject* b)const{
        if(a->layer!=b->layer)return a->layer<b->layer;
        return bossrush::sourceDrawBefore((uint32_t)a->luaID,a->uid,(uint32_t)b->luaID,b->uid);
    }};
    GameObjectPool pool;int reference=LUA_NOREF;float scale=1,imageScale=1;
    std::set<GameObject*,LessRender> renderList;
    GameObjectPool& androidObjectPool(){return pool;}
    float getColliderScale(){return scale;}
    float getImageScale(){return imageScale;}
    void androidSpriteTransform(GameObject* p,lua_Number& x,lua_Number& y,lua_Number& rot,lua_Number& hs,lua_Number& vs){
        const auto i=p->id;x=pool.x[i];y=pool.y[i];rot=pool.rot[i]*LRAD2DEGREE_D;hs=pool.hscale[i];vs=pool.vscale[i];}
    void androidZeroVelocity(GameObject* o){pool.vx[o->id]=pool.vy[o->id]=0;}
    void setObjectLayer(GameObject* o,double v){if(o->layer==v)return;renderList.erase(o);o->layer=v;renderList.insert(o);}
    void setObjectGroup(GameObject* o,lua_Integer v){o->cm->collider.group=(int)v;}
    int GetObjectTable(lua_State* L){lua_rawgeti(L,LUA_REGISTRYINDEX,reference);return 1;}
    void androidSetSourceDrawOrder(GameObject* p,uint64_t anchor,uint64_t group,int layer,int blend,int64_t serial,bool reverse);
    uint64_t androidSourceDrawAnchor()const{return pool.nextUid+1;}
};
}
using namespace lstg;
static GameObjectManager manager;
#define LPOOL manager
#define LUA_REGISTER_FUNC_DEF(ns,name) static int native_##name(lua_State* L)
#define LGOBJ_MAXCNT capacity
#include "selected_properties.inc"
namespace lstg { using ::GameObjectProperty;using ::GameObjectPropertyHash; }
#include "project_kernel.inc"
#include "render_kernel.inc"
#include "source_order_methods.inc"
static GameObject* getObject(lua_State* L,int index){lua_rawgeti(L,index,2);const auto id=(size_t)lua_tonumber(L,-1);lua_pop(L,1);return manager.pool.atLua(id);}
namespace lua {
static ResSprite* toResSprite(lua_State* L,int index){return static_cast<ResSprite*>(lua_touserdata(L,index));}
static bool luaval_to_GameObject(lua_State* L,int index,GameObject** out){
    if(!lua_istable(L,index))return false;lua_rawgeti(L,index,2);const bool numeric=lua_isnumber(L,-1)!=0;lua_pop(L,1);
    if(!numeric)return false;auto* p=getObject(L,index);
    if(!p||p->status==STATUS_FREE)return false;*out=p;return true;}
}
#include "object_access.inc"
#include "old_render_entry.inc"
static int oldGet(lua_State* L){auto* p=getObject(L,1);if(!p)return luaL_error(L,"invalid object");
    auto& pool=manager.pool;const auto id=p->id;const auto cm=p->cm;const auto key=luaL_checkstring(L,2);
    if(!strcmp(key,"x")){lua_pushnumber(L,pool.x[id]);return 1;}
    if(!strcmp(key,"y")){lua_pushnumber(L,pool.y[id]);return 1;}
    if(!strcmp(key,"layer")){lua_pushnumber(L,p->layer);return 1;}
    if(!strcmp(key,"img")){if(p->res)lua_pushstring(L,p->res->getName().c_str());else lua_pushnil(L);return 1;}
    switch(GameObjectPropertyHash(key)){
#include "old_get_cases.inc"
    default:lua_pushnil(L);break;}return 1;}
static int oldSet(lua_State* L){auto* p=getObject(L,1);if(!p)return luaL_error(L,"invalid object");
    auto& pool=manager.pool;const auto id=p->id;const auto cm=p->cm;const auto key=luaL_checkstring(L,2);
    if(!strcmp(key,"x")){cm->setX(luaL_checknumber(L,3));return 0;}
    if(!strcmp(key,"y")){cm->setY(luaL_checknumber(L,3));return 0;}
    if(!strcmp(key,"layer")){manager.setObjectLayer(p,luaL_checknumber(L,3));return 0;}
    if(!strcmp(key,"img")){p->res=fixtureSprite(luaL_checkstring(L,3));return 0;}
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
    if(!o||o->status!=STATUS_FREE)return luaL_error(L,"invalid fixture allocation");manager.pool.make(id);manager.renderList.insert(o);
    const bool provided=lua_istable(L,2);
    manager.GetObjectTable(L);const auto table=lua_gettop(L);
    if(provided)lua_pushvalue(L,2);else lua_newtable(L);
    lua_pushinteger(L,id);lua_rawseti(L,-2,2);
    lua_getfield(L,table,"mt");lua_setmetatable(L,-2);lua_pushvalue(L,-1);lua_rawseti(L,table,id+1);return 1;}
static int retireObject(lua_State* L){auto* o=getObject(L,1);if(!o||o->status==STATUS_FREE)return luaL_error(L,"invalid retirement");
    manager.GetObjectTable(L);lua_pushnil(L);lua_rawseti(L,-2,(int)o->luaID+1);manager.renderList.erase(o);manager.pool.retire(o->luaID);return 0;}
static int setScale(lua_State* L){manager.scale=(float)luaL_checknumber(L,1);return 0;}
static int colliderShape(lua_State* L){auto* o=getObject(L,1);if(!o)return luaL_error(L,"invalid object");
    lua_pushstring(L,o->cm->getDataColli()->type==XColliderType::Ellipse?"ellipse":"circle");return 1;}
static int setImageScale(lua_State* L){manager.imageScale=(float)luaL_checknumber(L,1);return 0;}
static int findSprite(lua_State* L){lua_pushlightuserdata(L,fixtureSprite(luaL_checkstring(L,1)));return 1;}
static int lastDraw(lua_State* L){const auto& values=XRenderer::getInstance()->last;lua_createtable(L,(int)values.size(),0);
    for(int i=0;i<(int)values.size();++i){lua_pushnumber(L,values[i]);lua_rawseti(L,-2,i+1);}return 1;}
static int drawCount(lua_State* L){lua_pushinteger(L,XRenderer::getInstance()->calls);return 1;}
static int modeChanges(lua_State* L){lua_pushinteger(L,XRenderer::getInstance()->modeChanges);return 1;}
static int captureDraws(lua_State* L){XRenderer::getInstance()->capture=lua_toboolean(L,1)!=0;return 0;}
static int drawSummary(lua_State* L){const auto* r=XRenderer::getInstance();char hash[17];
    std::snprintf(hash,sizeof(hash),"%016llx",static_cast<unsigned long long>(r->visibleHash));
    lua_pushinteger(L,r->visibleCalls);lua_pushinteger(L,r->emptyCalls);lua_pushstring(L,hash);return 3;}
static int renderOrder(lua_State* L){manager.GetObjectTable(L);const auto source=lua_gettop(L);lua_createtable(L,(int)manager.renderList.size(),0);
    int index=1;for(auto* o:manager.renderList){lua_rawgeti(L,source,(int)o->luaID+1);lua_rawseti(L,-2,index++);}return 1;}
extern "C" __declspec(dllexport) int luaopen_android_object_fixture(lua_State* L){
    lua_newtable(L);const auto objects=lua_gettop(L);lua_newtable(L);
    lua_pushcfunction(L,oldGet);lua_setfield(L,-2,"__index");lua_pushcfunction(L,oldSet);lua_setfield(L,-2,"__newindex");
    lua_setfield(L,objects,"mt");manager.reference=luaL_ref(L,LUA_REGISTRYINDEX);
    lua_newtable(L);
#define REGISTER(key,fn) lua_pushcfunction(L,fn);lua_setfield(L,-2,key)
    REGISTER("GetAttr",oldGet);REGISTER("SetAttr",oldSet);REGISTER("IsValid",oldValid);
    REGISTER("AndroidObjectAccess",native_AndroidObjectAccess);REGISTER("AndroidProjectBullet",oldProject);
    REGISTER("MakeObject",makeObject);REGISTER("Retire",retireObject);REGISTER("SetScale",setScale);
    REGISTER("ColliderShape",colliderShape);
    REGISTER("SetImageScale",setImageScale);REGISTER("FindSprite",findSprite);REGISTER("LastDraw",lastDraw);
    REGISTER("DrawCount",drawCount);REGISTER("AndroidRenderObjectSprite",native_AndroidRenderObjectSprite);
    REGISTER("SetSourceDrawOrder",native_SetSourceDrawOrder);REGISTER("RenderOrder",renderOrder);REGISTER("ModeChanges",modeChanges);
    REGISTER("CreateSourceDrawGroup",native_CreateSourceDrawGroup);
    REGISTER("CaptureDraws",captureDraws);REGISTER("DrawSummary",drawSummary);
#undef REGISTER
    const auto api=lua_gettop(L);manager.GetObjectTable(L);lua_getfield(L,-1,"mt");
    lua_getfield(L,api,"GetAttr");lua_setfield(L,-2,"__index");
    lua_getfield(L,api,"SetAttr");lua_setfield(L,-2,"__newindex");lua_pop(L,2);
    return 1;
}
