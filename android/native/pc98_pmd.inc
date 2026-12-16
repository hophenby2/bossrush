// 三作共用的原PMD -> YMFM -> 48kHz PCM边界；游戏声音策略由各作Lua所有。
#include "pmd_resident.hpp"
#ifndef BOSSRUSH_PMD_SOURCE
#include "Audio/AudioSource.h"
#endif
#include <unordered_map>
#include <stdexcept>
namespace bossrush_pc98 {
namespace pmd=th04::portable::pmd;
namespace sound=th04::portable::sound;
struct Stream {
    sound::ResidentPmd resident{sound::PmdProfile{}};
#ifdef BOSSRUSH_PMD_SOURCE
    std::unique_ptr<BOSSRUSH_PMD_SOURCE> source;
    explicit Stream(bool audible) {
        if (audible) source=std::make_unique<BOSSRUSH_PMD_SOURCE>();
    }
#else
    audio::Source* source=nullptr;
    explicit Stream(bool audible) {
        if(audible){source=audio::Source::create(48000,16,2,8);if(!source)throw std::runtime_error("PC98 PCM source creation failed");source->retain();}
    }
    ~Stream(){if(source){source->stop();source->release();}}
#endif
    std::vector<pmd::StereoSample> pending;
    uint64_t samples=0,nonzero=0,queued=0,hash=1469598103934665603ull;
    void load(const char* data,size_t size,bool effects) {
        const pmd::Bytes bytes(data,data+size);
        if(!effects)resident.command(0x100);
        resident.consume({sound::Kind::open,0,0,"runtime"},[&](const std::string&){return std::optional<pmd::Bytes>(bytes);});
        resident.command(effects?0xb00:0x600);resident.consume({sound::Kind::read,0x5000},{});resident.consume({sound::Kind::close},{});
    }
    std::vector<pmd::StereoSample> advance(uint64_t ns, bool enqueue=true) {
        auto pcm=resident.advance(ns);samples+=pcm.size();
        for(const auto sample:pcm){if(sample.left||sample.right)++nonzero;hash=(hash^uint16_t(sample.left))*1099511628211ull;hash=(hash^uint16_t(sample.right))*1099511628211ull;}
        // 调度中断后的历史区间仍完整驱动PMD，只把最新区间送到实时设备。
        if(source && enqueue){
            pending.insert(pending.end(),pcm.begin(),pcm.end());
            if(pending.size()>=960 && source->getFreeBufferCount()>0){
                if(!source->queueData(pending.data(),pending.size()*sizeof(pmd::StereoSample),48000,16,2))throw std::runtime_error("PC98 PCM queue failed");
                queued+=pending.size();pending.clear();
#ifndef BOSSRUSH_PMD_SOURCE
                if(!source->isPlaying()&&!source->play())throw std::runtime_error("PC98 PCM playback failed");
#endif
            }
            if(pending.size()>96000)throw std::runtime_error("PC98 PCM device stalled");
        }
        return pcm;
    }
};
static uint32_t serial=0;
static std::unordered_map<uint32_t,std::unique_ptr<Stream>> streams;
static Stream& get(lua_State* L){const auto id=uint32_t(luaL_checkinteger(L,1));const auto at=streams.find(id);if(at==streams.end())throw std::runtime_error("PC98 PCM owner was released");return *at->second;}
template<class F>static int protect(lua_State* L,F&& work){try{return work();}catch(const std::exception& error){lua_pushnil(L);lua_pushstring(L,error.what());return 2;}}
}
LUA_REGISTER_FUNC_DEF(lstg, PC98PmdCreate){return bossrush_pc98::protect(L,[&](){auto stream=std::make_unique<bossrush_pc98::Stream>(lua_toboolean(L,1));const auto id=++bossrush_pc98::serial;bossrush_pc98::streams.emplace(id,std::move(stream));lua_pushinteger(L,id);return 1;});}
LUA_REGISTER_FUNC_DEF(lstg, PC98PmdLoad){return bossrush_pc98::protect(L,[&](){size_t size=0;const char* data=luaL_checklstring(L,2,&size);bossrush_pc98::get(L).load(data,size,lua_toboolean(L,3));lua_pushboolean(L,1);return 1;});}
LUA_REGISTER_FUNC_DEF(lstg, PC98PmdCommand){return bossrush_pc98::protect(L,[&](){auto& stream=bossrush_pc98::get(L);lua_pushinteger(L,stream.resident.command(uint16_t(luaL_checkinteger(L,2))));return 1;});}
LUA_REGISTER_FUNC_DEF(lstg, PC98PmdAdvance){return bossrush_pc98::protect(L,[&](){const auto ns=luaL_checknumber(L,2);if(ns<0||ns>1000000000)throw std::invalid_argument("PC98 PCM elapsed time outside one-second service window");const bool enqueue=lua_isnoneornil(L,4)||lua_toboolean(L,4);const auto pcm=bossrush_pc98::get(L).advance(uint64_t(ns),enqueue);if(lua_toboolean(L,3))lua_pushlstring(L,reinterpret_cast<const char*>(pcm.data()),pcm.size()*sizeof(bossrush_pc98::pmd::StereoSample));else lua_pushboolean(L,1);return 1;});}
LUA_REGISTER_FUNC_DEF(lstg, PC98PmdStats){return bossrush_pc98::protect(L,[&](){const auto& s=bossrush_pc98::get(L);lua_newtable(L);auto put=[&](const char*name,double value){lua_pushnumber(L,value);lua_setfield(L,-2,name);};put("samples",s.samples);put("nonzero",s.nonzero);put("queued",s.queued);put("pending",s.pending.size());put("cycles",s.resident.player().pcm().cycles());put("interrupts",s.resident.player().player().interrupts());put("playing",s.source&&s.source->isPlaying());char hash[17];snprintf(hash,sizeof(hash),"%016llx",(unsigned long long)s.hash);lua_pushstring(L,hash);lua_setfield(L,-2,"pcm_hash");return 1;});}
LUA_REGISTER_FUNC_DEF(lstg, PC98PmdClose){const auto id=uint32_t(luaL_checkinteger(L,1));bossrush_pc98::streams.erase(id);return 0;}
