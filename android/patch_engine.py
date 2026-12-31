#!/usr/bin/env python3
"""在校验过的 20260913 源码上应用 Android 构建与 Sub 兼容补丁。"""
from pathlib import Path
import re
import shutil
import sys

engine = Path(sys.argv[1]).resolve()
root = Path(__file__).resolve().parent

# 发布源码含原仓库的子模块指针，但不含 .git/modules；构建版本探测不能追踪它们。
for git_pointer in engine.rglob('.git'):
    if git_pointer.is_file():
        git_pointer.unlink()


def replace(path, before, after):
    target = engine / path
    text = target.read_text(encoding='utf-8-sig')
    if after in text and (before in after or before not in text):
        return
    if before not in text:
        raise RuntimeError(f'补丁上下文不匹配：{path}: {before[:80]}')
    target.write_text(text.replace(before, after), encoding='utf-8')

# 三作连缘同时注册后，主菜单的科技树类会超过第 4096 号。保留固定地址，
# 注册表用类地址作键，扩容时不能移动已经登记的对象。
replace('frameworks/LSTG/Object/GameClass.h',
    'MAX_CLASS_COUNT = 4096;', 'MAX_CLASS_COUNT = 8192;')

# Lua对象可能在Director释放事件分发器后才析构；由ProgramState持有原分发器及监听器。
# 监听器也需保留，避免Director清空监听器列表后留下悬空指针。
replace('frameworks/cocos2d-x/cocos/renderer/backend/ProgramState.h',
    '#include "base/CCEventListenerCustom.h"',
    '#include "base/CCEventListenerCustom.h"\n#include "base/CCEventDispatcher.h"')
replace('frameworks/cocos2d-x/cocos/renderer/backend/ProgramState.h',
    '    EventListenerCustom* _backToForegroundListener = nullptr;',
    '    EventListenerCustom* _backToForegroundListener = nullptr;\n'
    '    EventDispatcher* _eventDispatcher = nullptr;')
replace('frameworks/cocos2d-x/cocos/renderer/backend/ProgramState.cpp',
    '    Director::getInstance()->getEventDispatcher()->addEventListenerWithFixedPriority(_backToForegroundListener, -1);',
    '    _eventDispatcher = Director::getInstance()->getEventDispatcher();\n'
    '    CC_SAFE_RETAIN(_eventDispatcher);\n'
    '    CC_SAFE_RETAIN(_backToForegroundListener);\n'
    '    _eventDispatcher->addEventListenerWithFixedPriority(_backToForegroundListener, -1);')
replace('frameworks/cocos2d-x/cocos/renderer/backend/ProgramState.cpp',
    '    Director::getInstance()->getEventDispatcher()->removeEventListener(_backToForegroundListener);',
    '    if (_eventDispatcher) _eventDispatcher->removeEventListener(_backToForegroundListener);\n'
    '    CC_SAFE_RELEASE(_backToForegroundListener);\n'
    '    CC_SAFE_RELEASE(_eventDispatcher);')

# 退出后Java的GL线程仍可能收到一帧回调；Director重建时没有窗口/Renderer，不能继续绘制。
replace('frameworks/cocos2d-x/cocos/platform/android/jni/Java_org_cocos_lib_CocosRenderer.cpp',
    '    cocos2d::Director::getInstance()->mainLoop();',
    '    auto* director = cocos2d::Director::getInstance();\n'
    '    if (director->getOpenGLView() && director->getRenderer()) director->mainLoop();')

# 音频线程会把已消费的缓冲放回栈；读取空闲数量与queueData使用同一把锁。
replace('frameworks/Audio/AudioSource.cpp',
    'int Source::getFreeBufferCount() const\n{',
    'int Source::getFreeBufferCount() const\n{\n\tauto l = pool->lock();')

# 兼容层约定3/4为MIN/MAX，保留原BlendOperation的0..2及ABI。
# 不只导出Lua数值：各图形后端必须提交真正的硬件混合运算。
replace('frameworks/LSTG/Util/UtilShader.cpp',
        'return equation <= backend::BlendOperation::RESERVE_SUBTRACT;',
        'return equation <= static_cast<backend::BlendOperation>(4);')
replace('frameworks/LSTG/RenderMode.h',
        'cocos2d::backend::BlendDescriptor getBlendDescriptor() const { return desc; }',
        'cocos2d::backend::BlendDescriptor getBlendDescriptor() const { return desc; }\n'
        '        void androidSetAlphaBlend(cocos2d::backend::BlendOperation operation,\n'
        '            cocos2d::backend::BlendFactor source, cocos2d::backend::BlendFactor destination) {\n'
        '            desc.alphaBlendOperation = operation;\n'
        '            desc.sourceAlphaBlendFactor = source;\n'
        '            desc.destinationAlphaBlendFactor = destination;\n'
        '        }')
replace('frameworks/cocos2d-x/cocos/renderer/backend/metal/RenderPipelineMTL.mm',
        '    case BlendOperation::RESERVE_SUBTRACT:\n        return MTLBlendOperationReverseSubtract;',
        '    case BlendOperation::RESERVE_SUBTRACT:\n        return MTLBlendOperationReverseSubtract;\n'
        '    case static_cast<BlendOperation>(3):\n        return MTLBlendOperationMin;\n'
        '    case static_cast<BlendOperation>(4):\n        return MTLBlendOperationMax;')
replace('frameworks/cocos2d-x/cocos/renderer/backend/opengl/UtilsGL.cpp',
        '    case BlendOperation::RESERVE_SUBTRACT:\n        ret = GL_FUNC_REVERSE_SUBTRACT;\n        break;',
        '    case BlendOperation::RESERVE_SUBTRACT:\n        ret = GL_FUNC_REVERSE_SUBTRACT;\n        break;\n'
        '    case static_cast<BlendOperation>(3):\n        ret = GL_MIN;\n        break;\n'
        '    case static_cast<BlendOperation>(4):\n        ret = GL_MAX;\n        break;')
replace('frameworks/cocos2d-x/cocos/renderer/backend/gfx/UtilsGFX.cpp',
        '    case BlendOperation::RESERVE_SUBTRACT:\n        ret = BlendOp::REV_SUB;\n        break;',
        '    case BlendOperation::RESERVE_SUBTRACT:\n        ret = BlendOp::REV_SUB;\n        break;\n'
        '    case static_cast<BlendOperation>(3):\n        ret = BlendOp::MIN;\n        break;\n'
        '    case static_cast<BlendOperation>(4):\n        ret = BlendOp::MAX;\n        break;')



# 升级旧构建缓存中的文字快路径，保持后续 replace 校验可重复执行。
_renderer = engine / 'frameworks/LSTG/Renderer.cpp'
_renderer_text = _renderer.read_text(encoding='utf-8-sig')

# 升级已有字形快路径；下方完整替换串也使用同一段，重复施加不改变产物。
_glyph_layout_before = '        const auto& batches = label->androidGlyphBatches();'
_glyph_layout_after = '''        if (androidProfileTextLayout) {
            ++androidTextLayoutRequests;
            if (label->androidGlyphLayoutDirty()) ++androidTextLayoutRebuilds;
        }
        const auto& batches = label->androidGlyphBatches();'''
if _glyph_layout_after not in _renderer_text:
    _renderer_text = _renderer_text.replace(_glyph_layout_before, _glyph_layout_after)
_glyph_profile_before = '    if (glyphBatch) {\n        auto* mode = p->getRenderMode();'
_glyph_profile_after = '''    if (glyphBatch) {
        const auto textT2 = androidProfileText ? androidNow() : 0.;
        auto* mode = p->getRenderMode();'''
if _glyph_profile_after not in _renderer_text:
    _renderer_text = _renderer_text.replace(_glyph_profile_before, _glyph_profile_after)
_glyph_finish_before = '''        return true;
    }
    //label->visit(pRenderer, Mat4::IDENTITY, 0);'''
_glyph_finish_after = '''        if (androidProfileText) {
            androidTextTime[0] += textT1-textT0;
            androidTextTime[1] += textT2-textT1;
            androidTextTime[2] += androidNow()-textT2;
            ++androidTextCalls;
        }
        return true;
    }
    //label->visit(pRenderer, Mat4::IDENTITY, 0);'''
if _glyph_finish_after not in _renderer_text:
    _renderer_text = _renderer_text.replace(_glyph_finish_before, _glyph_finish_after)

_renderer_text = _renderer_text.replace('    const bool glyphBatch = p->getLabelType() == ResFont::LabelType::TTF &&', '    const bool glyphBatch = (p->getLabelType() == ResFont::LabelType::TTF || p->getLabelType() == ResFont::LabelType::BMFONT) &&')

_renderer_text = _renderer_text.replace('        const auto key = std::string("android:glyph:")+p->getRenderMode()->getName();\n        auto* mode = RenderMode::getByName(key);\n        if (!mode) {\n            mode = p->getRenderMode()->clone(key);\n            mode->setProgram(backend::Program::getBuiltinProgram(backend::ProgramType::LABEL_NORMAL));\n            mode->setColor("u_textColor", Color4B::WHITE);\n        }\n        updateRenderMode(mode);', '        auto* mode = p->getRenderMode();\n        if (p->getLabelType() == ResFont::LabelType::TTF) {\n            const auto key = std::string("android:glyph:")+mode->getName();\n            auto* glyphMode = RenderMode::getByName(key);\n            if (!glyphMode) {\n                glyphMode = mode->clone(key);\n                glyphMode->setProgram(backend::Program::getBuiltinProgram(backend::ProgramType::LABEL_NORMAL));\n                glyphMode->setColor("u_textColor", Color4B::WHITE);\n            }\n            mode = glyphMode;\n        }\n        updateRenderMode(mode);')

if _renderer_text != _renderer.read_text(encoding='utf-8-sig'):
    _renderer.write_text(_renderer_text, encoding='utf-8')

