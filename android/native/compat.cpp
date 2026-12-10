#include "compat.h"
#include "sprite_clip.h"
#include "LSTG/LuaWrapper/LuaWrapper.h"
#include "LSTG/Util/UtilLuaRes.h"
#include "LSTG/Util/UtilLua.h"
#include "LSTG/Renderer.h"
#include "LSTG/AppFrame.h"
#include "LSTG/Component/ComponentDataColli.h"
#include "Classes/XLuaModuleRegistry.h"
#include "renderer/backend/Device.h"
#include "renderer/backend/DeviceInfo.h"
#include "renderer/CCCustomCommand.h"
#ifdef CC_USE_GFX
#include "glad/gl.h"
#include "renderer/backend/gfx/TextureGFX.h"
#include "renderer/backend/gfx/BufferGFX.h"
#include "gfx/backend/gfx-gles3/GLES3Buffer.h"
#include "gfx/backend/gfx-gles3/GLES3Device.h"
#include "gfx/backend/gfx-gles3/GLES3GPUObjects.h"
#include "gfx/backend/gfx-agent/BufferAgent.h"
#endif
#include <chrono>
#include <cstring>
#include <array>
#include <algorithm>
#include <cfloat>
#include <cmath>
#include <atomic>
#include <thread>
#include <memory>
#if CC_TARGET_PLATFORM == CC_PLATFORM_ANDROID
#include <sys/system_properties.h>
#endif
#include "LSTG/ResourceMgr.h"
#include "LSTG/Object/GameObjectManager.h"
#include "LSTG/Object/GameObjectPropertyHash.h"

// 文件由主线程资源管理器读取；工作线程只解码像素，GPU 上传仍由 LoadTexture 在渲染线程执行。
struct AndroidPreparedImage {
    std::atomic<int> state{0};
    std::unique_ptr<cocos2d::Image> image;
};
static std::unordered_map<std::string,std::shared_ptr<AndroidPreparedImage>> androidPreparedImages;
cocos2d::Image* androidTakePreparedTexture(const std::string& path) {
    const auto found=androidPreparedImages.find(path);
    if(found==androidPreparedImages.end() || found->second->state.load(std::memory_order_acquire)==0) return nullptr;
    auto record=found->second;androidPreparedImages.erase(found);
    return record->image.release();
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidPrepareTexture) {
    const std::string path=luaL_checkstring(L,1);
    if(androidPreparedImages.find(path)==androidPreparedImages.end()) {
        auto record=std::make_shared<AndroidPreparedImage>();androidPreparedImages[path]=record;
        auto* buffer=LRES.getBufferFromFile(path);
        if(!buffer) {record->state.store(-1);return 0;}
        std::vector<unsigned char> bytes(buffer->data(),buffer->data()+buffer->size());
        std::thread([record,bytes=std::move(bytes)]() {
            auto image=std::make_unique<cocos2d::Image>();
            const bool ok=image->initWithImageData(bytes.data(),bytes.size());
            if(ok) record->image=std::move(image);
            record->state.store(ok?1:-1,std::memory_order_release);
        }).detach();
    }
    lua_pushinteger(L,androidPreparedImages[path]->state.load(std::memory_order_acquire));return 1;
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidClearPreparedTextures) {
    // 丢弃请求不等待解码；线程持有独立记录，结束后自行释放像素。
    androidPreparedImages.clear();return 0;
}
#if CC_TARGET_PLATFORM == CC_PLATFORM_ANDROID
#include <EGL/egl.h>
// 保留原上传路径供同进程诊断对照；正式运行使用无映射的有序缓冲更新。
static bool androidStreamUploads = true;
static bool androidGroupedUploads = true;
static bool androidReuseInputAssemblers = true;
static bool androidSharedUniforms = true;
extern "C" bool bossrushAndroidSharedUniforms(){return androidSharedUniforms;}
extern "C" void bossrushAndroidUniformStats(uint64_t* out,bool enabled);
LUA_REGISTER_FUNC_DEF(lstg, AndroidSharedUniforms) {
    if(!lua_isnoneornil(L,1)) androidSharedUniforms=lua_toboolean(L,1);
    lua_pushboolean(L,androidSharedUniforms);return 1;
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidUniformStats) {
    uint64_t values[6];bossrushAndroidUniformStats(values,lua_toboolean(L,1));
    lua_newtable(L);
    const char* keys[]={"lookups","hits","created","own_uploads","peak_entries","peak_bytes"};
    for(int i=0;i<6;++i){lua_pushnumber(L,values[i]);lua_setfield(L,-2,keys[i]);}
    return 1;
}
static bool androidProfileInputAssemblers = false;
static uint64_t androidIAHits=0,androidIACreated=0,androidIAPeak=0;
extern "C" bool bossrushAndroidReuseInputAssemblers() { return androidReuseInputAssemblers; }
extern "C" void bossrushAndroidRecordInputAssembler(bool hit) {
    if (androidProfileInputAssemblers) { if(hit)++androidIAHits;else ++androidIACreated; }
}
extern "C" void bossrushAndroidRecordInputAssemblerCache(size_t size) {
    if (androidProfileInputAssemblers) androidIAPeak=std::max(androidIAPeak,uint64_t(size));
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidReuseInputAssemblers) {
    if (!lua_isnoneornil(L,1)) androidReuseInputAssemblers=lua_toboolean(L,1);
    lua_pushboolean(L,androidReuseInputAssemblers);return 1;
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidInputAssemblerStats) {
    lua_pushnumber(L,androidIAHits);lua_pushnumber(L,androidIACreated);lua_pushnumber(L,androidIAPeak);
    androidIAHits=androidIACreated=androidIAPeak=0;
    androidProfileInputAssemblers=lua_toboolean(L,1);return 3;
}
static bool androidUniformSubData = true;
extern "C" bool bossrushAndroidStreamUploads() { return androidStreamUploads; }
extern "C" bool bossrushAndroidGroupedUploads() { return androidGroupedUploads; }
extern "C" bool bossrushAndroidUniformSubData() { return androidUniformSubData; }
LUA_REGISTER_FUNC_DEF(lstg, AndroidStreamUploads) {
    if (!lua_isnoneornil(L, 1)) androidStreamUploads = lua_toboolean(L, 1);
    lua_pushboolean(L, androidStreamUploads);
    return 1;
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidGroupedUploads) {
    if (!lua_isnoneornil(L, 1)) androidGroupedUploads = lua_toboolean(L, 1);
    lua_pushboolean(L, androidGroupedUploads);
    return 1;
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidUniformSubData) {
    if (!lua_isnoneornil(L, 1)) androidUniformSubData = lua_toboolean(L, 1);
    lua_pushboolean(L, androidUniformSubData);
    return 1;
}
#endif

