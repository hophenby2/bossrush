// 使用正式节点索引，对照原std::set查找；涵盖嵌套遍历、切组、删除及复用。
#include "object_iteration.h"
#include <algorithm>
#include <cassert>
#include <cstdint>
#include <iostream>
#include <random>
#include <set>
#include <vector>
struct Object { std::size_t luaID;std::uint64_t uid;int group;bool live; };
struct Less { bool operator()(Object* a,Object* b)const{return a->uid<b->uid;} };
using Groups=std::array<std::set<Object*,Less>,16>;
struct World {
    Groups groups;
    bossrush::ObjectGroupIndex<Groups,2048> index;
    std::array<Object,2048> objects{};
    std::uint64_t uid=0;
    World(){for(std::size_t i=0;i<objects.size();++i)objects[i].luaID=i;}
    void remove(Object* o){if(o->live){index.erase(groups,o->group,o);o->live=false;}}
    void create(std::size_t id,int group){auto* o=&objects[id];remove(o);o->uid=uid++;o->live=true;o->group=group;index.insert(groups,group,o);}
    void move(Object* o,int group){index.erase(groups,o->group,o);o->group=group;index.insert(groups,group,o);}
    int next(int group,int id,bool indexed){
        auto* o=&objects[id];if(!o->live||o->group!=group)return -1;
        auto it=indexed?index.find(groups,group,o):groups[group].find(o);
        if(it==groups[group].end()||++it==groups[group].end())return -1;
        return static_cast<int>((*it)->luaID);
    }
    void verify(){
        for(int g=0;g<16;++g)for(auto* o:groups[g]){
            assert(index.find(groups,g,o)==groups[g].find(o));
            assert(next(g,o->luaID,true)==next(g,o->luaID,false));
            // 嵌套的另一组查询不能覆盖外层游标。
            for(int h=0;h<16;++h)if(!groups[h].empty()){
                auto* p=*groups[h].begin();assert(next(h,p->luaID,true)==next(h,p->luaID,false));
            }
        }
    }
};
std::vector<int> trace(bool indexed,int operation){
    World w;for(int i=0;i<20;++i)w.create(i,12);
    std::vector<int> out;int id=0;
    while(id>=0){
        // 与引擎一样：在Lua回调之前取下一ID，回调后仍使用该ID。
        const int next=w.next(12,id,indexed);out.push_back(id);
        if(id==2){
            if(operation==0)w.remove(&w.objects[id]);
            if(operation==1)w.create(50,12);
            if(operation==2)w.move(&w.objects[3],5);
            if(operation==3){w.remove(&w.objects[3]);w.create(3,12);}
        }
        id=next;
    }
    return out;
}
int main(){
    World w;std::mt19937 rng(20261130);
    for(int step=0;step<12000;++step){
        const auto id=rng()%w.objects.size();auto* o=&w.objects[id];
        if(step%101==0)w.index.enabled=!w.index.enabled;
        if(!o->live||rng()%3==0)w.create(id,rng()%16);
        else if(rng()%2)w.remove(o);else w.move(o,rng()%16);
        if(step%71==0)w.verify();
    }
    w.index.enabled=true;w.verify();
    for(auto& o:w.objects)w.remove(&o);
    for(int i=0;i<1000;++i)w.create(i,12);
    w.verify();
    for(int mode=0;mode<4;++mode)assert(trace(false,mode)==trace(true,mode));
    std::cout<<"PASS 原生分组节点索引：12000次操作、嵌套、运行时开关、清池复用及回调内变更顺序\n";
}