_label_header = engine / 'frameworks/cocos2d-x/cocos/2d/CCLabel.h'
_label_text = _label_header.read_text(encoding='utf-8-sig')
if 'bool androidGlyphLayoutDirty() const' not in _label_text:
    _label_header.write_text(_label_text.replace('    const Vector<SpriteBatchNode*>& androidGlyphBatches() {',
        '''    bool androidGlyphLayoutDirty() const { return _systemFontDirty || _contentDirty; }
    const Vector<SpriteBatchNode*>& androidGlyphBatches() {'''), encoding='utf-8')

replace('CMakeLists.txt', 'set(CC_USE_GFX LSTGX_USE_GFX)', 'set(CC_USE_GFX ${LSTGX_USE_GFX})')
_luajit_cmake = engine / 'frameworks/cocos2d-x/external/lua/luajit/CMakeLists.txt'
_luajit_text = _luajit_cmake.read_text(encoding='utf-8')
if 'if(ANDROID AND BOSSRUSH_LUAJIT_LIBRARY)' not in _luajit_text:
    _luajit_cmake.write_text(_luajit_text + '''
if(ANDROID AND BOSSRUSH_LUAJIT_LIBRARY)
  get_filename_component(BOSSRUSH_LUAJIT_INCLUDE "${BOSSRUSH_LUAJIT_LIBRARY}" DIRECTORY)
  set_target_properties(luajit PROPERTIES IMPORTED_LOCATION "${BOSSRUSH_LUAJIT_LIBRARY}"
    INTERFACE_INCLUDE_DIRECTORIES "${BOSSRUSH_LUAJIT_INCLUDE}")
endif()
''', encoding='utf-8')
# OpenAL 已支持 MONO8/STEREO8；旧解码器却在读取原作 PCM8 音效前将其拒绝。
replace('frameworks/Audio/AudioDecoderWav.cpp',
        'if (bit_depth != 16)', 'if (bit_depth != 8 && bit_depth != 16)')
replace('frameworks/Audio/AudioDecoderWav.cpp',
        'only support 16bit format, got ', 'only support 8/16bit PCM format, got ')
# 短音效在资源加载期解码为静态 PCM。流式 Source 每次重播都会清空队列、seek 并重新解码，
# 密集擦弹时这些操作发生在游戏线程；音乐和超过 1 MiB PCM 的长音效仍保持流式播放。
replace('frameworks/LSTG/Resource/ResAudio.cpp', '#include "../Audio/AudioEngine.h"',
        '#include "../Audio/AudioEngine.h"\n#include "../Audio/AudioSoundData.h"')
replace('frameworks/LSTG/Resource/ResAudio.cpp', '\tsource = audio::Source::createFromDecoder(d);', '''    constexpr int64_t soundPcmLimit = 1024 * 1024;
    const auto frames = d->getTotalFrames();
    const auto bytesPerFrame = d->getBytesPerFrame();
    if (getType() == ResourceType::SoundEffect && frames > 0 && bytesPerFrame > 0
        && frames <= soundPcmLimit / bytesPerFrame)
    {
        audio::SoundData pcm(static_cast<int>(frames), static_cast<int>(d->getSampleRate()),
            static_cast<int>(d->getBitDepth()), static_cast<int>(d->getChannelCount()));
        const auto bytes = frames * bytesPerFrame;
        if (pcm.getSize() != static_cast<size_t>(bytes)) return false;
        auto* target = static_cast<char*>(pcm.getData());
        int64_t filled = 0;
        while (filled < bytes)
        {
            const auto decoded = d->decode(target + filled, bytes - filled);
            if (decoded <= 0 || decoded > bytes - filled) return false;
            filled += decoded;
        }
        source = audio::Source::createFromSoundData(&pcm);
    }
    else source = audio::Source::createFromDecoder(d);''')
# 应用按 Choreographer 的显示时钟请求60帧；不能再在 GL 线程里叠加 Thread.sleep。
renderer_java = 'frameworks/cocos2d-x/cocos/platform/android/java/src/org/cocos/lib/CocosRenderer.java'
replace(renderer_java, '    private long mLastTickInNanoSeconds;', '''    private static volatile boolean externalFramePacing;
    public static void setExternalFramePacing(boolean enabled) { externalFramePacing = enabled; }
    private long mLastTickInNanoSeconds;''')
replace(renderer_java,
        'if (CocosRenderer.sAnimationInterval > CocosRenderer.FPS_CONTROL_THRESHOLD)',
        'if (!externalFramePacing && CocosRenderer.sAnimationInterval > CocosRenderer.FPS_CONTROL_THRESHOLD)')
replace('frameworks/LSTG/Object/GameObjectPropertyHash.cpp',
        '//#define PROP_OLD_STYLE', '#define PROP_OLD_STYLE')
replace('frameworks/LSTG/Object/GameObjectPropertyHash.cpp',
        '\t{ "res",\tGameObjectProperty::RES\t\t},',
        '\t// Sub 的 res 是普通 Lua 字段；游戏用它保存后处理纹理名。')
replace('frameworks/LSTG/Object/GameObjectPropertyHash.cpp', '''GameObjectProperty lstg::GameObjectPropertyHash(const char* key)
{
\tconst auto hash = ((const uint32_t*)key)[HASH_OFFSET];
\tconst auto it = prop_hash_map.find(hash);
\tif (it != prop_hash_map.end())
\t\treturn it->second;
\treturn GameObjectProperty::_KEY_NOT_FOUND;
}''', '''GameObjectProperty lstg::GameObjectPropertyHash(const char* key)
{
    const auto it = prop_map.find(key);
    return it != prop_map.end() ? it->second : GameObjectProperty::_KEY_NOT_FOUND;
}''')
replace('frameworks/LSTG/Object/GameObjectPropertyHash.cpp', '''\t// hack into lua
\tconst auto hash = ((const uint32_t*)s)[HASH_OFFSET];
\tconst auto it = prop_hash_map.find(hash);
\tif (it != prop_hash_map.end())
\t\treturn it->second;
\treturn GameObjectProperty::_KEY_NOT_FOUND;''', '\treturn GameObjectPropertyHash(s);')
replace('CMakeLists.txt', 'project(${APP_NAME})',
        'project(${APP_NAME})\ninclude_directories("${CMAKE_CURRENT_SOURCE_DIR}/frameworks/cocos2d-x/external/glad/include")')
replace('frameworks/cocos2d-x/external/CMakeLists.txt', 'configure_target_outdir(common)',
        'if(TARGET common)\n    configure_target_outdir(common)\nendif()')
replace('frameworks/cocos2d-x/external/openal/common/alstring.cpp',
        'namespace al {', '''namespace al {
// NDK r26 libc++ 尚未提供 lexicographical_compare_three_way。
template<class I, class J, class Compare>
auto androidLexCompare3(I first, I last, J other, J end, Compare compare) -> std::weak_ordering {
    for (; first != last && other != end; ++first, ++other) {
        auto result = compare(*first, *other);
        if (result != 0) return result;
    }
    return first == last ? (other == end ? std::weak_ordering::equivalent : std::weak_ordering::less)
                         : std::weak_ordering::greater;
}''')
replace('frameworks/cocos2d-x/external/openal/common/alstring.cpp',
        'return std::lexicographical_compare_three_way(', 'return androidLexCompare3(')
replace('frameworks/cocos2d-x/external/openal/common/alformat.hpp',
        '|| !__has_include(<format>)', '|| defined(__ANDROID__) || !__has_include(<format>)')
replace('frameworks/cocos2d-x/cocos/platform/android/java/src/org/cocos/lib/CocosGLSurfaceView.java',
        'this.setEGLContextClientVersion(2);', 'this.setEGLContextClientVersion(3);')
replace('frameworks/cocos2d-x/cocos/platform/android/java/src/org/cocos/lib/CocosGLSurfaceView.java',
        'this.setEGLContextClientVersion(3);',
        'this.setEGLContextClientVersion(3);\n        this.setPreserveEGLContextOnPause(true);')
replace('frameworks/cocos2d-x/cocos/platform/android/CCGLViewImpl-android.cpp',
        'auto desiredApi = cc::gfx::API::VULKAN;', 'auto desiredApi = cc::gfx::API::GLES3;')
replace('frameworks/cocos2d-x/cocos/platform/android/CCGLViewImpl-android.cpp',
        'bool GLViewImpl::initWithFullScreen(std::string_view viewName)\n{\n    return true;\n}',
        'bool GLViewImpl::initWithFullScreen(std::string_view viewName)\n{\n    return initWithRect(viewName, Rect::ZERO, 1.0f, false);\n}')
replace('frameworks/cocos2d-x/cocos/platform/android/CCGLViewImpl-android.cpp',
        'agent->setMultithreaded(configMT.asBool());', 'agent->setMultithreaded(false);')
replace('frameworks/cocos2d-x/cocos/platform/android/CCGLViewImpl-android.cpp',
        'if (agent && configMT.getType() == Value::Type::BOOLEAN)', 'if (agent)')
replace('frameworks/cocos2d-x/cocos/platform/android/javaactivity-android.cpp',
        '#include "platform/android/CCGLViewImpl-android.h"',
        '#include "platform/android/CCGLViewImpl-android.h"\n#ifdef CC_USE_GFX\n#include "renderer/backend/gfx/DeviceGFX.h"\n#endif')
replace('frameworks/cocos2d-x/cocos/platform/android/javaactivity-android.cpp',
        '#include "base/CCDirector.h"', '#include "base/CCDirector.h"\nvoid androidApplySwapInterval();')
replace('frameworks/cocos2d-x/cocos/platform/android/javaactivity-android.cpp',
        'glView->setFrameSize(w, h);',
        'glView->setFrameSize(w, h);\n#ifdef CC_USE_GFX\n        cocos2d::backend::DeviceGFX::setSwapchainInfo(nullptr, true, w, h);\n#endif')