static bool androidVsyncRequested=false;
bool androidClipSprites=false;
static cocos2d::Vector<cocos2d::backend::Program*> androidClipPrograms;
static uint64_t androidClipTested=0,androidClipCulled=0;
void androidResetSpriteClipping() {
    androidClipSprites=false;androidClipPrograms.clear();
    androidClipTested=androidClipCulled=0;
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidSpriteClipping) {
    // 只登记已知MVP顶点程序；模式后续换成自定义程序时自动退出裁剪。
    androidClipPrograms.clear();
    for (const char* name : {"","mul+add"}) {
        if (auto* mode=lstg::RenderMode::getByName(name)) androidClipPrograms.pushBack(mode->getProgram());
    }
    androidClipSprites=lua_toboolean(L,1);
    return 0;
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidSpriteClipStats) {
    lua_pushnumber(L,androidClipTested);lua_pushnumber(L,androidClipCulled);
    androidClipTested=androidClipCulled=0;return 2;
}
bool androidSpriteOutside(const cocos2d::V3F_C4B_T2F* vertices,
                         const cocos2d::Mat4& projection,
                         cocos2d::backend::Program* program) {
    const auto* m=projection.m;
    if (!androidClipSprites || m[3]!=0 || m[7]!=0 || m[11]!=0 || m[15]!=1 ||
        !androidClipPrograms.contains(program)) return false;
    bool left=true,right=true,bottom=true,top=true;
    for (int i=0;i<4;++i) {
        const auto& p=vertices[i].vertices;
        const double xx=double(m[0])*p.x,xy=double(m[4])*p.y,xz=double(m[8])*p.z;
        const double yx=double(m[1])*p.x,yy=double(m[5])*p.y,yz=double(m[9])*p.z;
        const double x=xx+xy+xz+m[12],y=yx+yy+yz+m[13];
        // 留出NDC 0.01及浮点误差余量，旋转/负缩放/大坐标边缘均保守保留。
        const double ex=.01+8*FLT_EPSILON*(std::abs(xx)+std::abs(xy)+std::abs(xz)+std::abs(m[12]));
        const double ey=.01+8*FLT_EPSILON*(std::abs(yx)+std::abs(yy)+std::abs(yz)+std::abs(m[13]));
        left&=x < -1-ex;right&=x > 1+ex;bottom&=y < -1-ey;top&=y > 1+ey;
    }
    if (androidProfileBatches) ++androidClipTested;
    const bool outside=left || right || bottom || top;
    if (outside && androidProfileBatches) ++androidClipCulled;
    return outside;
}
bool androidProfileBatches=false;
static uint64_t androidBatchSizes[18]={};
void androidRecordSpriteBatch(std::size_t size) {
    ++androidBatchSizes[std::min<std::size_t>(size,17)];
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidBatchProfile) {
    lua_newtable(L);
    for (int i=1;i<18;++i) { lua_pushnumber(L,androidBatchSizes[i]);lua_rawseti(L,-2,i); }
    std::fill(std::begin(androidBatchSizes),std::end(androidBatchSizes),0);
    androidProfileBatches=lua_toboolean(L,1);
    return 1;
}
#if CC_TARGET_PLATFORM == CC_PLATFORM_ANDROID
LUA_REGISTER_FUNC_DEF(lstg, AndroidUsesArmTranslation) {
    char bridge[PROP_VALUE_MAX]={};
    char abis[PROP_VALUE_MAX]={};
    __system_property_get("ro.dalvik.vm.native.bridge",bridge);
    __system_property_get("ro.product.cpu.abilist",abis);
    // 只给ARM转译器使用小机器码块，不能把模拟器配置套到原生ARM设备。
    bool translated=false;
#if defined(__aarch64__)
    translated=(bridge[0] && std::strcmp(bridge,"0")!=0) || std::strstr(abis,"x86")!=nullptr;
#endif
    lua_pushboolean(L,translated);
    return 1;
}
extern "C" void bossrush_luajit_mcode_stats(uint64_t*);
LUA_REGISTER_FUNC_DEF(lstg, AndroidJitMcodeStats) {
    uint64_t values[11]; bossrush_luajit_mcode_stats(values);
    const char* names[]={"attempts","os_failures","outside_range","regions","failures",
        "target","last_hint","last_address","last_errno","mcode_reason","cache_limit_hits"};
    lua_newtable(L);
    for (int i=0;i<11;++i) { lua_pushnumber(L,static_cast<lua_Number>(values[i])); lua_setfield(L,-2,names[i]); }
    return 1;
}
#endif
void androidApplySwapInterval() {
#if CC_TARGET_PLATFORM == CC_PLATFORM_ANDROID
    const auto display=eglGetCurrentDisplay();
    const auto context=eglGetCurrentContext();
    if (display==EGL_NO_DISPLAY || context==EGL_NO_CONTEXT) return;
    const int interval=androidVsyncRequested ? 1 : 0;
    const auto ok=eglSwapInterval(display,interval);
    EGLint id=0,count=0,minimum=-1,maximum=-1;
    EGLConfig config;
    if (eglQueryContext(display,context,EGL_CONFIG_ID,&id)) {
        const EGLint attributes[]={EGL_CONFIG_ID,id,EGL_NONE};
        if (eglChooseConfig(display,attributes,&config,1,&count) && count) {
            eglGetConfigAttrib(display,config,EGL_MIN_SWAP_INTERVAL,&minimum);
            eglGetConfigAttrib(display,config,EGL_MAX_SWAP_INTERVAL,&maximum);
        }
    }
    cocos2d::log("BOSSRUSH_VSYNC: requested=%d result=%d driver_min=%d driver_max=%d",interval,ok,minimum,maximum);
#endif
}

