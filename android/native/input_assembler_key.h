#pragma once
#include <cstdint>
namespace bossrush {
// IA只描述顶点布局和缓冲绑定，draw(info)单独接收数量、偏移及实例参数。
// 两种诊断模式分区，切换时保留本帧已录制命令引用的IA直到原来的帧末回收。
inline std::uint64_t inputAssemblerKey(std::uint32_t bindings, std::uint32_t draw,
                                      bool reuseBindings) {
    return reuseBindings ? (std::uint64_t(1)<<32)|bindings
                         : std::uint32_t(bindings+draw);
}
}