replace('frameworks/cocos2d-x/cocos/platform/android/javaactivity-android.cpp',
        '    cocos2d::Application::getInstance()->applicationScreenSizeChanged(w, h);', '''    if (w <= 0 || h <= 0) return;
    auto* view = cocos2d::Director::getInstance()->getOpenGLView();
    if (view) {
        // Android 默认回调为空；系统栏、旋转及渲染档位改变后必须更新真实画布。
        view->setFrameSize(w, h);
#ifdef CC_USE_GFX
        cocos2d::backend::DeviceGFX::setSwapchainInfo(nullptr, true, w, h);
#endif
    }
    cocos2d::Director::getInstance()->getEventDispatcher()->dispatchCustomEvent("glview_window_resized");
    cocos2d::Application::getInstance()->applicationScreenSizeChanged(w, h);''')
replace('frameworks/cocos2d-x/cocos/platform/android/javaactivity-android.cpp',
        '    cocos2d::Application::getInstance()->applicationScreenSizeChanged(w, h);',
        '    cocos2d::Application::getInstance()->applicationScreenSizeChanged(w, h);\n    androidApplySwapInterval();')

# GLSurfaceView 已拥有 EGL 上下文及窗口，GFX 必须借用，不能再次创建或再次交换同一 Surface。
gpu = 'frameworks/cocos2d-x/external/gfx/backend/gfx-gles3/GLES3GPUContext.cpp'
replace('frameworks/cocos2d-x/external/gfx/backend/gfx-gles3/GLES3GPUObjects.h',
        'EGLint eglMajorVersion{0};', 'bool androidBorrowedContext{false};\n    EGLint eglMajorVersion{0};')
replace(gpu, '''    EGL_CHECK(eglDisplay = eglGetDisplay(EGL_DEFAULT_DISPLAY));''', '''#if CC_PLATFORM == CC_PLATFORM_ANDROID
    if (eglGetCurrentContext() != EGL_NO_CONTEXT) {
        androidBorrowedContext = true;
        eglDisplay = eglGetCurrentDisplay();
        eglDefaultContext = eglGetCurrentContext();
        eglDefaultSurface = eglGetCurrentSurface(EGL_DRAW);
        EGLint configId = 0, count = 0;
        eglQueryContext(eglDisplay, eglDefaultContext, EGL_CONFIG_ID, &configId);
        const EGLint attributes[] = { EGL_CONFIG_ID, configId, EGL_NONE };
        eglChooseConfig(eglDisplay, attributes, &eglConfig, 1, &count);
        _extensions = StringUtil::split(eglQueryString(eglDisplay, EGL_EXTENSIONS), " ");
        _sharedContexts[std::hash<std::thread::id>{}(std::this_thread::get_id())] = eglDefaultContext;
        bindContext(true);
        return true;
    }
#endif
    EGL_CHECK(eglDisplay = eglGetDisplay(EGL_DEFAULT_DISPLAY));''')
replace(gpu, 'void GLES3GPUContext::destroy() {', '''void GLES3GPUContext::destroy() {
    if (androidBorrowedContext) { _sharedContexts.clear(); return; }''')
replace(gpu, 'void GLES3GPUContext::present(const GLES3GPUSwapchain *swapchain) {',
        'void GLES3GPUContext::present(const GLES3GPUSwapchain *swapchain) {\n    if (androidBorrowedContext) return;')
swap = 'frameworks/cocos2d-x/external/gfx/backend/gfx-gles3/GLES3Swapchain.cpp'
replace(swap, '    _gpuSwapchain = ccnew GLES3GPUSwapchain;', '''    _gpuSwapchain = ccnew GLES3GPUSwapchain;
    if (context->androidBorrowedContext) {
        _gpuSwapchain->eglSurface = context->eglDefaultSurface;
    } else {''')
replace(swap, '    switch (_vsyncMode) {', '    }\n    switch (_vsyncMode) {')
replace(swap, 'void GLES3Swapchain::doDestroySurface() {', '''void GLES3Swapchain::doDestroySurface() {
    if (GLES3Device::getInstance()->context()->androidBorrowedContext) {
        _gpuSwapchain->eglSurface = EGL_NO_SURFACE; return;
    }''')

# 光栅 shader 只需 GLES 3.0；硬编码 310 会让 Mac 模拟器的硬件 GPU 编译失败。
replace('frameworks/cocos2d-x/cocos/renderer/backend/gfx/ProgramGFX.cpp',
        's.source = UtilsGFX::compileSPIRVtoGLSL(spirvCodes[stage.stage], 310, true);',
        '''const auto version = stage.stage == gfx::ShaderStageFlagBit::COMPUTE ? 310 : 300;
            s.source = UtilsGFX::compileSPIRVtoGLSL(spirvCodes[stage.stage], version, true);''')

# WebP与PNG服从同一个Alpha开关，LuaSTG使用未预乘纹理以支持原作加色混合。
replace('frameworks/cocos2d-x/cocos/platform/CCImage.cpp',
        'config.output.colorspace = config.input.has_alpha ? MODE_rgbA : MODE_RGB;',
        '''const bool premultiplied = config.input.has_alpha && PNG_PREMULTIPLIED_ALPHA_ENABLED;
        config.output.colorspace = config.input.has_alpha ? (premultiplied ? MODE_rgbA : MODE_RGBA) : MODE_RGB;''')
replace('frameworks/cocos2d-x/cocos/platform/CCImage.cpp',
        '''// we ask webp to give data with premultiplied alpha
        _hasPremultipliedAlpha = (config.input.has_alpha != 0);''',
        '''// WebP与PNG共用渲染器指定的Alpha模式。
        _hasPremultipliedAlpha = premultiplied;''')

# GLES 3 支持 NPOT 循环采样；修改描述符后必须更新真正绑定的不可变 sampler。
texture_gfx = 'frameworks/cocos2d-x/cocos/renderer/backend/gfx/TextureGFX.cpp'
replace(texture_gfx, 'const bool isPow2 = ISPOW2(_width) && ISPOW2(_height);',
        '''const auto api = gfx::Device::getInstance()->getGfxAPI();
    const bool legacy = api == gfx::API::GLES2 || api == gfx::API::WEBGL;
    const bool isPow2 = !legacy || (ISPOW2(_width) && ISPOW2(_height));''')
replace(texture_gfx, '_sinfo.addressW   = _sinfo.addressU;',
        '''_sinfo.addressW   = _sinfo.addressU;
    _sampler = gfx::Device::getInstance()->getSampler(_sinfo);''')

# 按文本复用仍空闲的 Label，避免 LIFO 每帧将稳定菜单文字换到另一份 Label 上重排。
replace('frameworks/Classes/LabelPool.cpp', '''			auto ret = it->second.back();
			it->second.popBack();''', '''            auto ret = it->second.back();
            for (auto* candidate : it->second) {
                if (candidate->getString() == str) { ret = candidate; break; }
            }
            it->second.eraseObject(ret);''')
# HUD文字从池中取出后立刻按ResFont当前请求对齐。原来先恢复字体模板的
# 默认对齐、随后又改回来，令稳定的居中/右对齐文字每帧重新生成字形布局。
# 只消除中间状态；字符串、尺寸、效果及其余字体设置仍逐次同步。
replace('frameworks/LSTG/Resource/ResFont.cpp', '#include "LabelPool.h"',
        '#include "LabelPool.h"\n#include "compat.h"')
replace('frameworks/LSTG/Resource/ResFont.cpp',
        '\ttarget->setAlignment(src->getHorizontalAlignment(), src->getVerticalAlignment());',
        '''    target->setAlignment(androidStableTextLayout ? getHAlign() : src->getHorizontalAlignment(),
        androidStableTextLayout ? getVAlign() : src->getVerticalAlignment());''')
replace('frameworks/LSTG/Renderer.cpp', '#include "Renderer.h"', '#include "Renderer.h"\n#include "compat.h"')
replace('frameworks/LSTG/RenderMode.cpp',
        'desc.destinationAlphaBlendFactor = backend::BlendFactor::ONE_MINUS_SRC_ALPHA;',
        '''desc.destinationAlphaBlendFactor =
        funcSrc == backend::BlendFactor::ONE && funcDst == backend::BlendFactor::ZERO
            ? backend::BlendFactor::ZERO : backend::BlendFactor::ONE_MINUS_SRC_ALPHA;''')
replace('frameworks/LSTG/Renderer.cpp', 'auto label = labelPool.getWithResFont(p, str);',
        '''const auto textT0 = androidProfileText ? androidNow() : 0.;
    auto label = labelPool.getWithResFont(p, str);
    const auto textT1 = androidProfileText ? androidNow() : 0.;''')
replace('frameworks/LSTG/Renderer.cpp', 'label->visit(pRenderer, proj.getInversed()*currentProjection, 0);',
        '''const auto textT2 = androidProfileText ? androidNow() : 0.;
    label->visit(pRenderer, proj.getInversed()*currentProjection, 0);
    if (androidProfileText) {
        androidTextTime[0] += textT1-textT0;
        androidTextTime[1] += textT2-textT1;
        androidTextTime[2] += androidNow()-textT2;
        ++androidTextCalls;
    }''')

# 空文本不进入Label缓存：CCLabel::alignText的空串分支不会清理上一段文字的atlas顶点。
replace('frameworks/LSTG/Renderer.cpp',
        'float x, float y, float width, float height, float scaleX, float scaleY)noexcept\n{',
        'float x, float y, float width, float height, float scaleX, float scaleY)noexcept\n{\n    if (str.empty()) return true;')

# Label::draw 已通过 _blendFunc 绘制整批字形，无须创建每个字的 Sprite 来改混合模式。
replace('frameworks/LSTG/Renderer.cpp', '''	label->setBlendFunc(func);
	if (p->getLabelType() == ResFont::LabelType::TTF)
	{
		// for TTF
		for (int i = 0; i < label->getStringLength(); ++i)
		{
			auto sp = label->getLetter(i);
			if (sp)
				sp->setBlendFunc(func);
		}
	}
	else''', '''    if (label->getBlendFunc() != func) label->setBlendFunc(func);
    if (p->getLabelType() != ResFont::LabelType::TTF)''')