LUA_REGISTER_FUNC_DEF(lstg, AndroidSetVsync) {
    androidVsyncRequested=lua_toboolean(L,1)!=0;
    androidApplySwapInterval();
    return 0;
}

int androidSuperPause = 0;
int androidCurrentSuperPause = 0;
int androidWorldFlag = 15;
bool androidProfileText = false;
double androidTextTime[3] = {};
unsigned androidTextCalls = 0;
bool androidStableTextLayout = true;
bool androidProfileTextLayout = false;
uint64_t androidTextLayoutRequests = 0, androidTextLayoutRebuilds = 0;
double androidNow() {
    return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count();
}
using namespace lstg;
#include "original_collision.inc"
#include "bent_laser_envelope.inc"
#include "quad_batch.inc"
#include "model_mesh.inc"
#include "source_curve.inc"
#include "pc98_pmd.inc"
// 只复用已退役的Lua表，原生对象仍按New的顺序和默认值重新借出。
LUA_REGISTER_FUNC_DEF(lstg, AndroidNewSourceObjectFromTable) { return LPOOL.NewFromTable(L); }
#include "fog_state.inc"

LUA_REGISTER_FUNC_DEF(lstg, AndroidRendererInfo) {
#ifdef CC_USE_GFX
    std::string info = reinterpret_cast<const char*>(glGetString(GL_VERSION));
    info += " / "; info += reinterpret_cast<const char*>(glGetString(GL_RENDERER));
    info += " / GL error=" + std::to_string(glGetError());
#else
    auto* device = cocos2d::backend::Device::getInstance()->getDeviceInfo();
    std::string info = std::string(device->getVersion()) + " / " + device->getRenderer();
#endif
    lua_pushlstring(L, info.data(), info.size()); return 1;
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidClock) {
    lua_pushnumber(L, androidNow()); return 1;
}
// C 入口与 FFI 共用同一投影内核，不能在两条路径分别维护数值转换。
static void androidProjectBullet(lstg::GameObjectManager& manager, GameObject* object,
    double px, double py, double angle, double hs, double vs, double ra, double rb,
    double layer, lua_Integer group, bool collidable) {
    const float x=px,y=py,rotation=angle*LDEGREE2RAD,sx=hs,sy=vs;
    const float a=(float)ra*manager.getColliderScale(),b=(float)rb*manager.getColliderScale();
    auto* cm=object->cm;
    cm->setX(x);cm->setY(y);cm->setRot(rotation);cm->setHScale(sx);cm->setVScale(sy);
    auto* collider=cm->getDataColli();
    collider->a=a;collider->b=b;
    // 非等轴弹体沿用原作椭圆，不能只取横轴半径当成圆形。
    collider->type=a==b ? XColliderType::Circle : XColliderType::Ellipse;cm->updateColli();
    manager.setObjectLayer(object,layer);manager.setObjectGroup(object,group);
    manager.androidZeroVelocity(object);object->colli=collidable;
}
// 移植弹体一次提交最终的二维属性。使用原 setter 的转换和组件，碰撞数据只重算一次。
LUA_REGISTER_FUNC_DEF(lstg, AndroidProjectBullet) {
    GameObject* object=nullptr;
    if(!lua::luaval_to_GameObject(L,1,&object) || !object) return luaL_error(L,"无效的移植弹体");
    const double x=luaL_checknumber(L,3),y=luaL_checknumber(L,4),rotation=luaL_checknumber(L,5);
    const double sx=luaL_checknumber(L,6),sy=luaL_checknumber(L,7),a=luaL_checknumber(L,8),b=luaL_checknumber(L,9);
    const lua_Number layer=luaL_checknumber(L,10);
    const lua_Integer group=luaL_checkinteger(L,11);
    if((float)a*LPOOL.getColliderScale()<0 || (float)b*LPOOL.getColliderScale()<0)
        return luaL_error(L,"移植弹体的判定半径不能为负");
    if(!lua_isnil(L,2)) {
        const char* name=luaL_checkstring(L,2);
        if((!object->res || object->res->getName()!=name) && !LPOOL.setObjectResource(object,L,2))
            return luaL_error(L,"找不到移植弹体的图像");
    }
    androidProjectBullet(LPOOL,object,x,y,rotation,sx,sy,a,b,layer,group,lua_toboolean(L,12)!=0);
    return 0;
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidDrawCounts) {
    auto* renderer=cocos2d::Director::getInstance()->getRenderer();
    lua_pushinteger(L,renderer->getDrawnBatches());lua_pushinteger(L,renderer->getDrawnVertices());return 2;
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidDrawStats) {
    static bool observing = false;
    static double drawStarted = 0, total = 0;
    static std::array<double, 512> samples{};
    static unsigned count = 0;
    if (!observing) {
        observing = true;
        auto* dispatcher = cocos2d::Director::getInstance()->getEventDispatcher();
        dispatcher->addCustomEventListener(cocos2d::Director::EVENT_BEFORE_DRAW,
            [](cocos2d::EventCustom*) { drawStarted = androidNow(); });
        dispatcher->addCustomEventListener(cocos2d::Director::EVENT_AFTER_DRAW,
            [](cocos2d::EventCustom*) {
                const auto elapsed=(androidNow()-drawStarted)*1000;
                samples[count%samples.size()]=elapsed;total+=elapsed;++count;
            });
    }
    auto* renderer = cocos2d::Director::getInstance()->getRenderer();
    lua_pushinteger(L, renderer->getDrawnBatches());
    lua_pushinteger(L, renderer->getDrawnVertices());
    lua_pushnumber(L, count ? total/count : 0);
    auto sorted=samples;
    const auto size=std::min<size_t>(count,sorted.size());
    std::sort(sorted.begin(),sorted.begin()+size);
    lua_pushnumber(L,size ? sorted[(size*95+99)/100-1] : 0);
    lua_pushnumber(L,size ? sorted[(size*99+99)/100-1] : 0);
    lua_pushinteger(L,count);
    count=0;total=0;
    return 6;
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidTextProfile) {
    if (lua_gettop(L)) androidProfileText = lua_toboolean(L, 1);
    for (double& t : androidTextTime) { lua_pushnumber(L, t); t = 0; }
    lua_pushinteger(L, androidTextCalls); androidTextCalls = 0;
    return 4;
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidStableTextLayout) {
    const auto previous = androidStableTextLayout;
    if (lua_gettop(L)) androidStableTextLayout = lua_toboolean(L, 1);
    lua_pushboolean(L, previous);
    return 1;
}
LUA_REGISTER_FUNC_DEF(lstg, AndroidTextLayoutStats) {
    if (lua_gettop(L)) androidProfileTextLayout = lua_toboolean(L, 1);
    lua_pushnumber(L, androidTextLayoutRequests);
    lua_pushnumber(L, androidTextLayoutRebuilds);
    androidTextLayoutRequests = androidTextLayoutRebuilds = 0;
    return 2;
}
#ifdef CC_USE_GFX
LUA_REGISTER_FUNC_DEF(lstg, AndroidVerifyGraphics) {
    using namespace cocos2d;
    using namespace cocos2d::backend;
    const unsigned char pixels[3*2*4] = {};
    auto* texture = new Texture2D();
    bool ok = texture->initWithData(pixels, sizeof(pixels), PixelFormat::RGBA8888, 3, 2, false);
    auto* gpu = dynamic_cast<Texture2DGFX*>(texture->getBackendTexture());
    if (ok && gpu) {
        Texture2D::TexParams params;
        params.minFilter = params.magFilter = SamplerFilter::LINEAR;
        for (auto mode : { SamplerAddressMode::REPEAT, SamplerAddressMode::CLAMP_TO_EDGE, SamplerAddressMode::REPEAT }) {
            params.sAddressMode = params.tAddressMode = mode;
            texture->setTexParameters(params);
            const auto expected = mode == SamplerAddressMode::REPEAT ? cc::gfx::Address::WRAP : cc::gfx::Address::CLAMP;
            const auto* sampler = gpu->getSampler();
            ok = ok && sampler && sampler->getInfo().addressU == expected && sampler->getInfo().addressV == expected;
        }
    } else { ok = false; }
    texture->release();
    if (!ok) return luaL_error(L, "NPOT 纹理循环/边缘采样切换失败");
    // 读取真实 GPU 数据，覆盖零值、分段修改、重复值和后续覆盖，防止 UBO 合并丢字段。
    cc::gfx::BufferInfo info;
    info.usage = cc::gfx::BufferUsageBit::UNIFORM;
    info.memUsage = cc::gfx::MemoryUsageBit::DEVICE;
    info.size = info.stride = 64;
    auto* uniform = new BufferGFX(info);
    unsigned char expected[64] = {};
    const float first[4] = { 1, 2, 3, 4 }, second[4] = { 5, 6, 7, 8 };
    for (int phase = 0; phase < 4 && ok; ++phase) {
        if (phase == 0) uniform->update(expected, 16, 0);
        if (phase == 1 || phase == 2) {
            uniform->update(first, sizeof(first), 0); std::memcpy(expected, first, sizeof(first));
            uniform->update(second, sizeof(second), 16); std::memcpy(expected+16, second, sizeof(second));
        }
        if (phase == 3) {
            uniform->update(first, sizeof(first), 32); std::memcpy(expected+32, first, sizeof(first));
        }
        auto* handle = uniform->getHandler();
        if (auto* agent = dynamic_cast<cc::gfx::BufferAgent*>(handle)) handle = agent->getActor();
        auto* gpuBuffer = static_cast<cc::gfx::GLES3Buffer*>(handle)->gpuBuffer();
        glBindBuffer(GL_UNIFORM_BUFFER, gpuBuffer->glBuffer);
        cc::gfx::GLES3Device::getInstance()->stateCache()->glUniformBuffer = gpuBuffer->glBuffer;
        const auto* actual = glMapBufferRange(GL_UNIFORM_BUFFER, 0, 64, GL_MAP_READ_BIT);
        ok = actual && !std::memcmp(actual, expected, 64);
        if (!ok) cocos2d::log("BOSSRUSH_UBO_CHECK: phase=%d mapped=%d error=%u", phase, actual != nullptr, glGetError());
        if (actual) ok = glUnmapBuffer(GL_UNIFORM_BUFFER) && ok;
        glBindBuffer(GL_UNIFORM_BUFFER, 0);
        cc::gfx::GLES3Device::getInstance()->stateCache()->glUniformBuffer = 0;
    }
    uniform->release();
    if (!ok) return luaL_error(L, "UBO 合并提交的 GPU 读取校验失败");
    // 顶点和索引缓冲直接经过上传入口，检查整块换存储后局部更新仍保留其他字节。
    // 两条路径都读取真实 GPU 内容；避免只检查 CPU 侧影子数据而漏掉上传错误。
#if CC_TARGET_PLATFORM == CC_PLATFORM_ANDROID
    const bool originalUploads = androidStreamUploads;
    for (bool stream : { false, true }) {
        androidStreamUploads = stream;
        for (auto usage : { cc::gfx::BufferUsageBit::VERTEX, cc::gfx::BufferUsageBit::INDEX }) {
            info.usage = usage;
            auto* buffer = new BufferGFX(info);
            unsigned char bytes[64];
            for (int phase = 0; phase < 6 && ok; ++phase) {
                const bool full = phase % 3 == 0;
                const size_t offset = full ? 0 : phase % 3 == 1 ? 0 : 32;
                const size_t length = full ? sizeof(bytes) : 16;
                std::memset(bytes + offset, phase + 1, length);
                buffer->update(bytes + offset, length, offset);
                auto* handle = buffer->getHandler();
                if (auto* agent = dynamic_cast<cc::gfx::BufferAgent*>(handle)) handle = agent->getActor();
                const auto name = static_cast<cc::gfx::GLES3Buffer*>(handle)->gpuBuffer()->glBuffer;
                // COPY_READ 不改动引擎缓存的 VAO / 顶点 / 索引绑定。
                glBindBuffer(GL_COPY_READ_BUFFER, name);
                const auto* actual = glMapBufferRange(GL_COPY_READ_BUFFER, 0, sizeof(bytes), GL_MAP_READ_BIT);
                ok = actual && !std::memcmp(actual, bytes, sizeof(bytes));
                if (actual) ok = glUnmapBuffer(GL_COPY_READ_BUFFER) && ok;
                if (!ok) cocos2d::log("BOSSRUSH_BUFFER_CHECK: stream=%d usage=%d phase=%d", stream, int(usage), phase);
            }
            glBindBuffer(GL_COPY_READ_BUFFER, 0);
            buffer->release();
        }
    }
    androidStreamUploads = originalUploads;
    if (!ok) return luaL_error(L, "顶点/索引缓冲整块与局部上传的 GPU 读取校验失败");
#endif
    lua_pushboolean(L, true); return 1;
}
#endif
LUA_REGISTER_FUNC_DEF(lstg, AndroidSetFrameBufferEnabled) {
    lstg::XRenderer::getInstance()->setUseFrameBuffer(lua_toboolean(L, 1)); return 0;
}

