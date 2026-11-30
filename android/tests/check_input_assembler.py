#!/usr/bin/env python3
"""编译已施加正式补丁的IA分支，检查逐次绘制参数与缓存分离。先运行prepare_engine。"""
from pathlib import Path
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
engine = root / '.cache/LuaSTG-x/frameworks/cocos2d-x'
source = (engine / 'cocos/renderer/backend/gfx/CommandBufferGFX.cpp').read_text()
start = source.index('    _inputAssemblerHash[1] =')
end = source.index('    _cb->draw(drawInfo);', start) + len('    _cb->draw(drawInfo);')
branch = source[start:end]
assert 'bossrush::inputAssemblerKey' in branch, '需要先对固定引擎运行正式patch_engine'
fixture = r'''
#include <array>
#include <cassert>
#include <cstdint>
#include <cstring>
#include <iostream>
#include <memory>
#include <unordered_map>
#include <vector>
#include "xxhash.h"
#include "input_assembler_key.h"
bool reuse=true; int hits=0,created=0;
bool bossrushAndroidReuseInputAssemblers(){return reuse;}
void bossrushAndroidRecordInputAssembler(bool hit){if(hit)++hits;else ++created;}
struct DrawInfo {uint32_t vertexCount,firstVertex,indexCount,firstIndex;int32_t vertexOffset;uint32_t instanceCount,firstInstance;};
namespace gfx {
struct Buffer {int identity;};
struct InputAssemblerInfo {std::vector<int> attributes;std::vector<Buffer*> vertexBuffers;Buffer* indexBuffer=nullptr;};
struct InputAssembler {InputAssemblerInfo info;};
struct Device {
    std::vector<std::unique_ptr<InputAssembler>> all;
    static Device* getInstance(){static Device d;return &d;}
    InputAssembler* createInputAssembler(InputAssemblerInfo info){all.emplace_back(new InputAssembler{info});return all.back().get();}
};
}
template<class V> struct Map:std::unordered_map<uint64_t,V> {
    void insert(uint64_t k,V v){(*this)[k]=v;}
};
struct Buffers:std::vector<gfx::Buffer*> {using std::vector<gfx::Buffer*>::operator=;void pushBack(gfx::Buffer* p){push_back(p);}};
struct Buffer {gfx::Buffer handle;gfx::Buffer* getHandler(){return &handle;}};
struct CommandBuffer {
    gfx::InputAssembler* bound=nullptr;
    struct Draw {gfx::InputAssemblerInfo info;DrawInfo params;};
    std::vector<Draw> draws;
    void bindInputAssembler(gfx::InputAssembler* p){bound=p;}
    void draw(DrawInfo info){assert(bound);draws.push_back({bound->info,info});}
};
struct Renderer {
    std::array<void*,3> _inputAssemblerHash{};
    Buffer* _vertexBuffer=nullptr;Buffer* _indexBuffer=nullptr;
    struct {struct {std::vector<int> attributes;} inputState;} _pstateinfo;
    Map<gfx::InputAssembler*> _inputAssemblers,_usedInputAssemblers;
    Map<Buffers> _inputAssemblerBuffers;
    CommandBuffer cb;CommandBuffer* _cb=&cb;
    void run(bool useIndex,const DrawInfo& drawInfo) {
ACTUAL_BRANCH
    }
};
int main(){
    // 原缓存分别包含drawInfo哈希；复用路径只保留四套实际布局/缓冲绑定。
    Buffer vb[2]{{{1}},{{2}}},ib[2]{{{3}},{{4}}};int layouts[2]{};
    std::vector<CommandBuffer::Draw> reference;
    for(bool optimized:{false,true}) {
        Renderer r;reuse=optimized;hits=created=0;
        for(int i=0;i<1000;++i){
            int kind=i%4;r._inputAssemblerHash[0]=&layouts[kind/2];
            r._vertexBuffer=&vb[kind/2];r._indexBuffer=&ib[kind%2];
            r._pstateinfo.inputState.attributes={kind/2,4};
            DrawInfo d{uint32_t(i+1),uint32_t(i*4),uint32_t(i*3+3),uint32_t(i*6),int32_t((i-500)*65536),uint32_t(i%7+1),uint32_t(i%13)};
            r.run(kind!=3,d);
            if(!optimized)reference.push_back(r.cb.draws.back());
            else {
                const auto& a=r.cb.draws.back();const auto& b=reference[i];
                assert(a.info.attributes==b.info.attributes && a.info.vertexBuffers==b.info.vertexBuffers && a.info.indexBuffer==b.info.indexBuffer);
                assert(!std::memcmp(&a.params,&b.params,sizeof(d)));
            }
        }
        if(optimized)assert(created==4 && hits==996);else assert(created==1000);
        // 同一帧切换诊断开关，不销毁已经录入命令的IA。
        auto* first=r.cb.bound;reuse=!optimized;auto count=r.cb.draws.size();auto cacheSize=r._inputAssemblers.size();
        r.run(true,DrawInfo{1,2,3,4,5,6,7});assert(r.cb.draws.size()==count+1);
        assert(r._inputAssemblers.size()==cacheSize+1);
        bool retained=false;for(auto& pair:r._inputAssemblers)if(pair.second==first)retained=true;assert(retained);
    }
    assert(bossrush::inputAssemblerKey(0xffffffffu,2,false)==1);
    assert(bossrush::inputAssemblerKey(1,123,true)!=bossrush::inputAssemblerKey(1,0,false));
    std::cout<<"实际IA分支：1000组数量/偏移/实例参数逐项一致；布局、顶点/索引缓冲与非索引绘制隔离，创建1000→4；同帧切换保留已录制缓存项\n";
}
'''.replace('ACTUAL_BRANCH', branch)
build = root / 'build/input-assembler-check'
build.mkdir(parents=True, exist_ok=True)
path = build / 'check.cpp'
path.write_text(fixture)
compiler = shutil.which('clang++') or shutil.which('g++')
assert compiler, '需要主机C++编译器'
subprocess.run([compiler, '-std=c++17', '-O2', '-D__ANDROID__', '-I', str(root / 'native'),
                '-I', str(engine / 'external/xxhash'), str(path), '-x', 'c++', str(engine / 'external/xxhash/xxhash.c'),
                '-o', str(build / 'check')], check=True)
subprocess.run([str(build / 'check')], check=True)
