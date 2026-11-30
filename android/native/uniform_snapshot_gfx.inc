// 只在安卓的CPU写入UBO上启用；存储缓冲、顶点、索引及未初始化的缓冲沿用原路径。
#if defined(__ANDROID__)
extern "C" bool bossrushAndroidSharedUniforms();
using AndroidUniformCache=bossrush::UniformSnapshotCache<cc::IntrusivePtr<cc::gfx::Buffer>>;
static AndroidUniformCache& androidUniformCache(){static AndroidUniformCache cache;return cache;}
extern "C" void bossrushAndroidBeginUniformFrame(){androidUniformCache().beginFrame();}
extern "C" void bossrushAndroidEndUniformFrame(){androidUniformCache().endFrame();}
extern "C" void bossrushAndroidClearUniformSnapshots(){androidUniformCache().clear();}
extern "C" void bossrushAndroidUniformStats(std::uint64_t* out,bool enabled){
    auto& cache=androidUniformCache();const auto& s=cache.stats;
    out[0]=s.lookups;out[1]=s.hits;out[2]=s.created;out[3]=s.ownUploads;
    out[4]=s.peakEntries;out[5]=s.peakBytes;cache.resetStats(enabled);
}
#endif

cc::gfx::Buffer* BufferGFX::getHandler() const {
#if defined(__ANDROID__)
    if(_androidUniformDirty && _buffer)androidUniformCache().ownUpload();
#endif
    flushAndroidUniforms();return _buffer;
}

// 只供ProgramState绑定只读uniform block；普通句柄仍指向原始可写缓冲。
cc::gfx::Buffer* BufferGFX::getReadOnlyUniformHandler() const {
#if defined(__ANDROID__)
    if(_buffer && !_isView && _buffer->getUsage()==gfx::BufferUsageBit::UNIFORM &&
       !_androidUniformData.empty() && _buffer->getSize()==_androidUniformData.size() &&
       bossrushAndroidSharedUniforms()){
        gfx::BufferInfo info;
        info.usage=_buffer->getUsage();info.memUsage=_buffer->getMemUsage();
        info.size=_buffer->getSize();info.stride=_buffer->getStride();info.flags=_buffer->getFlags();
        AndroidUniformCache::Signature signature{std::uint32_t(info.usage),std::uint32_t(info.memUsage),
            info.size,info.stride,std::uint32_t(info.flags)};
        auto shared=androidUniformCache().get(signature,
            XXH32(_androidUniformData.data(),_androidUniformData.size(),0),
            _androidUniformData.data(),_androidUniformData.size(),[&](){
                cc::IntrusivePtr<gfx::Buffer> snapshot(gfx::Device::getInstance()->createBuffer(info));
                if(snapshot)snapshot->update(_androidUniformData.data(),_androidUniformData.size(),0);
                return snapshot;
            });
        if(shared){_androidSharedUniform=shared;return shared.get();}
    }
#endif
    // 共享期间不清dirty；诊断切回旧路径时，原缓冲仍需上传最新内容。
    return getHandler();
}