// ANM精灵把几何与顶点色一次送入原有有序批处理，避免逐粒创建Color和反射调用setter。
// 使用临时四边形，不改共享图像状态；纹理、UV、锚点和全局缩放仍取原资源。
LUA_REGISTER_FUNC_DEF(lstg, AndroidRenderSprite) {
    auto* resource = lua::toResSprite(L, 1);
    if (!resource) return luaL_error(L, "找不到ANM图像资源");
    auto* mode = RenderMode::getByName(luaL_checkstring(L, 2));
    if (!mode) return luaL_error(L, "找不到ANM混合模式");
    const float x = luaL_checknumber(L, 3), y = luaL_checknumber(L, 4);
    const float rotation = luaL_checknumber(L, 5);
    const float factor = LPOOL.getImageScale();
    const float sx = luaL_checknumber(L, 6)*factor, sy = luaL_checknumber(L, 7)*factor;
    const cocos2d::Color4B color(luaL_checkinteger(L, 9), luaL_checkinteger(L, 10),
        luaL_checkinteger(L, 11), luaL_checkinteger(L, 8));
    auto quad = resource->getVertex();
    quad.tl.colors = quad.tr.colors = quad.bl.colors = quad.br.colors = color;
    auto* renderer = XRenderer::getInstance();
    renderer->updateRenderMode(mode);
    renderer->render(resource->getSprite(), &quad, x, y, rotation, sx, sy, 0.5f);
    return 0;
}

