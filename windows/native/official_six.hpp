#pragma once
// 此头与 source_model_mesh.hpp 一起编入官方 Sub 的 LW_Renderer.cpp。
#include "backend/AudioEngineXAudio2.hpp"
#include "six_audio.hpp"
#include "six_graphics.hpp"
#include <chrono>
#include <string_view>

namespace luastg::six {
struct Sound final : core::IAudioEngineEventListener {
    core::SmartReference<core::IAudioEngine> engine{LAPP.getAudioEngine()};
    std::vector<int16_t> pcm;
    Voice voice;
    UINT32 rate=48000;
    float volume=0,pan=0;
    bool looping=false;

    Sound() { engine->addEventListener(this); }
    ~Sound() { engine->removeEventListener(this); }
    void onAudioEngineDestroy() override { voice.close(); }
    void onAudioEngineCreate() override {
        if (looping) play(volume,pan,true);
    }
    void open(core::AudioMixingChannel channel) {
        auto* device=static_cast<core::AudioEngineXAudio2*>(engine.get());
        voice.open(device->getFactory(),device->getChannel(channel),rate);
    }
    void load(const char* path) {
        core::SmartReference<core::IAudioDecoder> decoder;
        if (!core::IAudioDecoder::create(std::string_view(path),decoder.put()))
            throw std::runtime_error(std::string("无法读取原作音效 ")+path);
        auto channels=decoder->getChannelCount();
        auto frames=decoder->getFrameCount();
        if ((channels!=1 && channels!=2) || decoder->getSampleSize()!=2 || !frames || frames>XAUDIO2_MAX_BUFFER_BYTES/4)
            throw std::runtime_error("原作音效 PCM 格式错误");
        rate=decoder->getSampleRate();
        pcm.resize(size_t(frames)*2);
        uint32_t read=0;
        if (!decoder->read(frames,pcm.data(),&read) || !read || read>frames)
            throw std::runtime_error(std::string("无法解码原作音效 ")+path);
        pcm.resize(size_t(read)*2);
        // 单声道复制到左右，立体声保留原有采样。用同一条 voice 保证两侧同时起播和循环。
        if (channels==1) for (size_t i=read;i>0;--i) {
            auto sample=pcm[i-1];
            pcm[i*2-2]=pcm[i*2-1]=sample;
        }
    }
    void play(float db,float position,bool loop) {
        open(core::AudioMixingChannel::sound_effect);
        volume=db;pan=position;looping=loop;
        voice.playEffect(pcm,db,pan,loop);
    }
    void stop() { looping=false;voice.close(); }
    bool isPlaying() const { return voice.isPlaying(); }
    size_t getFreeBufferCount() const { return voice.getFreeBufferCount(); }
    bool queueData(const void* data,size_t bytes,int hz,int bits,int channels) {
        if (hz!=48000 || bits!=16 || channels!=2) return false;
        open(core::AudioMixingChannel::music);
        return voice.queue(data,bytes);
    }
};
}

#define BOSSRUSH_PMD_SOURCE luastg::six::Sound
#define LUA_REGISTER_FUNC_DEF(scope,name) static int name(lua_State* L)
#include "../../android/native/pc98_pmd.inc"
#undef LUA_REGISTER_FUNC_DEF
#undef BOSSRUSH_PMD_SOURCE