# 普通 TTF 直接提交字库中的四边形，避免每一行文字独立 visit 和更新 GPU buffer。
# 描边、阴影、发光、系统字体等继续由 Cocos Label 绘制。
replace('frameworks/cocos2d-x/cocos/2d/CCLabel.h', 'virtual void updateContent();', '''virtual void updateContent();
    bool androidGlyphLayoutDirty() const { return _systemFontDirty || _contentDirty; }
    const Vector<SpriteBatchNode*>& androidGlyphBatches() {
        if (_systemFontDirty || _contentDirty) updateContent();
        return _batchNodes;
    }''')
replace('frameworks/LSTG/Renderer.cpp', '//#define BATCH_COMMAND', '#define BATCH_COMMAND')
# 连续同材质的精灵仍按原顺序合并；8192小于16位索引和Cocos VBO上限，减少微小命令块。
replace('frameworks/LSTG/Renderer.cpp', 'constexpr int limit = 512;', 'constexpr int limit = 8192;')
replace('frameworks/LSTG/Renderer.cpp', '#include "Global.h"', '#include "sprite_clip.h"\n#include "Global.h"')
replace('frameworks/LSTG/Renderer.cpp', '\tLMP.clear();\n\tRenderMode::modeMap.clear();',
        '\tLMP.clear();\n    androidResetSpriteClipping();\n\tRenderMode::modeMap.clear();')
replace('frameworks/LSTG/Renderer.cpp', '''void XRenderer::addXTCommand(XTrianglesCommand* cmd)
{
\tCCASSERT(bRenderStarted, "not in render!");''', '''void XRenderer::addXTCommand(XTrianglesCommand* cmd)
{
    CCASSERT(bRenderStarted, "not in render!");
    if (androidClipSprites && cmd->getVertexCount()==4 && cmd->getDesc()->programState->getCallbackUniforms().empty()) {
        const auto& projection=cmd->isSkipModelView() ? currentProjection : currentProjection*(*cmd->getMV());
        if (androidSpriteOutside(cmd->getVertices(),projection,cmd->getDesc()->programState->getProgram())) return;
    }''')
replace('frameworks/LSTG/Renderer.cpp', 'const auto size = triToDraw.size();',
        'const auto size = triToDraw.size();\n    if (androidProfileBatches) androidRecordSpriteBatch(size);')
# 完整覆盖缓冲区时允许驱动更换存储，避免等待上一帧的GPU读取；部分更新保留其余字节。
_gles_commands='frameworks/cocos2d-x/external/gfx/backend/gfx-gles3/GLES3Commands.cpp'
replace(_gles_commands,
        'static void uploadBufferData(GLenum target, GLintptr offset, GLsizeiptr length, const void *buffer) {',
        'static void uploadBufferData(GLenum target, GLintptr offset, GLsizeiptr length, const void *buffer, GLsizeiptr capacity) {')
replace(_gles_commands, '''    //NOTE: do not use GL_MAP_INVALIDATE_BUFFER_BIT here since it can be partially updated
    GL_CHECK(dst = glMapBufferRange(target, offset, length, GL_MAP_WRITE_BIT | GL_MAP_INVALIDATE_RANGE_BIT));''',
        '''    const auto invalidate = offset==0 && length==capacity ? GL_MAP_INVALIDATE_BUFFER_BIT : GL_MAP_INVALIDATE_RANGE_BIT;
    GL_CHECK(dst = glMapBufferRange(target, offset, length, GL_MAP_WRITE_BIT | invalidate));''')
for _buffer_target in ['GL_ARRAY_BUFFER','GL_ELEMENT_ARRAY_BUFFER','GL_UNIFORM_BUFFER','GL_SHADER_STORAGE_BUFFER']:
    replace(_gles_commands, f'uploadBufferData({_buffer_target}, offset, size, buffer);',
            f'uploadBufferData({_buffer_target}, offset, size, buffer, gpuBuffer->size);')
# 每批Map/Unmap会在模拟器中产生同步往返，在真机也可能等待正在使用的存储。
# 完整覆盖时换存储；部分更新仅写指定范围，不破坏同一buffer的其他字段或顶点。
_gles_source=(engine / _gles_commands).read_text(encoding='utf-8')
if 'extern "C" bool bossrushAndroidStreamUploads();' not in _gles_source:
    replace(_gles_commands, '#include "GLES3Commands.h"', '''#include "GLES3Commands.h"
#if defined(__ANDROID__)
extern "C" bool bossrushAndroidStreamUploads();
#endif''')
replace(_gles_commands, 'extern "C" bool bossrushAndroidStreamUploads();',
        'extern "C" bool bossrushAndroidStreamUploads();\nextern "C" bool bossrushAndroidUniformSubData();')
if 'if (bossrushAndroidStreamUploads())' not in _gles_source:
    replace(_gles_commands, '''static void uploadBufferData(GLenum target, GLintptr offset, GLsizeiptr length, const void *buffer, GLsizeiptr capacity) {
#if 0''', '''static void uploadBufferData(GLenum target, GLintptr offset, GLsizeiptr length, const void *buffer, GLsizeiptr capacity) {
#if defined(__ANDROID__)
    if (bossrushAndroidStreamUploads()) {
        if (offset == 0 && length == capacity) {
            GL_CHECK(glBufferData(target, capacity, buffer, GL_STREAM_DRAW));
        } else {
            GL_CHECK(glBufferSubData(target, offset, length, buffer));
        }
        return;
    }
#endif
#if 0''')
replace(_gles_commands, '        if (offset == 0 && length == capacity) {',
        '''        // 每份ProgramState已有独立UBO，小参数缓冲不必每次重新分配存储。
        if (offset == 0 && length == capacity && (target != GL_UNIFORM_BUFFER || !bossrushAndroidUniformSubData())) {''')
# 材质仍逐批有序绘制，只有顶点/索引上传集中到同一个16位索引数据块。
_cocos_renderer='frameworks/cocos2d-x/cocos/renderer/CCRenderer.cpp'
shutil.copy2(root / 'native/triangle_upload.inc', (engine / _cocos_renderer).with_name('AndroidTriangleUpload.inc'))
replace(_cocos_renderer, '#include "renderer/CCRenderer.h"', '''#include "renderer/CCRenderer.h"
#if defined(__ANDROID__)
extern "C" bool bossrushAndroidGroupedUploads();
#endif''')
replace(_cocos_renderer, '''    for (int i = 0; i < batchesTotal; ++i)
    {
        const auto& tb = _triBatchesToDraw[i];
        size_t vTotal  = 0;''', '''#if defined(__ANDROID__)
    if (bossrushAndroidGroupedUploads()) {
#include "AndroidTriangleUpload.inc"
    } else
#endif
    for (int i = 0; i < batchesTotal; ++i)
    {
        const auto& tb = _triBatchesToDraw[i];
        size_t vTotal  = 0;''')
# 雾切换复用默认状态的存储；普通setProgram仍保留原有重建语义。
replace('frameworks/LSTG/RenderMode.h',
        'void setProgram(cocos2d::backend::Program* program);',
        'void setProgram(cocos2d::backend::Program* program);\n        void setProgramCached(cocos2d::backend::Program* program);')
replace('frameworks/LSTG/RenderMode.h',
        'cocos2d::backend::ProgramState* defaultState = nullptr;',
        '''cocos2d::backend::ProgramState* defaultState = nullptr;
        bool androidReuseProgramState = false;
        cocos2d::Map<cocos2d::backend::Program*, cocos2d::backend::ProgramState*> androidProgramStates;''')
replace('frameworks/LSTG/RenderMode.cpp', '#include "RenderMode.h"',
        '#include "RenderMode.h"\n#include "compat.h"')
replace('frameworks/LSTG/RenderMode.cpp', 'void RenderMode::setProgram(Program* program)',
        '''void RenderMode::setProgramCached(Program* program)
{
    if (!program || program == _program) return;
    if (defaultState) androidProgramStates.insert(_program, defaultState);
    androidReuseProgramState = true;
    setProgram(program);
    androidReuseProgramState = false;
}

void RenderMode::setProgram(Program* program)''')
replace('frameworks/LSTG/RenderMode.cpp',
        'defaultState = new backend::ProgramState(_program);',
        '''if (androidReuseProgramState && androidProgramStates.find(_program) != androidProgramStates.end()) {
        defaultState = androidProgramStates.at(_program);
        defaultState->retain();
        ++androidFogStatesReused;
    } else {
        defaultState = new backend::ProgramState(_program);
        if (androidReuseProgramState) ++androidFogStatesCreated;
    }''')
replace('frameworks/LSTG/RenderMode.cpp',
        'defaultState->getVertexUniformBuffer(&vertUniformBuffer, vertUniformBufferSize);',
        '''defaultState->getVertexUniformBuffer(&vertUniformBuffer, vertUniformBufferSize);
    // 与新建ProgramState的零初始化一致，不能带回上一帧/另一套雾的uniform。
    if (androidReuseProgramState) {
        if (fragUniformBuffer) std::memset(fragUniformBuffer, 0, fragUniformBufferSize);
        if (vertUniformBuffer) std::memset(vertUniformBuffer, 0, vertUniformBufferSize);
    }''')
