// 两个引擎共用的原作弹体绘制键。仅影响渲染链表，不改变更新/碰撞次序。
#pragma once
#include <cstdint>
namespace bossrush {
struct SourceDrawOrder {
    uint64_t owner=0,anchor=0,group=0;
    int64_t serial=0;
    int32_t layer=0,blend=0;
};
extern SourceDrawOrder sourceDrawOrders[];
extern uint64_t sourceDrawGroupSerial;
inline bool sameSourceDrawOrder(const SourceDrawOrder& a,const SourceDrawOrder& b) {
    return a.owner==b.owner && a.anchor==b.anchor && a.group==b.group && a.serial==b.serial && a.layer==b.layer && a.blend==b.blend;
}
inline bool sourceDrawBefore(uint32_t ai,uint64_t au,uint32_t bi,uint64_t bu) {
    const auto& a=sourceDrawOrders[ai];const auto& b=sourceDrawOrders[bi];
    const bool av=a.owner==au && a.anchor!=0,bv=b.owner==bu && b.anchor!=0;
    const auto aa=av?a.anchor:au+1,ba=bv?b.anchor:bu+1;
    if(aa!=ba)return aa<ba;
    if(av!=bv)return av>bv;
    if(av) {
        if(a.group!=b.group)return a.group<b.group;
        if(a.layer!=b.layer)return a.layer<b.layer;
        if(a.blend!=b.blend)return a.blend<b.blend;
        if(a.serial!=b.serial)return a.serial<b.serial;
    }
    return au<bu;
}
}