// 两种对象绘制入口共用提交内核；保留原浮点转换、顶点色和引擎绘制顺序。
static void androidSubmitObjectSprite(lstg::GameObjectManager& manager, ResSprite* resource,
    RenderMode* mode, lua_Number x, lua_Number y, lua_Number rotation, lua_Number hs, lua_Number vs,
    const cocos2d::Color4B& color) {
    const float factor=manager.getImageScale();
    const float sx=hs*factor,sy=vs*factor;
    auto quad=resource->getVertex();
    quad.tl.colors=quad.tr.colors=quad.bl.colors=quad.br.colors=color;
    auto* renderer=XRenderer::getInstance();
    renderer->updateRenderMode(mode);
    renderer->render(resource->getSprite(),&quad,(float)x,(float)y,(float)rotation,sx,sy,0.5f);
}
// 保持 AndroidRenderSprite 的精度转换、顶点色与提交顺序，直接从对象池读取几何。
// 弹雾可以覆盖缩放；普通弹不再经 Lua 逐项读取原生属性后传回绘制接口。
LUA_REGISTER_FUNC_DEF(lstg, AndroidRenderObjectSprite) {
    auto* resource = lua::toResSprite(L, 1);
    if (!resource) return luaL_error(L, "找不到弹体图像资源");
    GameObject* object = nullptr;
    if (!lua::luaval_to_GameObject(L, 2, &object) || !object)
        return luaL_error(L, "无效的绘制弹体");
    auto* mode = RenderMode::getByName(luaL_checkstring(L, 3));
    if (!mode) return luaL_error(L, "找不到弹体混合模式");
    lua_Number x, y, rotation, hs, vs;
    LPOOL.androidSpriteTransform(object, x, y, rotation, hs, vs);
    if (!lua_isnoneornil(L, 8)) hs = luaL_checknumber(L, 8);
    if (!lua_isnoneornil(L, 9)) vs = luaL_checknumber(L, 9);
    const cocos2d::Color4B color(luaL_checkinteger(L, 5), luaL_checkinteger(L, 6),
        luaL_checkinteger(L, 7), luaL_checkinteger(L, 4));
    androidSubmitObjectSprite(LPOOL,resource,mode,x,y,rotation,hs,vs,color);
    return 0;
}
#include "object_access.inc"
#include "object_iteration_access.inc"

