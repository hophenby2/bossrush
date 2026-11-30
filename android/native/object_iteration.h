#pragma once
#include <array>
#include <cstddef>

namespace bossrush {
// std::set插入/删除其他节点不会使当前节点的迭代器失效。
// 只保存集合节点，不缓存下一对象，保留回调内新增、切组和回收的实时顺序。
template<class Groups, std::size_t Capacity>
class ObjectGroupIndex {
    using Iterator = typename Groups::value_type::iterator;
    using Pointer = typename Groups::value_type::value_type;
    std::array<Iterator, Capacity> positions;
    std::array<std::size_t, Capacity> groupOf{};
    std::array<bool, Capacity> present{};
public:
    bool enabled = true;
    void insert(Groups& groups, std::size_t group, Pointer object) {
        positions[object->luaID] = groups[group].insert(object).first;
        groupOf[object->luaID] = group;
        present[object->luaID] = true;
    }
    void erase(Groups& groups, std::size_t group, Pointer object) {
        groups[group].erase(object);
        if (present[object->luaID] && groupOf[object->luaID] == group)
            present[object->luaID] = false;
    }
    Iterator find(Groups& groups, std::size_t group, Pointer object) const {
        const auto id = object->luaID;
        if (enabled && present[id] && groupOf[id] == group)
            return positions[id];
        return groups[group].find(object);
    }
};
}
