#!/usr/bin/env python3
"""编译正式UBO桥接及引擎update/flush分支，核对字节、帧内快照与所有权。"""
from pathlib import Path
import shutil
import subprocess

root=Path(__file__).resolve().parents[1]
engine=root/'.cache/LuaSTG-x/frameworks/cocos2d-x'
original=(engine/'cocos/renderer/backend/gfx/BufferGFX.cpp').read_text()
update=original[original.index('void BufferGFX::update(const'):original.index('void BufferGFX::flushAndroidUniforms()')]
flush=original[original.index('void BufferGFX::flushAndroidUniforms()'):original.index('CC_BACKEND_END')]
source=r'''
#include <cassert>
#include <array>
#include <cstring>
#include <iostream>
#include <memory>
#include <vector>
#include "xxhash.h"
#include "uniform_snapshot_cache.h"
#define CCASSERT(condition,message) assert(condition)
namespace cc {
template<class T> struct IntrusivePtr:std::shared_ptr<T> {
    using std::shared_ptr<T>::shared_ptr;
    operator T*()const{return this->get();}
};
namespace gfx {
enum class BufferUsageBit {UNIFORM,VERTEX};
struct BufferInfo {BufferUsageBit usage=BufferUsageBit::UNIFORM;unsigned memUsage=1,size=64,stride=1,flags=0;};
struct Buffer {
    BufferInfo info;std::vector<unsigned char> bytes;int uploads=0;
    explicit Buffer(BufferInfo i):info(i),bytes(i.size){}
    auto getUsage(){return info.usage;}auto getMemUsage(){return info.memUsage;}
    auto getSize(){return info.size;}auto getStride(){return info.stride;}auto getFlags(){return info.flags;}
    void update(const void* data,size_t size,size_t offset){++uploads;assert(offset+size<=bytes.size());memcpy(bytes.data()+offset,data,size);}
};
struct Device {static Device* getInstance(){static Device d;return &d;}Buffer* createBuffer(BufferInfo info){return new Buffer(info);}};
}}
namespace gfx=cc::gfx;
bool enabled=true;
extern "C" bool bossrushAndroidSharedUniforms(){return enabled;}
struct BufferGFX {
    size_t _size;cc::IntrusivePtr<gfx::Buffer> _buffer;bool _isView=false;
    mutable std::vector<unsigned char> _androidUniformData;mutable bool _androidUniformDirty=false;
    mutable cc::IntrusivePtr<gfx::Buffer> _androidSharedUniform;
    explicit BufferGFX(gfx::BufferInfo info={}):_size(info.size),_buffer(new gfx::Buffer(info)){}
    void update(const void*,size_t,size_t=0);void flushAndroidUniforms()const;
    gfx::Buffer* getHandler()const;gfx::Buffer* getReadOnlyUniformHandler()const;
};
#include "uniform_snapshot_gfx.inc"
ACTUAL_UPDATE
ACTUAL_FLUSH
int main(){
    bossrushAndroidClearUniformSnapshots();bossrushAndroidBeginUniformFrame();
    uint64_t stats[6];bossrushAndroidUniformStats(stats,true);
    BufferGFX a,b;std::array<float,16> x{},y{};x[0]=1;x[5]=2;x[10]=3;x[15]=4;y=x;y[12]=-25;
    a.update(x.data(),32,0);a.update(x.data()+8,32,32);b.update(x.data(),64);
    auto* first=a.getReadOnlyUniformHandler();assert(first==b.getReadOnlyUniformHandler() && first!=a._buffer.get());
    assert(!memcmp(first->bytes.data(),x.data(),64));assert(first->uploads==1);
    a.update(y.data(),64);auto* second=a.getReadOnlyUniformHandler();assert(second!=first);
    assert(!memcmp(first->bytes.data(),x.data(),64) && !memcmp(second->bytes.data(),y.data(),64));
    enabled=false;assert(a.getReadOnlyUniformHandler()==a._buffer.get());assert(!memcmp(a._buffer->bytes.data(),y.data(),64));
    enabled=true;assert(a.getReadOnlyUniformHandler()==second);
    bossrushAndroidUniformStats(stats,true);assert(stats[1]==2 && stats[2]==2 && stats[3]==1);
    // 描述符是裸指针：缓存淘汰后，b的强引用仍保住上一帧快照。
    std::weak_ptr<gfx::Buffer> retained=b._androidSharedUniform;
    bossrushAndroidEndUniformFrame();bossrushAndroidBeginUniformFrame();a.getReadOnlyUniformHandler();bossrushAndroidEndUniformFrame();
    assert(!retained.expired() && !memcmp(first->bytes.data(),x.data(),64));
    bossrushAndroidClearUniformSnapshots();assert(!retained.expired());
    // 不能仅凭哈希相同就共享；内存属性、stride、flags也需要一致。
    bossrush::UniformSnapshotCache<std::shared_ptr<int>> cache;cache.beginFrame();
    using Sig=decltype(cache)::Signature;Sig sig{1,1,64,1,0};int creates=0;
    auto make=[&](){return std::make_shared<int>(++creates);};
    auto sx=cache.get(sig,7,x.data(),64,make),sy=cache.get(sig,7,y.data(),64,make);
    assert(sx!=sy && cache.get(sig,7,x.data(),64,make)==sx);
    for(auto field:{0,1,2,3,4}){auto different=sig;++different[field];assert(cache.get(different,7,x.data(),64,make)!=sx);}
    std::vector<unsigned char> large(16385);assert(!cache.get(sig,9,large.data(),large.size(),make));
    // 动态独有值过多时回退原上传，不无限积累快照。
    cache.clear();for(unsigned i=0;i<4096;++i)assert(cache.get(sig,i,&i,4,make));
    unsigned last=4096;assert(!cache.get(sig,last,&last,4,make));
    // 顶点缓冲继续即时写入，不进入UBO共享。
    gfx::BufferInfo vi;vi.usage=gfx::BufferUsageBit::VERTEX;BufferGFX vertex(vi);
    vertex.update(x.data(),64);assert(vertex.getHandler()==vertex._buffer.get() && vertex._buffer->uploads==1);
    assert(a.getHandler()==a._buffer.get());
    BufferGFX resized;resized.update(x.data(),64);resized._buffer->info.size=128;
    assert(resized.getReadOnlyUniformHandler()==resized._buffer.get());
    std::cout<<"实际UBO update/getHandler/flush：分段写入、相同内容共享、帧内内容隔离、旧路径切换、描述符强引用、哈希碰撞、格式隔离及预算回退通过\n";
}
'''.replace('ACTUAL_UPDATE',update).replace('ACTUAL_FLUSH',flush)
build=root/'build/uniform-snapshot-check';build.mkdir(parents=True,exist_ok=True)
path=build/'check.cpp';path.write_text(source)
compiler=shutil.which('clang++') or shutil.which('g++');assert compiler
subprocess.run([compiler,'-std=c++17','-O2','-D__ANDROID__','-I',str(root/'native'),'-I',str(engine/'external/xxhash'),str(path),'-x','c++',str(engine/'external/xxhash/xxhash.c'),'-o',str(build/'check')],check=True)
subprocess.run([str(build/'check')],check=True)
