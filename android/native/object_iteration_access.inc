// 仅将原来的NextObject调用接到有类型的FFI入口；不保存下一对象或集合快照。
namespace {
int androidAdvanceObject(void* context, int group, int id)
{
    return static_cast<lstg::GameObjectManager*>(context)->NextObject(group, id);
}
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidObjectIteration) {
    LPOOL.GetObjectTable(L);
    lua_pushlightuserdata(L, &LPOOL);
    lua_pushlightuserdata(L, reinterpret_cast<void*>(&androidAdvanceObject));
    return 3;
}
