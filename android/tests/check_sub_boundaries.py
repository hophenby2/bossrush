#!/usr/bin/env python3
"""提取正式补丁后的三个边界入口，编译检查四边/四角/一ULP越界；非设备检查。"""
import argparse
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--engine', type=Path, default=ROOT / 'macos/.cache/LuaSTG-x')
parser.add_argument('--out', type=Path, default=Path('/tmp/bossrush-sub-boundary-fixture'))
args = parser.parse_args(); args.out.mkdir(parents=True, exist_ok=True)


def extract(path, signature):
    text = (args.engine / path).read_text(encoding='utf-8-sig')
    start = text.index(signature); first = text.index('{', start); depth = 0
    for i in range(first, len(text)):
        if text[i] == '{': depth += 1
        if text[i] == '}':
            depth -= 1
            if depth == 0: return text[start:i + 1]
    raise ValueError(signature)


pool = 'frameworks/LSTG/Object/GameObjectPool.cpp'
bound = extract(pool, 'void GameObjectPool::boundCheck(size_t begin').replace('GameObjectPool::', '')
box = extract(pool, 'bool GameObjectPool::boxCheck(size_t id').replace('GameObjectPool::', '')
component = extract('frameworks/LSTG/Component/ComponentManager.cpp', 'bool ComponentManager::boundCheck').replace('ComponentManager::', '')
manager = extract('frameworks/LSTG/Object/GameObjectManager.h', 'bool IsInBound')
source = r'''
#include <cassert>
#include <cmath>
#include <cstddef>
#include <cstdio>
#include <limits>
using std::size_t;
struct Object { bool bound=true; };
struct Pool { float x[16],y[16];Object* obj[16];
''' + bound + '\n' + box + r'''
};
#define PROP(k) k
struct Component {float x,y;
''' + component + r'''
};
struct Manager {float _boundLeft=-224,_boundRight=224,_boundBottom=-256,_boundTop=256;
''' + manager + r'''
};
int main(){
    const float edge=std::nextafter(224.f,INFINITY);
    float cases[][2]={{-224,0},{224,0},{0,-256},{0,256},{-224,-256},{-224,256},
        {224,-256},{224,256},{0,0},{edge,0},{-edge,0},{0,257}};
    Pool p;Object objects[16];Manager m;bool out[16];
    for(size_t i=0;i<12;++i){p.x[i]=cases[i][0];p.y[i]=cases[i][1];p.obj[i]=&objects[i];}
    p.boundCheck(0,12,-224,224,-256,256,out);
    for(size_t i=0;i<12;++i){
        const bool expected=i<9;Component c{p.x[i],p.y[i]};
        assert(out[i]==!expected);
        assert(p.boxCheck(i,-224,224,-256,256)==expected);
        assert(c.boundCheck(-224,224,-256,256)==expected);
        assert(m.IsInBound(p.x[i],p.y[i])==expected);
    }
    objects[9].bound=false;p.boundCheck(9,10,-224,224,-256,256,out);assert(!out[0]);
    puts("PASS Sub边界：批量/串行/BoxCheck/IsInBound，四边四角、一ULP越界及bound=false");
}
'''
cpp = args.out / 'fixture.cpp'; cpp.write_text(source)
binary = args.out / 'fixture'
subprocess.run(['clang++', '-std=c++17', '-O2', str(cpp), '-o', str(binary)], check=True)
subprocess.run([str(binary)], check=True)