# IA只缓存布局与缓冲，数量和偏移仍逐次交给draw(info)，不拆分等价的GPU绑定。
_gfx_commands='frameworks/cocos2d-x/cocos/renderer/backend/gfx/CommandBufferGFX.cpp'
_gfx_commands_h='frameworks/cocos2d-x/cocos/renderer/backend/gfx/CommandBufferGFX.h'
shutil.copy2(root / 'native/input_assembler_key.h', (engine / _gfx_commands).with_name('AndroidInputAssemblerKey.h'))
replace(_gfx_commands,'#include <algorithm>','''#include <algorithm>
#include "AndroidInputAssemblerKey.h"
#if defined(__ANDROID__)
extern "C" bool bossrushAndroidReuseInputAssemblers();
extern "C" void bossrushAndroidRecordInputAssembler(bool hit);
extern "C" void bossrushAndroidRecordInputAssemblerCache(size_t size);
#endif''')
replace(_gfx_commands_h,'cc::RefMap<uint32_t, cc::gfx::InputAssembler*>',
        'cc::RefMap<uint64_t, cc::gfx::InputAssembler*>')
replace(_gfx_commands_h,'std::unordered_map<uint32_t, cc::RefVector<cc::gfx::Buffer*>>',
        'std::unordered_map<uint64_t, cc::RefVector<cc::gfx::Buffer*>>')
replace(_gfx_commands,'''    const auto iaKey = XXH32(_inputAssemblerHash.data(), sizeof(void*) * (useIndex ? 3 : 2), 0) +
                       XXH32(&drawInfo, sizeof(drawInfo), 0);''','''    const auto bindingHash=XXH32(_inputAssemblerHash.data(), sizeof(void*) * (useIndex ? 3 : 2), 0);
#if defined(__ANDROID__)
    const bool reuseBindings=bossrushAndroidReuseInputAssemblers();
#else
    const bool reuseBindings=false;
#endif
    const auto iaKey=bossrush::inputAssemblerKey(bindingHash,
        reuseBindings ? 0 : XXH32(&drawInfo, sizeof(drawInfo), 0),reuseBindings);''')
replace(_gfx_commands,'''        _cb->bindInputAssembler(it->second);
        _usedInputAssemblers.insert(iaKey, it->second);''','''        _cb->bindInputAssembler(it->second);
        _usedInputAssemblers.insert(iaKey, it->second);
#if defined(__ANDROID__)
        bossrushAndroidRecordInputAssembler(true);
#endif''')
replace(_gfx_commands,'''        _inputAssemblers.insert(iaKey, inputAssembler);''','''        _inputAssemblers.insert(iaKey, inputAssembler);
#if defined(__ANDROID__)
        bossrushAndroidRecordInputAssembler(false);
#endif''')
replace(_gfx_commands,'''    _inputAssemblers     = _usedInputAssemblers;''','''    _inputAssemblers     = _usedInputAssemblers;
#if defined(__ANDROID__)
    bossrushAndroidRecordInputAssemblerCache(_inputAssemblers.size());
#endif''')
# 普通精灵已在入队前变换顶点。合批不能再次乘对象池中可能残留的模型矩阵。
replace('frameworks/LSTG/Renderer.cpp',
        'xtc->getMV()->transformPoint(&(_verts.back().vertices));',
        'if (!xtc->isSkipModelView()) xtc->getMV()->transformPoint(&(_verts.back().vertices));')
replace('frameworks/LSTG/Renderer.cpp',
        '*cmd->getMV() = Mat4::IDENTITY;', '*cmd->getMV() = Mat4::IDENTITY;\n    cmd->setSkipModelView(true);')
replace('frameworks/LSTG/Renderer.cpp', '''	renderTargetStack.pop_back();
	rt->end();

	return true;''', '''    renderTargetStack.pop_back();
    rt->end();
    // Sub 的 PopRenderTarget 保持当前视口/投影；Cocos 会恢复进入 RT 前的值。
    const auto viewport = currentVP;
    const auto projection = currentProjection;
    pushCallbackCommand([this, viewport, projection]() {
        pRenderer->setViewPort(viewport.x, viewport.y, viewport.w, viewport.h);
        Director::getInstance()->loadMatrix(MATRIX_STACK_TYPE::MATRIX_STACK_PROJECTION, projection);
    });
    return true;''')
replace('frameworks/LSTG/Renderer.cpp', '''	const auto mt = currentProjection;
	pushCallbackCommand([=]()
	{
		// RenderTexture::onEnd will restore viewport to default, set again
		pRenderer->setViewPort(currentVP.x, currentVP.y, currentVP.w, currentVP.h);''', '''    const auto mt = currentProjection;
    const auto viewport = currentVP;
    pushCallbackCommand([this, mt, viewport]()
    {
        // 捕获调用时的视口，不能延迟读取下一次 SetViewMode 改写后的 currentVP。
        pRenderer->setViewPort(viewport.x, viewport.y, viewport.w, viewport.h);''')
replace('frameworks/LSTG/Renderer.cpp', '#include "compat.h"',
        '#include "compat.h"\n#include "2d/CCSpriteBatchNode.h"\n#include "renderer/CCTextureAtlas.h"\n#include "renderer/backend/Program.h"')
# GFX用近端不透明矩形模拟局部颜色清屏。清屏不能把深度0写入窗口并遮住后续二维绘制。
# RT组会恢复进入前的深度状态，必须在实际执行时保存/恢复，而非在Lua入队时读取旧状态。
replace('frameworks/LSTG/Renderer.cpp', '\tframeBufferStart();', '''\tframeBufferStart();
    // LuaSTG从二维绘制开始；三维调用随后显式启用深度。避免继承Cocos默认ALL状态。
    // 放在frameBufferStart后，使离屏窗口的整个命令组也有相同起始状态。
    pushCallbackCommand([this]() {
        pRenderer->setDepthTest(false);
        pRenderer->setDepthWrite(false);
        pRenderer->setStencilTest(false);
    });''')
replace('frameworks/LSTG/Renderer.cpp', '#include "Renderer.h"',
        '#include "Renderer.h"\n#include <array>\n#include <memory>')
# 已有仅深度保护的缓存也按同一构建入口升级，仍保留原源码上下文校验。
if 'std::make_shared<std::array<bool, 2>>()' in (engine / 'frameworks/LSTG/Renderer.cpp').read_text(encoding='utf-8-sig'):
    replace('frameworks/LSTG/Renderer.cpp', 'std::make_shared<std::array<bool, 2>>()',
            'std::make_shared<std::array<bool, 3>>()')
    replace('frameworks/LSTG/Renderer.cpp',
            '(*clearDepthState)[1] = pRenderer->getDepthWrite();',
            '(*clearDepthState)[1] = pRenderer->getDepthWrite();\n            (*clearDepthState)[2] = pRenderer->getStencilTest();')
    replace('frameworks/LSTG/Renderer.cpp',
            '            pRenderer->setDepthWrite(false);\n        });\n\t\tconst auto projBak',
            '            pRenderer->setDepthWrite(false);\n            pRenderer->setStencilTest(false);\n        });\n\t\tconst auto projBak')
    replace('frameworks/LSTG/Renderer.cpp', 'pRenderer->setDepthWrite((*clearDepthState)[1]);',
            'pRenderer->setDepthWrite((*clearDepthState)[1]);\n            pRenderer->setStencilTest((*clearDepthState)[2]);')
replace('frameworks/LSTG/Renderer.cpp', '''#else
\t\tconst auto projBak = currentProjection;
\t\tsetProjection(clearRectProj);''', '''#else
        const auto clearDepthState = std::make_shared<std::array<bool, 3>>();
        pushCallbackCommand([this, clearDepthState]() {
            (*clearDepthState)[0] = pRenderer->getDepthTest();
            (*clearDepthState)[1] = pRenderer->getDepthWrite();
            (*clearDepthState)[2] = pRenderer->getStencilTest();
            pRenderer->setDepthTest(false);
            pRenderer->setDepthWrite(false);
            pRenderer->setStencilTest(false);
        });
\t\tconst auto projBak = currentProjection;
\t\tsetProjection(clearRectProj);''')
replace('frameworks/LSTG/Renderer.cpp', '''\t\tsetProjection(projBak);
#endif
\t}
}

bool XRenderer::setViewport''', '''\t\tsetProjection(projBak);
        pushCallbackCommand([this, clearDepthState]() {
            pRenderer->setDepthTest((*clearDepthState)[0]);
            pRenderer->setDepthWrite((*clearDepthState)[1]);
            pRenderer->setStencilTest((*clearDepthState)[2]);
        });
#endif
\t}
}

bool XRenderer::setViewport''')
# 深度测试与模板测试是独立开关，GFX不能用DEPTH_TEST判断是否启用模板。
replace('frameworks/cocos2d-x/cocos/renderer/backend/gfx/DepthStencilStateGFX.cpp',
        '''    // stencil test
    if (bitmask::any(dsFlags, DepthStencilFlags::DEPTH_TEST))''',
        '''    // stencil test
    if (bitmask::any(dsFlags, DepthStencilFlags::STENCIL_TEST))''')
replace('frameworks/LSTG/Renderer.cpp', '''	flushTriangles();
	updateRenderMode(p->getRenderMode());

	// use temprary label''', '''    const bool glyphBatch = (p->getLabelType() == ResFont::LabelType::TTF || p->getLabelType() == ResFont::LabelType::BMFONT) &&
        !p->isOutlined() && !p->isShadowed() && !p->isGlowed() && !p->isBold() &&
        !p->isUnderlined() && !p->isStrikethrough() && !p->getTTFConfig().distanceFieldEnabled;
    if (!glyphBatch) {
        flushTriangles();
        updateRenderMode(p->getRenderMode());
    }

    // use temprary label''')
