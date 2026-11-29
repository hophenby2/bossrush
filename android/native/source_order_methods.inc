// BossRushSourceOrderBegin
void lstg::GameObjectManager::androidSetSourceDrawOrder(GameObject* p,uint64_t anchor,uint64_t group,int layer,int blend,int64_t serial,bool reverse)
{
    const bossrush::SourceDrawOrder next{static_cast<uint64_t>(p->uid),anchor,group,reverse?-serial:serial,layer,blend};
    auto& current=bossrush::sourceDrawOrders[p->luaID];
    if(!bossrush::sameSourceDrawOrder(current,next)) {
        // 键改变之前移出有序容器，不能带着新键 erase 旧节点。
        renderList.erase(p);current=next;renderList.insert(p);
    }
}
// BossRushSourceOrderEnd
