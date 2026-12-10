#include "read_texture.h"
#include "Audio/AudioCommon.h"
#include "Classes/XLuaModuleRegistry.h"
#include "LSTG/LuaWrapper/LuaWrapper.h"
#include "glfw3.h"
#import <Cocoa/Cocoa.h>
#define GLFW_EXPOSE_NATIVE_COCOA
#include "glfw3native.h"
#include "renderer/backend/metal/DeviceMTL.h"
#import <Metal/Metal.h>
#include <cstring>
#include <dlfcn.h>
#include <utility>
#include <vector>
#include <cstdio>

// 原生 Metal 纹理通过有序 blit 读回，不借用 Android GLES 的 getBytes。
bool bossrushMacReadTexture(cocos2d::Texture2D* source,size_t x,size_t y,size_t width,size_t height,bool flip,cocos2d::Image* image) {
    auto* device=static_cast<cocos2d::backend::DeviceMTL*>(cocos2d::backend::Device::getInstance());
    id<MTLTexture> texture=(id<MTLTexture>)source->getBackendTexture()->getHandler();
    const size_t stride=(width*4+255)&~size_t(255);
    id<MTLBuffer> buffer=[device->getMTLDevice() newBufferWithLength:stride*height options:MTLResourceStorageModeShared];
    if (!buffer) return false;
    id<MTLCommandBuffer> command=[device->getMTLCommandQueue() commandBuffer];
    id<MTLBlitCommandEncoder> blit=[command blitCommandEncoder];
    [blit copyFromTexture:texture sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(x,y,0)
        sourceSize:MTLSizeMake(width,height,1) toBuffer:buffer destinationOffset:0
        destinationBytesPerRow:stride destinationBytesPerImage:stride*height];
    [blit endEncoding];[command commit];[command waitUntilCompleted];
    bool ok=command.status==MTLCommandBufferStatusCompleted;
    if (ok) {
        std::vector<unsigned char> pixels(width*height*4);
        auto* bytes=(const unsigned char*)buffer.contents;
        for (size_t row=0;row<height;++row) std::memcpy(pixels.data()+row*width*4,bytes+(flip?height-1-row:row)*stride,width*4);
        if (texture.pixelFormat==MTLPixelFormatBGRA8Unorm) for(size_t i=0;i<pixels.size();i+=4) std::swap(pixels[i],pixels[i+2]);
        ok=image->initWithRawData(pixels.data(),pixels.size(),width,height,8,source->hasPremultipliedAlpha());
    }
    [buffer release];return ok;
}

LUA_REGISTER_FUNC_DEF(lstg, MacConfigureDisplay) {
    int width,height;bossrushMacSyncDisplay(width,height);
    lua_pushinteger(L,width);lua_pushinteger(L,height);return 2;
}

// 采样结果记录真实窗口状态，不能仅凭环境变量宣称已无窗口运行。
LUA_REGISTER_FUNC_DEF(lstg, MacWindowState) {
    auto* window=bossrushMacGetWindow();
    lua_createtable(L,0,3);
    lua_pushboolean(L,glfwGetWindowAttrib(window,GLFW_VISIBLE));lua_setfield(L,-2,"visible");
    lua_pushboolean(L,glfwGetWindowAttrib(window,GLFW_FOCUSED));lua_setfield(L,-2,"focused");
    lua_pushinteger(L,[NSApp activationPolicy]);lua_setfield(L,-2,"activation_policy");
    return 1;
}

// 窗口按屏幕工作区缩放，避免竖屏窗口超出桌面；回横屏恢复原客户区尺寸。
LUA_REGISTER_FUNC_DEF(lstg, MacSetPortrait) {
    static bool portrait=false;
    static int landscapeWidth=1280,landscapeHeight=720;
    auto* window=bossrushMacGetWindow();
    const bool enabled=lua_toboolean(L,1);
    if(enabled!=portrait) {
        int width,height;glfwGetWindowSize(window,&width,&height);
        if(enabled) {landscapeWidth=width;landscapeHeight=height;}
        width=enabled?landscapeHeight:landscapeWidth;
        height=enabled?landscapeWidth:landscapeHeight;
        NSWindow* cocoa=glfwGetCocoaWindow(window);
        const NSRect area=[[cocoa screen] visibleFrame];
        const double scale=std::min(1.0,std::min(area.size.width*.9/width,area.size.height*.9/height));
        width=std::max(1,int(width*scale));height=std::max(1,int(height*scale));
        [cocoa setContentSize:NSMakeSize(width,height)];
        const NSRect frame=[cocoa frame];
        [cocoa setFrameOrigin:NSMakePoint(area.origin.x+(area.size.width-frame.size.width)/2,
            area.origin.y+(area.size.height-frame.size.height)/2)];
        portrait=enabled;
    }
    int width,height;bossrushMacSyncDisplay(width,height);
    std::fprintf(stderr,"BOSSRUSH_DESKTOP_ORIENTATION: portrait=%d framebuffer=%dx%d\n",enabled,width,height);
    lua_pushinteger(L,width);lua_pushinteger(L,height);return 2;
}

// 游戏布局使用帧缓冲像素；GLFW 鼠标使用窗口点坐标、左上原点。
// 绕过 Cocos 已转换过的 EventMouse::getLocation，统一到左下原点像素。
LUA_REGISTER_FUNC_DEF(lstg, MacMousePosition) {
    auto* window=bossrushMacGetWindow();
    int width,height,pixelWidth,pixelHeight;double x,y;
    glfwGetWindowSize(window,&width,&height);
    glfwGetFramebufferSize(window,&pixelWidth,&pixelHeight);
    glfwGetCursorPos(window,&x,&y);
    if(width<=0 || height<=0) { lua_pushnumber(L,0);lua_pushnumber(L,0);return 2; }
    lua_pushnumber(L,x*pixelWidth/width);
    lua_pushnumber(L,(height-y)*pixelHeight/height);
    return 2;
}

// 同时报告 AL 符号归属，避免版本字符串正确但实际调用落入系统旧后端。
LUA_REGISTER_FUNC_DEF(lstg, MacAudioInfo) {
    Dl_info image={};dladdr(reinterpret_cast<void*>(&alBufferData),&image);
    lua_createtable(L,0,4);
    for(auto field : {std::make_pair("vendor",AL_VENDOR),std::make_pair("renderer",AL_RENDERER),std::make_pair("version",AL_VERSION)}) {
        const auto* text=alGetString(field.second);
        lua_pushstring(L,text?text:"");lua_setfield(L,-2,field.first);
    }
    lua_pushstring(L,image.dli_fname?image.dli_fname:"");lua_setfield(L,-2,"library");return 1;
}
