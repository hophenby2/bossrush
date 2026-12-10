#!/usr/bin/env python3
"""记录已完成路线的实际弹场和局部预测网格；核对附加记录没有改变完整路线。"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import subprocess

import numpy as np
from capture_audit import source_fingerprint, verify_app
from capture_complete import APP, require_completed, compact
from run_refuge import HERE, ROOT
from score_refuge import read_card


EXTRA = r'''
 gzFile viewScene=nullptr,viewGrid=nullptr;
 void dumpScene(Point p){
  const char*name=std::getenv("BOSSRUSH_REFUGE_SCENE");if(!name)return;
  if(!viewScene){viewScene=gzopen(name,"wb1");if(!viewScene)throw std::runtime_error("不能写实际弹场");gzbuffer(viewScene,1<<20);}
  double h[]={double(tick),p.x,p.y,double(observed.size())};
  gzwrite(viewScene,h,sizeof(h));gzwrite(viewScene,observed.data(),unsigned(observed.size()*sizeof(Row)));
 }
 void dumpView(Capture&c,Point p,Point goal,int originalH){
  const char*name=std::getenv("BOSSRUSH_REFUGE_VIEW");if(!name)return;
  constexpr double step=.5;constexpr int w=145,h=137,N=w*h,M=(N+7)/8;
  double x0=std::floor(std::clamp(p.x-36.,-192.,120.)/step)*step;
  double y0=std::floor(std::clamp(p.y-34.,-224.,156.)/step)*step;
  std::vector<unsigned char> free(N,1),cached(M,0),packed(M,0);
  for(int yy=0;yy<h;++yy)for(int xx=0;xx<w;++xx){int i=yy*w+xx;Point q{x0+step*xx,y0+step*yy};
   if(!inside(q))free[i]=0;if(cell.contains(q))cached[i/8]|=1<<(i%8);
  }
  for(int t=0;t<120;++t){if(t<c.immune)continue;const auto&f=c.frame(t);
   for(const auto&s:f.shapes){if(s.id<0)continue;
    int xl=std::max(0,int(std::ceil((s.x0-c.margin-x0)/step))),xr=std::min(w-1,int(std::floor((s.x1+c.margin-x0)/step)));
    int yl=std::max(0,int(std::ceil((s.y0-c.margin-y0)/step))),yr=std::min(h-1,int(std::floor((s.y1+c.margin-y0)/step)));
    for(int yy=yl;yy<=yr;++yy)for(int xx=xl;xx<=xr;++xx)
     if(free[yy*w+xx]&&f.guardedShapeHit(s,{x0+step*xx,y0+step*yy},c.margin))free[yy*w+xx]=0;
   }
  }
  for(int i=0;i<N;++i)if(free[i])packed[i/8]|=1<<(i%8);
  double header[]={double(tick),p.x,p.y,goal.x,goal.y,continuingGoal?1.:0.,double(c.life(p,0,120)),double(originalH),cell.valid?1.:0.,double(cellEpoch),x0,y0,double(w),double(h)};
  if(!viewGrid){viewGrid=gzopen(name,"wb3");if(!viewGrid)throw std::runtime_error("不能写预测网格");gzbuffer(viewGrid,1<<20);}
  gzwrite(viewGrid,header,sizeof(header));gzwrite(viewGrid,packed.data(),M);gzwrite(viewGrid,cached.data(),M);
 }
'''


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def instrument(source):
    marker=' int queueKind=0,queueEvent=-1;'
    assert source.count(marker)==1
    source=source.replace(marker,EXTRA+'\n'+marker)
    marker='   bool resumingGoal=false;'
    assert source.count(marker)==1
    source=source.replace(marker,r'''
   if(std::getenv("BOSSRUSH_REFUGE_VIEW")){size_t savedRows=forecast.rows.size(),savedStarts=forecast.starts.size();
    if(initialForecast<=H){forecast.starts.pop_back();appendForecast(initialForecast,H+1);forecast.starts.push_back(forecast.rows.size());}
    dumpView(forecast,p,continuingGoal&&!goalTail.empty()?goalTail.back():p,initialForecast-1);
    forecast.rows.resize(savedRows);forecast.starts.resize(savedStarts);
    for(auto it=forecast.cache.begin();it!=forecast.cache.end();)if(it->first>=initialForecast)it=forecast.cache.erase(it);else ++it;
   }
'''+marker)
    marker='  if(justClosed&&snapshots.size()<8)'
    assert source.count(marker)==1
    source=source.replace(marker,'  dumpScene(p);\n'+marker)
    marker=' using namespace refuge;auto&d=driver;'
    assert source.count(marker)==1
    return source.replace(marker,marker+'\n if(d.viewScene){gzclose(d.viewScene);d.viewScene=nullptr;}if(d.viewGrid){gzclose(d.viewGrid);d.viewGrid=nullptr;}')


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--base-run',required=True,type=Path)
    p.add_argument('--run-dir',required=True,type=Path)
    p.add_argument('--workers',type=int,default=3)
    p.add_argument('--keys',help='仅补录指定样例；基准路线仍逐帧核对')
    p.add_argument('--scene-only',action='store_true',help='仅保存实测弹场，不生成局部预测网格')
    p.add_argument('--reuse-completed',action='store_true')
    args=p.parse_args();base=args.base_run.resolve();out=args.run_dir.resolve();out.mkdir(parents=True,exist_ok=True)
    plan=json.loads((base/'plan.json').read_text());kernel=HERE/'refuge_kernel.cpp'
    assert plan['headless'] and plan['fingerprint']==source_fingerprint()+':'+digest(kernel),'基准不是当前版本'
    verify_app();source=out/'view_kernel.cpp';source.write_text(instrument(kernel.read_text()))
    library=out/'librefuge_view.dylib'
    subprocess.run(['clang++','-O3','-std=c++17','-ffp-contract=off','-DREFUGE_LIBRARY','-dynamiclib',str(source),'-lz','-o',str(library)],check=True)
    fingerprint=source_fingerprint()+':'+digest(source)
    def one(spec):
        key=spec['key'];level=spec['level'];batch=out/'batches'/str(key);data=batch/str(level);data.mkdir(parents=True,exist_ok=True)
        env=dict(os.environ,BOSSRUSH_MAC_DATA=str(data),BOSSRUSH_MAC_TEST='threat-capture',BOSSRUSH_MAC_HEADLESS='1',
                 BOSSRUSH_CAPTURE_LEVEL=str(level),BOSSRUSH_CAPTURE_KEYS=str(key),BOSSRUSH_CAPTURE_SEED=str(plan['seed_base']),
                 BOSSRUSH_CAPTURE_FINGERPRINT=fingerprint,BOSSRUSH_REFUGE_LIBRARY=str(library),BOSSRUSH_REFUGE_MARGIN=str(plan['position_margin']),
                 BOSSRUSH_REFUGE_TARGET_POLICY=plan['target_policy'],BOSSRUSH_REFUGE_AREA_X=str(plan['start_area'][0]),
                 BOSSRUSH_REFUGE_AREA_Y=str(plan['start_area'][1]),BOSSRUSH_REFUGE_SCENE=str(out/f'{key}.scene.f64.gz'),
                 BOSSRUSH_REFUGE_VIEW=str(out/f'{key}.view.bin.gz'))
        env['BOSSRUSH_REFUGE_REGIONS']=str(out/f'{key}.regions.bin.gz')
        env.pop('BOSSRUSH_CAPTURE_PROBE_FRAMES',None)
        if args.scene_only:env.pop('BOSSRUSH_REFUGE_VIEW',None)
        folder=data/'bossrush/User';metadata=folder/f'{key}.capture.json'
        if not (args.reuse_completed and metadata.exists()):
            with (batch/'capture.log').open('w') as log:
                subprocess.run([str(APP)],cwd=data,env=env,stdout=log,stderr=subprocess.STDOUT,check=True,timeout=1800)
        meta=json.loads(metadata.read_text());require_completed(meta)
        assert meta['fingerprint']==fingerprint,'附加记录的指纹与当前记录器不一致'
        compact(folder)
        row=read_card(batch,spec,True)
        for suffix in ['route.tsv','commands.tsv']:
            actual=np.loadtxt(folder/f'{key}.{suffix}',skiprows=1,ndmin=2)
            expected=np.loadtxt(base/str(level)/'bossrush/User'/f'{key}.{suffix}',skiprows=1,ndmin=2)
            assert np.array_equal(actual,expected),f'{key}: 附加记录改变了实际{suffix}'
        row.update(view_batch=str(batch),scene_path=str(out/f'{key}.scene.f64.gz'),grid_path=None if args.scene_only else str(out/f'{key}.view.bin.gz'),
                   recording_route_equal_to_base=True,recording_commands_equal_to_base=True)
        print('完整弹场与指令逐帧一致',key,row['host_frames'],flush=True);return row
    keys=set(map(int,args.keys.split(','))) if args.keys else {s['key'] for s in plan['cards']}
    assert keys<={s['key'] for s in plan['cards']},'指定条目不在基准清单'
    with ThreadPoolExecutor(args.workers) as pool:rows=list(pool.map(one,[s for s in plan['cards'] if s['key'] in keys]))
    result=dict(base_run=str(base),run_dir=str(out),base_fingerprint=plan['fingerprint'],capture_fingerprint=fingerprint,
                base_kernel_sha256=plan['fingerprint'].rsplit(':',1)[1],instrumented_kernel_sha256=digest(source),
                grid=None if args.scene_only else dict(step=.5,width=145,height=137,horizon=120,margin=plan['position_margin'],
                    scope='自机附近的预测中心占用；不含模糊置信度，不能当成完整安全区'),rows=rows)
    (out/'view-summary.json').write_text(json.dumps(result,ensure_ascii=False,indent=2,allow_nan=False)+'\n')


if __name__=='__main__':main()
