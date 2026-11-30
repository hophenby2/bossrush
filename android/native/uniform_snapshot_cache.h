#pragma once
#include <algorithm>
#include <array>
#include <cstdint>
#include <cstring>
#include <unordered_map>
#include <vector>

namespace bossrush {
// 快照创建后不可修改，不能让后一次draw覆盖前一次录制命令的uniform。
// Handle须持有强引用；BufferGFX另持有最近一次快照，保护描述符中的裸指针。
template<class Handle> class UniformSnapshotCache {
public:
    using Signature=std::array<std::uint32_t,5>;
    struct Stats {std::uint64_t lookups=0,hits=0,created=0,ownUploads=0,peakEntries=0,peakBytes=0;};
    bool profiling=false;
    Stats stats;
    void beginFrame(){++frame;}
    void endFrame(){
        for(auto it=entries.begin();it!=entries.end();){
            if(it->second.frame!=frame){bytes-=it->second.data.size();it=entries.erase(it);}
            else ++it;
        }
    }
    void clear(){entries.clear();bytes=0;}
    void ownUpload(){if(profiling)++stats.ownUploads;}
    void resetStats(bool enabled){stats={};profiling=enabled;}
    template<class Create> Handle get(const Signature& signature,std::uint32_t hash,
                                     const void* data,std::size_t size,Create create){
        if(profiling)++stats.lookups;
        const auto key=(std::uint64_t(size)<<32)|hash;
        const auto range=entries.equal_range(key);
        for(auto it=range.first;it!=range.second;++it){
            auto& entry=it->second;
            if(entry.signature==signature && !std::memcmp(entry.data.data(),data,size)){
                entry.frame=frame;if(profiling)++stats.hits;return entry.handle;
            }
        }
        // 异常大的动态uniform或过多独有值走原路径，不让内容缓存无限增长。
        if(!size || size>16384 || entries.size()>=4096 || bytes+size>4*1024*1024)return {};
        Handle handle=create();if(!handle)return {};
        const auto* first=static_cast<const unsigned char*>(data);
        entries.emplace(key,Entry{signature,{first,first+size},handle,frame});bytes+=size;
        if(profiling){
            ++stats.created;
            stats.peakEntries=std::max(stats.peakEntries,std::uint64_t(entries.size()));
            stats.peakBytes=std::max(stats.peakBytes,std::uint64_t(bytes));
        }
        return handle;
    }
private:
    struct Entry {Signature signature;std::vector<unsigned char> data;Handle handle;std::uint64_t frame;};
    std::unordered_multimap<std::uint64_t,Entry> entries;
    std::size_t bytes=0;
    std::uint64_t frame=0;
};
}