replace('frameworks/LSTG/Renderer.cpp', '''	//label->visit(pRenderer, Mat4::IDENTITY, 0);''', '''    if (glyphBatch) {
        const auto textT2 = androidProfileText ? androidNow() : 0.;
        auto* mode = p->getRenderMode();
        if (p->getLabelType() == ResFont::LabelType::TTF) {
            const auto key = std::string("android:glyph:")+mode->getName();
            auto* glyphMode = RenderMode::getByName(key);
            if (!glyphMode) {
                glyphMode = mode->clone(key);
                glyphMode->setProgram(backend::Program::getBuiltinProgram(backend::ProgramType::LABEL_NORMAL));
                glyphMode->setColor("u_textColor", Color4B::WHITE);
            }
            mode = glyphMode;
        }
        updateRenderMode(mode);
        if (androidProfileTextLayout) {
            ++androidTextLayoutRequests;
            if (label->androidGlyphLayoutDirty()) ++androidTextLayoutRebuilds;
        }
        const auto& batches = label->androidGlyphBatches();
        const auto transform = label->getNodeToParentTransform();
        const auto color = p->getColor();
        for (auto* batch : batches) {
            auto* atlas = batch->getTextureAtlas();
            for (ssize_t i = 0; i < atlas->getTotalQuads(); ++i) {
                auto* quad = LMP.getQuad();
                *quad = atlas->getQuads()[i];
                for (auto* v : { &quad->tl, &quad->tr, &quad->bl, &quad->br }) {
                    transform.transformPoint(&v->vertices);
                    v->colors.r = (v->colors.r*color.r+127)/255;
                    v->colors.g = (v->colors.g*color.g+127)/255;
                    v->colors.b = (v->colors.b*color.b+127)/255;
                    v->colors.a = (v->colors.a*color.a+127)/255;
                }
                renderTexture(atlas->getTexture(), quad);
            }
        }
        if (androidProfileText) {
            androidTextTime[0] += textT1-textT0;
            androidTextTime[1] += textT2-textT1;
            androidTextTime[2] += androidNow()-textT2;
            ++androidTextCalls;
        }
        return true;
    }
    //label->visit(pRenderer, Mat4::IDENTITY, 0);''')

# 位图文字同样把颜色乘进最终顶点，Label 本身保持白色，防止透明度被乘两次。
replace('frameworks/LSTG/Renderer.cpp',
        '\t\tlabel->setOpacity(p->getColor().a);\n\t\tlabel->setColor(Color3B(p->getColor()));',
        '''        const auto fontColor = glyphBatch ? Color4B::WHITE : p->getColor();
        label->setOpacity(fontColor.a);
        label->setColor(Color3B(fontColor));''')

# uniform setters 原本逐字段同步上传 GPU（文字每帧上千次）。在 CPU 合并字段，
# 真正绑定该 uniform block 时一次提交；相同数据不重复上传。仅作用于 CPU 写入的 UBO。
buffer_h = 'frameworks/cocos2d-x/cocos/renderer/backend/gfx/BufferGFX.h'
buffer_cpp = 'frameworks/cocos2d-x/cocos/renderer/backend/gfx/BufferGFX.cpp'
replace(buffer_h, '#include "renderer/backend/Buffer.h"',
        '#include "renderer/backend/Buffer.h"\n#include <vector>')
if 'cc::gfx::Buffer* getHandler() const;' not in (engine / buffer_h).read_text(encoding='utf-8'):
    replace(buffer_h, 'cc::gfx::Buffer* getHandler() const { return _buffer; }',
            'cc::gfx::Buffer* getHandler() const { flushAndroidUniforms(); return _buffer; }')
replace(buffer_h, 'void updateInfo();', '''void updateInfo();
    void flushAndroidUniforms() const;
    mutable std::vector<unsigned char> _androidUniformData;
    mutable bool _androidUniformDirty = false;''')
replace(buffer_cpp, '#include <cassert>', '#include <cassert>\n#include <cstring>')
replace(buffer_cpp, "    // NOTE: 'offset' requires modified gfx\n    _buffer->update(data, size, offset);", '''    if (_buffer->getUsage() == gfx::BufferUsageBit::UNIFORM) {
        if (_androidUniformData.empty()) {
            _androidUniformData.resize(_size, 0);
            _androidUniformDirty = true;
        }
        auto* destination = _androidUniformData.data()+offset;
        if (std::memcmp(destination, data, size)) {
            std::memcpy(destination, data, size);
            _androidUniformDirty = true;
        }
        return;
    }
    // NOTE: 'offset' requires modified gfx
    _buffer->update(data, size, offset);''')
replace(buffer_cpp, 'CC_BACKEND_END', '''void BufferGFX::flushAndroidUniforms() const {
    if (_androidUniformDirty && _buffer) {
        _buffer->update(_androidUniformData.data(), _androidUniformData.size(), 0);
        _androidUniformDirty = false;
    }
}

CC_BACKEND_END''')

# 相同内容的只读UBO跨临时ProgramState共享不可变GPU快照，保留每个所有者的强引用。
shutil.copy2(root / 'native/uniform_snapshot_cache.h', (engine / buffer_cpp).with_name('AndroidUniformSnapshotCache.h'))
shutil.copy2(root / 'native/uniform_snapshot_gfx.inc', (engine / buffer_cpp).with_name('AndroidUniformSnapshotGFX.inc'))
replace(buffer_h, 'cc::gfx::Buffer* getHandler() const { flushAndroidUniforms(); return _buffer; }',
        'cc::gfx::Buffer* getHandler() const;')
replace(buffer_h, 'cc::gfx::Buffer* getHandler() const;',
        'cc::gfx::Buffer* getHandler() const;\n    cc::gfx::Buffer* getReadOnlyUniformHandler() const;')
replace(buffer_h, 'mutable bool _androidUniformDirty = false;',
        'mutable bool _androidUniformDirty = false;\n    mutable cc::IntrusivePtr<cc::gfx::Buffer> _androidSharedUniform;')
replace(buffer_cpp, '#include <cstring>', '''#include <cstring>
#if defined(__ANDROID__)
#include "AndroidUniformSnapshotCache.h"
#include "xxhash/xxhash.h"
#endif''')
replace(buffer_cpp, 'BufferGFX::~BufferGFX()', '#include "AndroidUniformSnapshotGFX.inc"\n\nBufferGFX::~BufferGFX()')
replace('frameworks/cocos2d-x/cocos/renderer/backend/gfx/ProgramGFX.cpp', '''            const auto& block = blocks.at(infoEx.at(name).index);
            if (buffer && block.set == set)
            {
                ds->bindBuffer(it.first, buffer->getHandler(), idx);''', '''            const auto& block = blocks.at(infoEx.at(name).index);
            if (buffer && block.set == set)
            {
#if defined(__ANDROID__)
                ds->bindBuffer(it.first, buffer->getReadOnlyUniformHandler(), idx);
#else
                ds->bindBuffer(it.first, buffer->getHandler(), idx);
#endif''')
replace(_gfx_commands, '#include "BufferGFX.h"', '''#include "BufferGFX.h"
#if defined(__ANDROID__)
extern "C" void bossrushAndroidBeginUniformFrame();
extern "C" void bossrushAndroidEndUniformFrame();
extern "C" void bossrushAndroidClearUniformSnapshots();
#endif''')
replace(_gfx_commands, '#include "base/CCEventDispatcher.h"', '#include "base/CCEventDispatcher.h"\n#include "base/CCEventType.h"')
replace(_gfx_commands, '''    // get the primary command buffer
    _cb''', '''#if defined(__ANDROID__)
    bossrushAndroidClearUniformSnapshots();
    Director::getInstance()->getEventDispatcher()->addCustomEventListener(
        EVENT_RENDERER_RECREATED, [](EventCustom*) { bossrushAndroidClearUniformSnapshots(); });
#endif
    // get the primary command buffer
    _cb''')
replace(_gfx_commands, '''CommandBufferGFX::~CommandBufferGFX()
{''', '''CommandBufferGFX::~CommandBufferGFX()
{
#if defined(__ANDROID__)
    bossrushAndroidClearUniformSnapshots();
#endif''')
replace(_gfx_commands, '''    _cb->begin();
    return true;''', '''    _cb->begin();
#if defined(__ANDROID__)
    bossrushAndroidBeginUniformFrame();
#endif
    return true;''')
replace(_gfx_commands, '''    gfx::Device::getInstance()->present();''', '''    gfx::Device::getInstance()->present();
#if defined(__ANDROID__)
    bossrushAndroidEndUniformFrame();
#endif''')

for relative in ['frameworks/LSTG/Resource/ResFont.cpp', 'frameworks/LSTG/Resource/ResFont.h']:
    replace(relative, 'unordered_map<char, GlyphInfo>', 'unordered_map<uint32_t, GlyphInfo>')
replace('frameworks/LSTG/Resource/ResFont.cpp', '\t\t\tchar c;', '\t\t\tuint32_t c = 0;')
replace('frameworks/LSTG/Resource/ResFont.cpp',
        '&c, &x, &y, &w, &h, &left_offset, &right_offset',
        'reinterpret_cast<char*>(&c), &x, &y, &w, &h, &left_offset, &right_offset')
replace('frameworks/LSTG/Resource/ResFont.cpp', 'c = static_cast<char>(c_hex);',
        'c = static_cast<uint32_t>(c_hex);')
target = engine / 'CMakeLists.txt'
text = target.read_text(encoding='utf-8')
marker = '# Boss Rush HD Android bridge'
if marker not in text:
    target.write_text(text + '\n' + marker + '\nif(ANDROID)\n'
                      '  target_sources(cocos2dlua PRIVATE android/bridge.cpp android/compat.cpp)\n'
                      '  target_include_directories(cocos2dlua PRIVATE android)\nendif()\n', encoding='utf-8')
copy = engine / 'android'
copy.mkdir(exist_ok=True)
for p in (root / 'native').glob('*'):
    shutil.copy2(p, copy / p.name)

replace('frameworks/LSTG/Object/GameObject.h', 'bool hide = false;',
        'bool hide = false;\n\t\tint androidWorld = 15;\n\t\tbool androidNoPause = false;\n\t\tbool androidFrozen = false;')
replace('frameworks/LSTG/Object/GameObject.cpp', 'hide = false;\n\ttimer = 0;',
        'hide = false;\n\tandroidWorld = 15; androidNoPause = false; androidFrozen = false;\n\ttimer = 0;')