LUA_REGISTER_FUNC_DEF(lstg, AndroidIndexedObjList) {
    lua_pushboolean(L,LPOOL.androidSetObjectListIndex(lua_toboolean(L,1)!=0));
    return 1;
}

LUA_REGISTER_FUNC_DEF(lstg, GetSuperPause) { lua_pushinteger(L, androidSuperPause); return 1; }
LUA_REGISTER_FUNC_DEF(lstg, GetCurrentSuperPause) { lua_pushinteger(L, androidCurrentSuperPause); return 1; }
LUA_REGISTER_FUNC_DEF(lstg, SetSuperPause) { androidSuperPause = luaL_checkinteger(L, 1); return 0; }
LUA_REGISTER_FUNC_DEF(lstg, AddSuperPause) { androidSuperPause += luaL_checkinteger(L, 1); return 0; }
LUA_REGISTER_FUNC_DEF(lstg, SetWorldFlag) { androidWorldFlag = luaL_checkinteger(L, 1); return 0; }
LUA_REGISTER_FUNC_DEF(lstg, GetWorldFlag) { lua_pushinteger(L, androidWorldFlag); return 1; }

static void scaleQuad(cocos2d::V3F_C4B_T2F_Quad& quad, cocos2d::Vec2 anchor, float x, float y) {
    for (auto* v : { &quad.tl, &quad.tr, &quad.bl, &quad.br }) {
        v->vertices.x = anchor.x + (v->vertices.x - anchor.x) * x;
        v->vertices.y = anchor.y + (v->vertices.y - anchor.y) * y;
    }
}

