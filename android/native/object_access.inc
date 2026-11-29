// 这里不调用 Lua API，也不保存弹体地址；每次按稳定的 luaID 找到当前物理槽。
// 供 LuaJIT FFI 编译对象属性访问，仍使用引擎原 setter 和单精度存储。
namespace {
double androidReadObjectNumber(void* context, uint32_t luaID, int property)
{
    auto& pool = static_cast<lstg::GameObjectManager*>(context)->androidObjectPool();
    auto* object = pool.atLua(luaID);
    if (!object) return 0; // Lua 包装只接受范围内的整数 ID。
    const auto id = object->id;
    switch (property) {
    case 1: return pool.x[id];
    case 2: return pool.y[id];
    case 3: return pool.vx[id];
    case 4: return pool.vy[id];
    case 5: return pool.ax[id];
    case 6: return pool.ay[id];
    case 7: return pool.rot[id] * LRAD2DEGREE_D;
    case 8: return pool.omega[id] * LRAD2DEGREE_D;
    case 9: return pool.hscale[id];
    case 10: return pool.vscale[id];
    case 11: return pool.dx[id];
    case 12: return pool.dy[id];
    case 13: return object->timer;
    case 14: return object->cm->getAniTimer();
    case 15: return object->hide;
    case 16: return object->bound;
    case 17: return pool.navi[id];
    case 18: return object->colli;
    }
    return 0;
}
void androidWriteObjectNumber(void* context, uint32_t luaID, int property, double value)
{
    auto& pool = static_cast<lstg::GameObjectManager*>(context)->androidObjectPool();
    auto* object = pool.atLua(luaID);
    if (!object) return;
    const auto id = object->id;
    switch (property) {
    case 1: object->cm->setX(value); break;
    case 2: object->cm->setY(value); break;
    case 3: pool.vx[id] = value; break;
    case 4: pool.vy[id] = value; break;
    case 5: pool.ax[id] = value; break;
    case 6: pool.ay[id] = value; break;
    case 7: object->cm->setRot(value * LDEGREE2RAD); break;
    case 8: pool.omega[id] = value * LDEGREE2RAD; break;
    case 9: object->cm->setHScale(value); break;
    case 10: object->cm->setVScale(value); break;
    case 15: object->hide = value != 0; break;
    case 16: object->bound = value != 0; break;
    case 17: pool.navi[id] = value != 0; break;
    case 18: object->colli = value != 0; break;
    }
}
int androidProjectObject(void* context, uint32_t luaID,
    double x, double y, double rotation, double sx, double sy, double a, double b,
    double layer, int group, int collidable)
{
    auto* manager = static_cast<lstg::GameObjectManager*>(context);
    auto* object = manager->androidObjectPool().atLua(luaID);
    if (!object || object->status == lstg::STATUS_FREE) return 0;
    if ((float)a*manager->getColliderScale()<0 || (float)b*manager->getColliderScale()<0) return 0;
    androidProjectBullet(*manager, object, x, y, rotation, sx, sy, a, b, layer, group, collidable != 0);
    return 1;
}
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidObjectAccess) {
    LPOOL.GetObjectTable(L);
    lua_pushlightuserdata(L, &LPOOL);
    lua_pushlightuserdata(L, reinterpret_cast<void*>(&androidReadObjectNumber));
    lua_pushlightuserdata(L, reinterpret_cast<void*>(&androidWriteObjectNumber));
    lua_pushlightuserdata(L, reinterpret_cast<void*>(&androidProjectObject));
    lua_pushinteger(L, LPOOL.androidObjectPool().capacity());
    return 6;
}
