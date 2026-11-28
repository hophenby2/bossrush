#!/usr/bin/env python3
"""提取实际引擎的对象更新内核及任务分发，核对串行门槛与逐对象结果；不连接设备。"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

ROOT=Path(__file__).resolve().parents[2]
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('--out',type=Path,required=True)
p.add_argument('--engine',type=Path,default=ROOT/'android/.cache/LuaSTG-x')
p.add_argument('--vcvars',type=Path,required=True)
a=p.parse_args()
if os.name!='nt':p.error('本机夹具当前使用 MSVC；不是 Android 原生检查')
out=a.out.resolve();out.mkdir(parents=True,exist_ok=False)
engine=a.engine.resolve()
def read(path):return (engine/path).read_text(encoding='utf-8-sig')
def function(text,signature):
    start=text.index(signature);begin=text.index('{',start);depth=0
    for i in range(begin,len(text)):
        if text[i]=='{':depth+=1
        elif text[i]=='}':
            depth-=1
            if depth==0:return text[start:i+1]
    raise RuntimeError('引擎函数边界不完整：'+signature)
pool=read('frameworks/LSTG/Object/GameObjectPool.cpp')
manager=read('frameworks/LSTG/Object/GameObjectManager.cpp')
utility=read('frameworks/LSTG/Util/Utility.cpp')
assert 'if (_size < 10000 || LTHP.empty())' in function(pool,'void GameObjectPool::update()')
do_frame=function(manager,'void GameObjectManager::DoFrame()')
condition='if (pool.size() < 10000 || LTHP.empty())'
start=do_frame.index(condition)
end=do_frame.index('//XProfiler::getInstance()->toc("updateTransform");',start)
new=do_frame[start:end]
old=new.replace(condition,'if (LTHP.empty())',1)
update=function(pool,'void GameObjectPool::update(size_t begin, size_t end)').replace('GameObjectPool::','FixturePool::',1)
dispatch=function(utility,'void lstg::deployThreadTaskAndWait(').replace('void lstg::','void ',1)
assert 'serialTaskLimit=2048' in dispatch
dispatch=dispatch.replace('futures.emplace_back(LTHP.add_task_future(task_));',
                          '{ ++queued; futures.emplace_back(LTHP.add_task_future(task_)); }',1)
header=(engine/'frameworks/Classes/XThreadPool.hpp').as_posix()
source=r'''
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstring>
#include <future>
#include <iostream>
#include <stdexcept>
#include <thread>
#include "HEADER"
using namespace std;
lstg::ThreadPool workers(3);
#define LTHP workers
size_t queued=0;
DISPATCH
struct Component { bool dirty=false;size_t visits=0;void setTransformDirty(bool b){dirty=b;}void updateParticle(){++visits;} };
struct Object { bool androidFrozen=false;Component* cm; };
struct FixturePool {
    vector<Component> components;vector<Object> objects;vector<Object*> obj;
    vector<float> x,y,vx,vy,ax,ay,rot,omega,lastx,lasty,dx,dy;
    vector<unsigned char> navi;
    FixturePool(size_t n):components(n),objects(n),obj(n),x(n),y(n),vx(n),vy(n),ax(n),ay(n),rot(n),omega(n),lastx(n),lasty(n),dx(n),dy(n),navi(n) {
        for(size_t i=0;i<n;++i){
            objects[i].cm=&components[i];objects[i].androidFrozen=i%17==0;obj[i]=&objects[i];
            x[i]=(i%113)*.13f;y[i]=-(i%71)*.07f;vx[i]=(i%7)*.01f;vy[i]=-(i%5)*.02f;
            ax[i]=(i%3)*.00001f;ay[i]=-(i%4)*.00003f;omega[i]=i%11==0?.001f:0;
            lastx[i]=x[i];lasty[i]=y[i];navi[i]=i%23==0;
        }
    }
    size_t size()const{return obj.size();}Object* at(size_t i){return obj[i];}
    void update(size_t begin,size_t end);
};
UPDATE
struct FixtureManager { FixturePool& pool;void before(){OLD}void after(){NEW} };
void equal(const FixturePool& a,const FixturePool& b){
#define CHECK(field) if(a.field.size()!=b.field.size() || memcmp(a.field.data(),b.field.data(),a.field.size()*sizeof(a.field[0])))throw runtime_error("对象字段不一致: " #field)
    CHECK(x);CHECK(y);CHECK(vx);CHECK(vy);CHECK(ax);CHECK(ay);CHECK(rot);CHECK(omega);CHECK(lastx);CHECK(lasty);CHECK(dx);CHECK(dy);CHECK(navi);
    for(size_t i=0;i<a.size();++i)if(a.components[i].dirty!=b.components[i].dirty || a.components[i].visits!=b.components[i].visits)throw runtime_error("组件更新次数或状态不一致");
}
int main(){
    const int frames=400;
    for(size_t n:{2000,2047,2048,2200,6000,9999,10000,16000}){
        FixturePool a(n),b(n);FixtureManager oldManager{a},newManager{b};queued=0;
        auto t0=chrono::steady_clock::now();for(int i=0;i<frames;++i)oldManager.before();auto t1=chrono::steady_clock::now();auto oldQueued=queued;queued=0;
        for(int i=0;i<frames;++i)newManager.after();auto t2=chrono::steady_clock::now();auto newQueued=queued;
        equal(a,b);
        if(oldQueued!=(n>=2048?frames*3:0) || newQueued!=(n>=10000?frames*3:0))throw runtime_error("实际分发门槛错误");
        cout<<n<<","<<chrono::duration<double,micro>(t1-t0).count()/frames<<","<<chrono::duration<double,micro>(t2-t1).count()/frames<<","<<oldQueued<<","<<newQueued<<"\n";
    }
}
'''.replace('HEADER',header).replace('DISPATCH',dispatch).replace('UPDATE',update).replace('OLD',old).replace('NEW',new)
cpp=out/'dispatch.cpp';cpp.write_text(source,encoding='utf-8')
cmd=out/'build.cmd';cmd.write_text('@echo off\ncall "'+str(a.vcvars)+'" >nul\nif errorlevel 1 exit /b 1\n'
    'cl /nologo /O2 /EHsc /utf-8 /std:c++17 /Fo:"'+str(out/'dispatch.obj')+'" "'+str(cpp)+'" '
    '/link /OUT:"'+str(out/'dispatch.exe')+'"\n',encoding='utf-8')
with (out/'build.log').open('wb') as log:subprocess.run(['cmd','/d','/c',str(cmd)],stdout=log,stderr=subprocess.STDOUT,check=True)
run=subprocess.run([str(out/'dispatch.exe')],capture_output=True,check=True,timeout=60)
(out/'rows.csv').write_bytes(run.stdout)
rows=[]
for line in run.stdout.decode().splitlines():
    count,before_us,after_us,before_tasks,after_tasks=line.split(',')
    rows.append(dict(objects=int(count),before_us=float(before_us),after_us=float(after_us),
                     before_tasks=int(before_tasks),after_tasks=int(after_tasks),frames=400,exact_fields=True))
result={'scope':'本机 C++ 原始内核、实际线程池与实际任务分发对照；组件只记录调用次数，不是 Android 整帧实测',
        'rows':rows,'sha256':{s:hashlib.sha256((engine/s).read_bytes()).hexdigest() for s in
        ['frameworks/LSTG/Object/GameObjectPool.cpp','frameworks/LSTG/Object/GameObjectManager.cpp',
         'frameworks/LSTG/Util/Utility.cpp','frameworks/Classes/XThreadPool.hpp']}}
(out/'result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
print(run.stdout.decode().strip())
print('PASS 八档对象数量、逐位几何/速度/旋转、冻结状态和组件更新次数；2048–9999 不再创建同步任务')
