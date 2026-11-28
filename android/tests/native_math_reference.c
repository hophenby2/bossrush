/* 仅供本机对照：复现锁定 LuaSTG-x 的 LW_Math.cpp 普通 C 入口及换算常量。 */
#include <windows.h>
#include <math.h>
typedef struct lua_State lua_State;
typedef int (__cdecl *LuaFunction)(lua_State*);
static double (__cdecl *checkNumber)(lua_State*,int);
static void (__cdecl *pushNumber)(lua_State*,double);
static void (__cdecl *createTable)(lua_State*,int,int);
static void (__cdecl *pushFunction)(lua_State*,LuaFunction,int);
static void (__cdecl *setField)(lua_State*,int,const char*);
#define TO_RAD ((double)0.0174532925f)
#define TO_DEG ((double)57.29577951f)
#define UNARY(name,expr) static int native_##name(lua_State* L) { \
    double x=checkNumber(L,1);pushNumber(L,(expr));return 1; }
UNARY(sin,sin(x*TO_RAD))
UNARY(cos,cos(x*TO_RAD))
UNARY(tan,tan(x*TO_RAD))
UNARY(asin,asin(x)*TO_DEG)
UNARY(acos,acos(x)*TO_DEG)
UNARY(atan,atan(x)*TO_DEG)
static int native_atan2(lua_State* L) {
    double y=checkNumber(L,1),x=checkNumber(L,2);
    pushNumber(L,atan2(y,x)*TO_DEG);return 1;
}
__declspec(dllexport) int luaopen_android_math_reference(lua_State* L) {
    HMODULE module=GetModuleHandleA("lua51.dll");
    if (!module) module=GetModuleHandleA(NULL);
    checkNumber=(void*)GetProcAddress(module,"luaL_checknumber");
    pushNumber=(void*)GetProcAddress(module,"lua_pushnumber");
    createTable=(void*)GetProcAddress(module,"lua_createtable");
    pushFunction=(void*)GetProcAddress(module,"lua_pushcclosure");
    setField=(void*)GetProcAddress(module,"lua_setfield");
    if (!checkNumber || !pushNumber || !createTable || !pushFunction || !setField) return 0;
    createTable(L,0,7);
#define REGISTER(name) pushFunction(L,native_##name,0);setField(L,-2,#name)
    REGISTER(sin);REGISTER(cos);REGISTER(tan);REGISTER(asin);REGISTER(acos);REGISTER(atan);REGISTER(atan2);
    return 1;
}