manager = 'frameworks/LSTG/Object/GameObjectManager.cpp'
replace('frameworks/LSTG/Object/GameObjectManager.h', '#include "GameObjectPool.h"',
        '#include "GameObjectPool.h"\n#include "source_draw_order.h"')
replace('frameworks/LSTG/Object/GameObjectManager.h', '#include "source_draw_order.h"',
        '#include "source_draw_order.h"\n#include "object_iteration.h"')
# ObjList的下一对象查询复用所属集合节点，避免逐弹重新做红黑树find。
# 所有插入/删除均维护索引；Lua回调前计算next的原有时机及错误检查保持不变。
replace('frameworks/LSTG/Object/GameObjectManager.h',
        'std::array<std::set<GameObject*, less_obj>, LGOBJ_GROUPCNT> colliList;',
        'std::array<std::set<GameObject*, less_obj>, LGOBJ_GROUPCNT> colliList;\n'
        '        bossrush::ObjectGroupIndex<decltype(colliList), LGOBJ_MAXCNT> androidObjectGroups;')
replace(manager, 'colliList[p->cm->getDataColli()->group].erase(p);',
        'androidObjectGroups.erase(colliList,p->cm->getDataColli()->group,p);')
replace(manager, 'colliList[old].erase(p);', 'androidObjectGroups.erase(colliList,old,p);')
replace(manager, 'colliList[0].insert(p);', 'androidObjectGroups.insert(colliList,0,p);')
replace(manager, 'colliList[group].insert(p);', 'androidObjectGroups.insert(colliList,group,p);')
replace(manager, 'auto it = colliList[groupId].find(p);',
        'auto it = androidObjectGroups.find(colliList,groupId,p);')
replace('frameworks/LSTG/Object/GameObjectManager.h',
        '\t\t\treturn (p1->layer < p2->layer) || ((p1->layer == p2->layer) && (p1->uid < p2->uid));',
        '\t\t\tif(p1->layer!=p2->layer)return p1->layer<p2->layer;\n'
        '\t\t\treturn bossrush::sourceDrawBefore(p1->luaID,p1->uid,p2->luaID,p2->uid);')
replace(manager, '\tp->uid = _iUid++;', '\tp->uid = _iUid++;\n\tbossrush::sourceDrawOrders[p->luaID]={};')
_order_cpp=engine/manager
_order_source=_order_cpp.read_text(encoding='utf-8-sig')
_order_source=re.sub(r'\n// BossRushSourceOrderBegin\n.*?// BossRushSourceOrderEnd\n?', '\n',_order_source,flags=re.S)
_order_source=_order_source.rstrip()+'\n\n'+(root/'native/source_order_methods.inc').read_text(encoding='utf-8')+'\n'
if _order_source!=_order_cpp.read_text(encoding='utf-8-sig'):
    _order_cpp.write_text(_order_source,encoding='utf-8')
# LuaJIT 在 Android 上用外部展开传播 Lua 错误；Lua 回调跨越 noexcept 会直接终止进程。
for relative in ['frameworks/LSTG/Object/GameObjectManager.cpp', 'frameworks/LSTG/Object/GameObjectManager.h']:
    target = engine / relative
    source = target.read_text(encoding='utf-8-sig')
    updated = re.sub(r'\bnoexcept\b', '', source)
    if updated != source:
        target.write_text(updated, encoding='utf-8')
# 复用退役的Lua实例表；原生对象仍走allocateObject，保留新UID、出生顺序和完整组件重置。
# 不把存活对象留在旧更新位置，否则由Boss帧创建的弹体可能晚一帧更新。
replace('frameworks/LSTG/Object/GameObjectManager.h',
        'int New(lua_State* L) ;', 'int New(lua_State* L) ;\n\t\tint NewFromTable(lua_State* L);')
_manager=engine/'frameworks/LSTG/Object/GameObjectManager.cpp'
_manager_source=_manager.read_text(encoding='utf-8-sig')
if 'int GameObjectManager::NewFromTable(' not in _manager_source:
    _start=_manager_source.index('int GameObjectManager::New(lua_State* L)')
    _end=_manager_source.index('//TODO:',_start)
    _new=_manager_source[_start:_end]
    _reused=_new.replace('GameObjectManager::New(', 'GameObjectManager::NewFromTable(',1)
    _reused=_reused.replace('{\n','{\n\tluaL_checktype(L, 2, LUA_TTABLE);\n',1)
    _allocation='lua_createtable(L, 2, 0);'
    if _reused.count(_allocation)!=1:raise RuntimeError('实例表复用补丁的New上下文不匹配')
    _reused=_reused.replace(_allocation,'lua_pushvalue(L, 2); lua_remove(L, 2);',1)
    _manager.write_text(_manager_source[:_end]+_reused+_manager_source[_end:],encoding='utf-8')

replace(manager, '#include "GameObjectManager.h"', '#include "GameObjectManager.h"\n#include "compat.h"')
replace(manager, 'if (!p1->colli || !p2->colli)',
        'if (!(p1->androidWorld & p2->androidWorld) || !p1->colli || !p2->colli)')
replace(manager, 'inDoFrame = true;\n\tGetObjectTable(L);',
        'inDoFrame = true;\n\tandroidCurrentSuperPause = androidSuperPause;\n'
        '\tif (androidSuperPause > 0) --androidSuperPause;\n\tGetObjectTable(L);')
replace(manager, 'currentObj = p;\n\t\tif (p->cls->isDefaultFrame)',
        'p->androidFrozen = androidCurrentSuperPause > 0 && !p->androidNoPause;\n'
        '\t\tif (p->androidFrozen) continue;\n\t\tcurrentObj = p;\n\t\tif (p->cls->isDefaultFrame)')
replace(manager, 'if (!p->hide)\n\t\t{\n\t\t\tcurrentObj = p;',
        'if (!p->hide && (p->androidWorld & androidWorldFlag))\n\t\t{\n\t\t\tcurrentObj = p;')
replace(manager, 'p->timer++;\n\t\tp->cm->updateAni();\n\t\tp->ani_timer++;',
        'if (!p->androidFrozen) {\n\t\t\tp->timer++;\n\t\t\tp->cm->updateAni();\n\t\t\tp->ani_timer++;\n\t\t}')
# 世界位和超级暂停必须进入原生对象属性，不能只给 Lua 空实现。
p = engine / manager
text = p.read_text(encoding='utf-8')
key = 'const char* key = luaL_checklstring(L, 2, &strlen);'
get, set_ = text.split('int GameObjectManager::SetAttr(lua_State* L)', 1)
if 'strcmp(key, "world")' not in get:
    get = get.replace(key, key + '\n\tif (!strcmp(key, "world")) { lua_pushinteger(L, p->androidWorld); return 1; }'
                      '\n\tif (!strcmp(key, "nopause")) { lua_pushboolean(L, p->androidNoPause); return 1; }')
if 'strcmp(key, "world")' not in set_:
    set_ = set_.replace(key, key + '\n\tif (!strcmp(key, "world")) { p->androidWorld = luaL_checkinteger(L, 3); return 0; }'
                       '\n\tif (!strcmp(key, "nopause")) { p->androidNoPause = lua_toboolean(L, 3); return 0; }')
updated = get + 'int GameObjectManager::SetAttr(lua_State* L)' + set_
if updated != text:
    p.write_text(updated, encoding='utf-8')
pool = 'frameworks/LSTG/Object/GameObjectPool.cpp'
# Sub GameObject::isInRect包含四条边；x的严格不等式会删除停在±224的出生母弹。
# https://github.com/Legacy-LuaSTG-Engine/LuaSTG-Sub/blob/master/LuaSTG/LuaSTG/GameObject/GameObject.hpp
# 同时覆盖串行组件、批量边界、BoxCheck和曲线使用的IsInBound。
replace(pool, 'x[i] > l && x[i] < r && y[i] > b && y[i] < t',
        'x[i] >= l && x[i] <= r && y[i] >= b && y[i] <= t')
replace(pool, 'x[id] > l && x[id] < r && y[id] > b && y[id] < t',
        'x[id] >= l && x[id] <= r && y[id] >= b && y[id] <= t')
replace('frameworks/LSTG/Component/ComponentManager.cpp',
        'l < PROP(x) && PROP(x) < r && b < PROP(y) && PROP(y) < t',
        'l <= PROP(x) && PROP(x) <= r && b <= PROP(y) && PROP(y) <= t')
replace('frameworks/LSTG/Object/GameObjectManager.h',
        '_boundLeft < x && x < _boundRight && _boundBottom < y && y < _boundTop',
        '_boundLeft <= x && x <= _boundRight && _boundBottom <= y && y <= _boundTop')
p = engine / pool
text = p.read_text(encoding='utf-8-sig')
if 'if (!obj[i]->androidFrozen)' not in text:
    a, b = text.split('void GameObjectPool::update(size_t begin, size_t end)', 1)
    body, rest = b.split('cocos2d::Vec2 GameObjectPool::getPosition', 1)
    body = body.replace('for (auto i = begin; i < end; ++i)\n',
                        'for (auto i = begin; i < end; ++i)\n\t\tif (!obj[i]->androidFrozen)\n')
    p.write_text(a + 'void GameObjectPool::update(size_t begin, size_t end)' + body +
                 'cocos2d::Vec2 GameObjectPool::getPosition' + rest, encoding='utf-8')