LUA_REGISTER_FUNC_DEF(lstg, AndroidScaleResource) {
    const float x = luaL_checknumber(L, 2), y = luaL_optnumber(L, 3, x);
    if (lua_toboolean(L, 4)) {
        auto* resource = lua::toResAnimation(L, 1);
        if (!resource) return luaL_error(L, "找不到动画资源");
        for (size_t i = 0; i < resource->getCount(); ++i)
            scaleQuad(resource->getVertex(i), resource->getSprite(i)->getAnchorPointInPoints(), x, y);
    } else {
        auto* resource = lua::toResSprite(L, 1);
        if (!resource) return luaL_error(L, "找不到图像资源");
        scaleQuad(resource->getVertex(), resource->getSprite()->getAnchorPointInPoints(), x, y);
    }
    return 0;
}

LUA_REGISTER_FUNC_DEF(lstg, SetTextureSamplerState) {
    auto* texture = lua::toTexture2D(L, 1);
    if (!texture) return luaL_error(L, "找不到纹理资源");
    const std::string mode = luaL_checkstring(L, 2);
    cocos2d::Texture2D::TexParams params;
    using namespace cocos2d::backend;
    params.minFilter = params.magFilter = mode.find("linear") != std::string::npos ? SamplerFilter::LINEAR : SamplerFilter::NEAREST;
    params.sAddressMode = params.tAddressMode = mode.find("wrap") != std::string::npos ? SamplerAddressMode::REPEAT : SamplerAddressMode::CLAMP_TO_EDGE;
    texture->setTexParameters(params);
    return 0;
}

// 从一开始按正确尺寸创建独立纹理；Metal不能把已分配的占位图当成可变尺寸存储。
LUA_REGISTER_FUNC_DEF(lstg, AndroidCreateTexturePixels) {
    const std::string name = luaL_checkstring(L, 1);
    const int width = luaL_checkinteger(L, 2), height = luaL_checkinteger(L, 3);
    size_t size = 0;
    const auto* pixels = luaL_checklstring(L, 4, &size);
    if (name.empty() || width <= 0 || height <= 0 || width > 4096 || height > 4096 ||
        size != size_t(width) * size_t(height) * 4)
        return luaL_error(L, "独立RGBA纹理尺寸或字节数无效");
    auto* texture = new cocos2d::Texture2D();
    if (!texture->initWithData(pixels, size, cocos2d::backend::PixelFormat::RGBA8888,
            width, height, false)) {
        texture->release();
        return luaL_error(L, "独立RGBA纹理初始化失败");
    }
    auto* resource = lstg::ResTexture::createWithTexture(name, texture);
    texture->release();
    if (!resource) return luaL_error(L, "独立RGBA纹理资源创建失败");
    resource->pushLua(L);
    return 1;
}

// PC-98的索引画面由原作光栅器完成；这里只提交其完整RGBA字节，不重新绘制或改色。
LUA_REGISTER_FUNC_DEF(lstg, AndroidUpdateTexturePixels) {
    auto* texture = lua::toTexture2D(L, 1);
    if (!texture) return luaL_error(L, "像素上传的独立纹理不存在");
    const int width = luaL_checkinteger(L, 2), height = luaL_checkinteger(L, 3);
    size_t size = 0;
    const auto* pixels = luaL_checklstring(L, 4, &size);
    if (width <= 0 || height <= 0 || width > 4096 || height > 4096 ||
        size != size_t(width) * size_t(height) * 4)
        return luaL_error(L, "RGBA像素尺寸或字节数无效");
    XRenderer::getInstance()->flushTriangles();
    using cocos2d::backend::PixelFormat;
    auto* backend = texture->getBackendTexture();
    if (backend->getWidth() != width || backend->getHeight() != height ||
        backend->getTextureFormat() != PixelFormat::RGBA8888)
        return luaL_error(L, "RGBA更新必须使用按目标尺寸创建的独立纹理");
    if (!texture->updateWithData(pixels, size, PixelFormat::RGBA8888,
            PixelFormat::RGBA8888, width, height, false))
        return luaL_error(L, "原作RGBA画面上传失败");
    lua_pushboolean(L, true);
    return 1;
}

LUA_REGISTER_FUNC_DEF(lstg, ClearZBuffer) {
    lstg::XRenderer::getInstance()->flushTriangles();
    auto* renderer = cocos2d::Director::getInstance()->getRenderer();
    renderer->clear(cocos2d::ClearFlag::DEPTH, cocos2d::Color4F(0, 0, 0, 0), 1.f, 0, 0.f);
    return 0;
}