namespace luastg::six {
template<class Work> static int protect(lua_State* L,Work work) {
    try { return work(); }
    catch (const std::exception& e) { lua_pushstring(L,e.what()); }
    return lua_error(L);
}
template<class T> struct Handle {
    static T* get(lua_State* L) {
        auto** p=static_cast<T**>(luaL_checkudata(L,1,T::name));
        if (!*p) luaL_error(L,"原作资源已释放");
        return *p;
    }
    static int close(lua_State* L) {
        auto** p=static_cast<T**>(luaL_checkudata(L,1,T::name));
        delete *p;*p=nullptr;return 0;
    }
    static T* create(lua_State* L) {
        auto** p=static_cast<T**>(lua_newuserdata(L,sizeof(T*)));*p=nullptr;
        if (luaL_newmetatable(L,T::name)) {
            lua_pushcfunction(L,close);lua_setfield(L,-2,"__gc");
        }
        lua_setmetatable(L,-2);
        *p=new T;return *p;
    }
};
struct Effect { static constexpr const char* name="BossRush.Effect"; Sound sound; };
struct Surface : Pixels { static constexpr const char* name="BossRush.Pixels"; };
static int createSound(lua_State* L) {
    const char* path=luaL_checkstring(L,1);
    return protect(L,[&]{ Handle<Effect>::create(L)->sound.load(path);return 1; });
}
static int playSound(lua_State* L) {
    auto& s=Handle<Effect>::get(L)->sound;
    float db=float(luaL_checknumber(L,2)),pan=float(luaL_checknumber(L,3));
    bool loop=lua_toboolean(L,4)!=0;
    return protect(L,[&]{ s.play(db,pan,loop);return 0; });
}
static int stopSound(lua_State* L) { Handle<Effect>::get(L)->sound.stop();return 0; }
static int panSound(lua_State* L) {
    auto& s=Handle<Effect>::get(L)->sound;
    s.pan=float(luaL_checknumber(L,2));
    return protect(L,[&]{ s.voice.mix(s.volume,s.pan);return 0; });
}
static int isPlaying(lua_State* L) { lua_pushboolean(L,Handle<Effect>::get(L)->sound.isPlaying());return 1; }
static int clockSeconds(lua_State* L) {
    using namespace std::chrono;
    lua_pushnumber(L,duration<double>(steady_clock::now().time_since_epoch()).count());
    return 1;
}
static ID3D11Device* device() {
    return static_cast<ID3D11Device*>(LAPP.getGraphicsDevice()->getNativeDevice());
}
static ID3D11DeviceContext* context() {
    return static_cast<ID3D11DeviceContext*>(LAPP.getGraphicsDevice()->getCommandbuffer()->getNativeHandle());
}
static void submit(ID3D11ShaderResourceView* view,const Vertex* data,UINT count,D3D11_PRIMITIVE_TOPOLOGY topology,
                   int mode,bool point,int u,int v,int depth,Parameters params={}) {
    auto* r=LAPP.getRenderer2D();
    if (!r->isBatchScope() || !r->flush()) throw std::runtime_error("原作绘制需要有效的 BeginScene 批次");
    auto* ctx=context();
    source_mesh::SavedState restore(ctx);
    static thread_local Pipeline pipeline;
    pipeline.draw(device(),ctx,view,data,count,topology,mode,point,u,v,depth,params);
}
static int uploadPixels(lua_State* L) {
    UINT w=UINT(luaL_checkinteger(L,2)),h=UINT(luaL_checkinteger(L,3));
    size_t bytes=0;const char* rgba=luaL_checklstring(L,4,&bytes);
    return protect(L,[&]{
        auto* p=lua_isnil(L,1) ? Handle<Surface>::create(L):Handle<Surface>::get(L);
        p->upload(device(),context(),w,h,rgba,bytes);
        if (!lua_isnil(L,1)) lua_pushvalue(L,1);
        return 1;
    });
}
static int drawPixels(lua_State* L) {
    auto* p=Handle<Surface>::get(L);
    float x=float(luaL_checknumber(L,2)),y=float(luaL_checknumber(L,3)),scale=float(luaL_checknumber(L,4));
    float w=p->width*scale/2,h=p->height*scale/2;
    Vertex quad[]={{x-w,y+h,0,0,0,255,255,255,255},{x+w,y+h,0,1,0,255,255,255,255},
                   {x-w,y-h,0,0,1,255,255,255,255},{x+w,y-h,0,1,1,255,255,255,255}};
    int mode=lua_toboolean(L,5) ? premultiplied:0;
    return protect(L,[&]{ submit(p->view.Get(),quad,4,D3D11_PRIMITIVE_TOPOLOGY_TRIANGLESTRIP,mode,true,1,1,0);return 0; });
}
static int draw16(lua_State* L) {
    const char* name=luaL_checkstring(L,1);
    int mode=int(luaL_checkinteger(L,2));
    std::string_view kind=luaL_checkstring(L,3);
    luaL_checktype(L,4,LUA_TTABLE);
    size_t count=lua_objlen(L,4);
    bool point=lua_toboolean(L,5)!=0;
    int u=int(luaL_checkinteger(L,6)),v=int(luaL_checkinteger(L,7)),depth=int(luaL_checkinteger(L,8));
    if (mode<0 || mode>9 || count>65536) return luaL_error(L,"TH16 混合或顶点数越界");
    if (count<(kind=="line" ? 2u:3u)) return 0;
    if (!lua_isnoneornil(L,9)) luaL_checktype(L,9,LUA_TTABLE);
    return protect(L,[&]{
        using source_mesh::number;
        Parameters params;
        if (!lua_isnoneornil(L,9)) {
            params.nearZ=number(L,9,1);params.farZ=number(L,9,2);params.fog=1;
            auto channel=[&](int i){ return uint8_t(int(number(L,9,i)))/255.f; };
            params.red=channel(5);params.green=channel(4);params.blue=channel(3);
        }
        auto resource=LAPP.GetResourceMgr().FindTexture(name);
        if (!resource) throw std::runtime_error(std::string("缺少 TH16 纹理 ")+name);
        auto* texture=resource->GetTexture();
        auto size=texture->getSize();
        static thread_local std::vector<Vertex> vertices,triangles;
        vertices.resize(count);
        for (size_t i=0;i<count;++i) {
            lua_rawgeti(L,4,int(i+1));
            if (!lua_istable(L,-1)) throw std::invalid_argument("TH16 顶点格式错误");
            auto& a=vertices[i];
            a.x=number(L,-1,1);a.y=number(L,-1,2);a.z=number(L,-1,3);
            a.u=number(L,-1,4)/size.x;a.v=number(L,-1,5)/size.y;
            lua_rawgeti(L,-1,6);
            const auto color=*binding::Color::Cast(L,-1);
            a.r=color.r;a.g=color.g;a.b=color.b;a.a=color.a;
            lua_pop(L,2);
        }
        auto* rows=&vertices;
        auto topology=D3D11_PRIMITIVE_TOPOLOGY_TRIANGLESTRIP;
        if (kind=="line") topology=D3D11_PRIMITIVE_TOPOLOGY_LINESTRIP;
        else if (kind=="fan" || kind=="border") {
            if (kind=="border" && count!=8) throw std::invalid_argument("TH16 边框必须有八个顶点");
            topology=D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST;
            triangles.clear();rows=&triangles;
            for (size_t i=0;i+2<count;++i) {
                if (kind=="border" && (i==2 || i==3)) continue;
                triangles.push_back(vertices[kind=="fan" ? 0:i]);
                triangles.push_back(vertices[i+1]);triangles.push_back(vertices[i+2]);
            }
        } else if (kind!="strip") throw std::invalid_argument("未知的 TH16 图元");
        submit(static_cast<ID3D11ShaderResourceView*>(texture->getNativeView()),rows->data(),UINT(rows->size()),
               topology,mode,point,u,v,depth,params);
        return 0;
    });
}
}