# 速度积分直接写对象池，绕过 Lua 属性的变换失效标记。
# 自绘类在 DefaultRenderFunc 中按需重算矩阵，空场时也必须看到实际移动。
replace(pool, '''\tfor (auto i = begin; i < end; ++i)
\t\tif (!obj[i]->androidFrozen)
\t\tif (navi[i] && (dx[i] != 0 || dy[i] != 0))
\t\t\trot[i] = atan2(dy[i], dx[i]);''', '''\tfor (auto i = begin; i < end; ++i)
\t{
\t\tif (obj[i]->androidFrozen)
\t\t\tcontinue;
\t\tconst bool moved = dx[i] != 0 || dy[i] != 0;
\t\tif (navi[i] && moved)
\t\t\trot[i] = atan2(dy[i], dx[i]);
\t\tif (moved || omega[i] != 0)
\t\t\tobj[i]->cm->setTransformDirty(true);
\t}''')
# 两处补丁曾共用同一插入锚点，交错追加后会失去幂等性；合并声明并迁移旧构建缓存。
manager_header=engine/'frameworks/LSTG/Object/GameObjectManager.h'
header=manager_header.read_text(encoding='utf-8-sig')
header=re.sub(r'^[ \t]*(?:void|uint64_t) androidSetSourceDrawOrder\([^\n]*\);[ \t]*\n','',header,flags=re.M)
extensions=(
    'const std::set<GameObject*, less_obj>& androidCollisionGroup(size_t group) const { return colliList[group]; }',
    'void androidZeroVelocity(GameObject* p) { pool.vx[p->id]=0;pool.vy[p->id]=0; }',
    'GameObjectPool& androidObjectPool() { return pool; }',
    'bool androidSetObjectListIndex(bool enabled) { const bool old=androidObjectGroups.enabled;androidObjectGroups.enabled=enabled;return old; }',
    'void androidSetSourceDrawOrder(GameObject* p,uint64_t anchor,uint64_t group,int layer,int blend,int64_t serial,bool reverse);',
    'uint64_t androidSourceDrawAnchor() const { return _iUid+1; }',
    'void androidSpriteTransform(GameObject* p, lua_Number& x, lua_Number& y, lua_Number& rotation, lua_Number& sx, lua_Number& sy) const { const auto i=p->id;x=pool.x[i];y=pool.y[i];rotation=pool.rot[i]*LRAD2DEGREE_D;sx=pool.hscale[i];sy=pool.vscale[i]; }',
)
for declaration in extensions:
    header=re.sub(r'^[ \t]*'+re.escape(declaration)+r'[ \t]*\n','',header,flags=re.M)
anchor='size_t GetObjectCount()  { return pool.size(); }'
assert header.count(anchor)==1,'对象池扩展声明锚点不唯一'
header=header.replace(anchor,anchor+'\n'+'\n'.join('        '+d for d in extensions))
if header!=manager_header.read_text(encoding='utf-8-sig'):
    manager_header.write_text(header,encoding='utf-8')
# 原作自机弹的 kill 回调会立即换组并转成命中特效；迭代链表不能跨越该回调。
replace(manager, '''			for (auto&& pA : colliList[groupA])
			{
				for(auto&& pB: colliList[groupB])
				{
					if (::CollisionCheck(pA, pB))
						callBack(L, pA, pB, LGOBJ_CC_COLLI, ot_idx);
				}
			}''', '''            const vector<GameObject*> lhs(colliList[groupA].begin(), colliList[groupA].end());
            const vector<GameObject*> rhs(colliList[groupB].begin(), colliList[groupB].end());
            for (auto* pA : lhs)
                for (auto* pB : rhs)
                    if (::CollisionCheck(pA,pB))
                        callBack(L,pA,pB,LGOBJ_CC_COLLI,ot_idx);''')
replace(manager, '''void GameObjectManager::CollisionCheck(size_t groupA, size_t groupB)
{
\tif (!checkGroupID(groupA) || !checkGroupID(groupB))
\t\tluaL_error(L, "Invalid collision group.");''', '''void GameObjectManager::CollisionCheck(size_t groupA, size_t groupB)
{
    if (!checkGroupID(groupA) || !checkGroupID(groupB))
        luaL_error(L, "Invalid collision group.");
    if (colliList[groupA].empty() || colliList[groupB].empty()) return;''')
# 小任务仍先完成全部命中检测，再执行回调，与线程路径保持同样的快照语义。
# 升级本轮旧缓存；回调可嵌套发起碰撞，命中结果须由当前调用独占。
_manager_path=engine / manager
_manager_text=_manager_path.read_text(encoding='utf-8')
_previous_hits='''                static vector<size_t> hits;
                hits.clear();
                for (size_t j=0;j<size;++j)
                    if (::CollisionCheck(to_colli_lhs[j],to_colli_rhs[j])) hits.push_back(j);
                for (auto j : hits)
                    callBack(L,to_colli_lhs[j],to_colli_rhs[j],LGOBJ_CC_COLLI,ot_idx);'''
_current_hits='''                vector<std::pair<GameObject*,GameObject*>> hits;
                for (size_t j=0;j<size;++j)
                    if (::CollisionCheck(to_colli_lhs[j],to_colli_rhs[j])) hits.emplace_back(to_colli_lhs[j],to_colli_rhs[j]);
                for (const auto& hit : hits)
                    callBack(L,hit.first,hit.second,LGOBJ_CC_COLLI,ot_idx);'''
if _previous_hits in _manager_text:
    _manager_path.write_text(_manager_text.replace(_previous_hits,_current_hits), encoding='utf-8')
replace(manager, '''\t\t\tconst auto size = to_colli_lhs.size();
\t\t\tauto dat_l = to_colli_lhs.data();''', '''            const auto size = to_colli_lhs.size();
            if (size < 2048) {
                vector<std::pair<GameObject*,GameObject*>> hits;
                for (size_t j=0;j<size;++j)
                    if (::CollisionCheck(to_colli_lhs[j],to_colli_rhs[j])) hits.emplace_back(to_colli_lhs[j],to_colli_rhs[j]);
                for (const auto& hit : hits)
                    callBack(L,hit.first,hit.second,LGOBJ_CC_COLLI,ot_idx);
                lua_pop(L,1);
                return;
            }
            auto dat_l = to_colli_lhs.data();''')
# 这些内部任务只处理独立对象/顶点。少量或零元素直接执行，避免创建三份空 future。
# DoFrame 直接调用分段更新，曾绕过 GameObjectPool.update() 的 10000 对象串行门槛。
# 这里沿用对象池原有策略，避免两千粒普通弹就逐帧唤醒三名工作线程并等待 future。
replace(manager, '''\tif (LTHP.empty())
\t{
\t\tpool.update(0, pool.size());''', '''\tif (pool.size() < 10000 || LTHP.empty())
\t{
\t\tpool.update(0, pool.size());''')
replace('frameworks/LSTG/Util/Utility.cpp', '''void lstg::deployThreadTaskAndWait(size_t taskSize, size_t nSlice, const std::function<void(int, int, int)>& task)
{
\tconst auto nThr = nSlice;''', '''void lstg::deployThreadTaskAndWait(size_t taskSize, size_t nSlice, const std::function<void(int, int, int)>& task)
{
    constexpr size_t serialTaskLimit=2048;
    if (!taskSize) return;
    if (taskSize<serialTaskLimit) { task(0,taskSize,0);return; }
    const auto nThr = nSlice;''')
# 自绘 ANM 不使用对象矩阵；自绘回调中的 DefaultRenderFunc 会按 dirty 标记惰性更新。
# 绑定节点和灯光仍保留预更新，避免改变它们的可见变换时机。
replace(manager, 'if (!p->hide/*&&p->isDefaultRender*/)',
        'if (!p->hide && (p->cls->isDefaultRender || p->cm->getBindNode() || p->cm->getLightSource()))')
print('已应用固定版本 Android 补丁')

# 随机模式预载先在线程解码 Image；只有主线程的 ResTexture::create 使用像素并上传 GPU。
replace('frameworks/LSTG/Resource/ResTexture.cpp', '#include "ResTexture.h"', '#include "ResTexture.h"\n#include "compat.h"')
replace('frameworks/LSTG/Resource/ResTexture.cpp',
        'ResTexture* ResTexture::create(const std::string& name, const std::string& path)\n{',
        'ResTexture* ResTexture::create(const std::string& name, const std::string& path)\n{\n    if (auto* image=androidTakePreparedTexture(path)) {\n        auto* tex=new Texture2D();tex->autorelease();\n        ResTexture* resource=nullptr;\n        if (tex->initWithImage(image)) {\n            resource=new (std::nothrow) ResTexture(name,tex);\n            if(resource) resource->resPath=path;\n        }\n        delete image;return resource;\n    }')

# 手动积分弹体的零速度接口与上方碰撞分组接口统一插入。

# PMD和芯片合成器只作为正式原生目标的一部分编译，运行包不依赖来源工程。
_pmd_cmake = engine / 'CMakeLists.txt'
_pmd_text = _pmd_cmake.read_text()
_pmd_mark = '# Boss Rush HD PC98 PMD'
if _pmd_mark not in _pmd_text:
    _pmd_text += '\n' + _pmd_mark + r"""
if(ANDROID)
  set(BR_PC98_TARGET cocos2dlua)
elseif(MACOSX)
  set(BR_PC98_TARGET ${APP_NAME})
endif()
if(DEFINED BR_PC98_TARGET)
  target_sources(${BR_PC98_TARGET} PRIVATE
    android/pmd_clock.cpp
    android/pmd_fm_effects.cpp
    android/pmd_fm_player.cpp
    android/pmd_musical_fm.cpp
    android/pmd_musical_ssg.cpp
    android/pmd_pcm.cpp
    android/pmd_resident.cpp
    android/pmd_rhythm.cpp
    android/pmd_sequence.cpp
    android/pmd_ssg_effects.cpp
    android/pmd_timer_player.cpp
    android/ymfm_adpcm.cpp
    android/ymfm_opn.cpp
    android/ymfm_ssg.cpp
  )
  target_include_directories(${BR_PC98_TARGET} PRIVATE android)
  target_compile_features(${BR_PC98_TARGET} PRIVATE cxx_std_17)
endif()
"""
    _pmd_cmake.write_text(_pmd_text)