// 改相机或同一种雾的参数前提交旧批次，下一批重新取得uniform快照。
LUA_REGISTER_FUNC_DEF(lstg, AndroidFlushRenderState) {
    auto* renderer = lstg::XRenderer::getInstance();
    renderer->flushTriangles();
    renderer->setProgramStateDirty();
    return 0;
}

// 与patch_engine.py中的三个后端映射一起更新，不能只暴露未实现的枚举值。
LUA_REGISTER_FUNC_DEF(lstg, AndroidBlendMinMaxOperations) {
    lua_pushinteger(L, 3);
    lua_pushinteger(L, 4);
    return 2;
}

LUA_REGISTER_FUNC_DEF(lstg, AndroidSetBlendAlpha) {
    auto* mode = lstg::RenderMode::getByName(luaL_checkstring(L, 1));
    if (!mode) return luaL_error(L, "混合模式不存在");
    const auto operation = luaL_checkinteger(L, 2);
    const auto source = luaL_checkinteger(L, 3);
    const auto destination = luaL_checkinteger(L, 4);
    using namespace cocos2d::backend;
    if (operation < 0 || operation > 4 || source < 0 || destination < 0 ||
        source > static_cast<int>(BlendFactor::BLEND_CLOLOR) ||
        destination > static_cast<int>(BlendFactor::BLEND_CLOLOR))
        return luaL_error(L, "无效的Alpha混合状态");
    auto* renderer = lstg::XRenderer::getInstance();
    renderer->flushTriangles();
    mode->androidSetAlphaBlend(static_cast<BlendOperation>(operation),
        static_cast<BlendFactor>(source), static_cast<BlendFactor>(destination));
    renderer->setProgramStateDirty();
    lua_pushboolean(L, true);
    return 1;
}

LUA_REGISTER_FUNC_DEF(lstg, SetZBufferEnable) {
    const bool enabled = lua_isboolean(L, 1) ? lua_toboolean(L, 1) : luaL_checkinteger(L, 1) != 0;
    const bool write = lua_isnoneornil(L, 2) ? enabled : enabled && lua_toboolean(L, 2);
    auto* renderer = lstg::XRenderer::getInstance();
    renderer->flushTriangles();
    // Cocos延迟执行绘制；深度状态必须和投影/视口一样排队，不能提前被后续二维绘制关闭。
    renderer->pushCallbackCommand([enabled, write]() {
        auto* device = cocos2d::Director::getInstance()->getRenderer();
        device->setDepthTest(enabled);
        device->setDepthWrite(write);
        device->setDepthCompareFunction(cocos2d::backend::CompareFunction::LESS_EQUAL);
    });
    return 0;
}

// 折线特效保留原始LINE_STRIP拓扑和逐点RGBA，不改写成一组实体子弹或三角带。
LUA_REGISTER_FUNC_DEF(lstg, AndroidRenderLineStrip) {
    auto* texture = lua::toTexture2D(L, 1);
    if (!texture) return luaL_error(L, "折线的白纹理不存在");
    auto* mode = RenderMode::getByName(luaL_checkstring(L, 2));
    if (!mode) return luaL_error(L, "折线混合模式不存在");
    luaL_checktype(L, 3, LUA_TTABLE);
    const size_t count = lua_objlen(L, 3);
    if (count < 2) return 0;
    if (count > 4096) return luaL_error(L, "折线顶点数超过4096");
    std::vector<cocos2d::V3F_C4B_T2F> vertices(count);
    for (size_t i = 0; i < count; ++i) {
        lua_rawgeti(L, 3, i + 1);
        const int point = lua_gettop(L);
        auto number = [&](int field) {
            lua_rawgeti(L, point, field);
            const float result = float(luaL_checknumber(L, -1));
            lua_pop(L, 1);
            return result;
        };
        vertices[i].vertices.set(number(1), number(2), number(3));
        vertices[i].texCoords.u = vertices[i].texCoords.v = .5f;
        lua_rawgeti(L, point, 4);
        lua::_luaval_to_color4b(L, -1, &vertices[i].colors);
        lua_pop(L, 2);
    }
    auto storage = LMP.applyArray<cocos2d::CustomCommand, 1>();
    auto* command = &(*storage)[0];
    command->init(0.f);
    command->setDrawType(cocos2d::CustomCommand::DrawType::ARRAY);
    command->setPrimitiveType(cocos2d::backend::PrimitiveType::LINE_STRIP);
    command->setVertexDrawInfo(0, count);
    command->createVertexBuffer(sizeof(vertices[0]), count, cocos2d::backend::BufferUsage::DYNAMIC);
    command->updateVertexBuffer(vertices.data(), vertices.size() * sizeof(vertices[0]));
    auto* renderer = XRenderer::getInstance();
    renderer->updateRenderMode(mode);
    renderer->setCommand(command, texture);
    renderer->addCommand(command);
    return 0;
}
