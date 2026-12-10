#!/usr/bin/env python3
"""将正式插值器与上游StageTween/StageEasing直接对比，覆盖所有模式和端点。"""
import argparse,hashlib,json,math,re,tempfile
from pathlib import Path
from check_th11_emitters import run,ROOT
from check_th11_motion import function


def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument('--source',type=Path,required=True);args=ap.parse_args();src=args.source/'src'
    original=(src/'StageTween.cpp').read_text()
    helpers=original[original.index('static __forceinline CameraVector ScaleTweenVector'):original.index('// Expose the large aggregate')]
    factor=function(original,'StageVectorTweenFactor(')
    timer=function((src/'StageTimer.cpp').read_text(),'AdvanceStageTimer(')+function((src/'StageTimerSet.cpp').read_text(),'SetStageTimer(')
    easing=(src/'StageEasing.cpp').read_text().split('\n',1)[1]
    header=r'''
#include <cmath>
#include <iostream>
#include <iomanip>
#define __stdcall
#define __forceinline inline
#define __assume(x)
float g_AnimationTimeScale=1;
struct StageTimerView {int previous=0,current=0;float fraction=0;float*scale=&g_AnimationTimeScale;unsigned flags=1;};
struct CameraVector {float x,y,z;};
struct StageVectorTween {CameraVector initial,target,control1,control2;StageTimerView time;int duration,mode;};
'''
    cpp=header+timer+easing+factor+helpers+r'''
int main() {
    for(int mode=0;mode<18;mode++)for(int duration:{1,2,7,40})for(float scale:{.5f,.995f,1.f,1.5f}) {
        g_AnimationTimeScale=scale;
        StageVectorTween t{{-12.5f,128.f,.25f},{30.25f,64.f,1.f},{.75f,32.f,-1.f},{2.f,-8.f,.5f},{},duration,mode};
        for(int i=0;i<64 && t.duration;i++) {
            CameraVector p=StepStageVectorTween(&t);
            std::cout<<std::setprecision(9)<<mode<<' '<<duration<<' '<<scale<<' '<<i<<' '<<t.duration<<' '<<t.time.current<<' '<<t.time.fraction<<' '<<p.x<<' '<<p.y<<' '<<p.z<<'\n';
        }
    }
}
'''
    lua=r'''
local T=dofile('mod/GAME/original/11/tween.lua')
for mode=0,17 do for _,duration in ipairs({1,2,7,40})do for _,scale in ipairs({.5,.995,1,1.5})do
 local t=T.new({-12.5,128,.25},{30.25,64,1},duration,mode,{.75,32,-1},{2,-8,.5})
 for i=0,63 do if t.duration==0 then break end
  local p=T.step(t,scale)
  print(string.format('%d %d %.9g %d %d %d %.9g %.9g %.9g %.9g',mode,duration,scale,i,t.duration,t.current,t.time,unpack(p)))
 end
end end end
'''
    with tempfile.TemporaryDirectory(prefix='th11-tween-reference-')as raw:
        temp=Path(raw);(temp/'reference.cpp').write_text(cpp);(temp/'check.lua').write_text(lua)
        run(['c++','-std=c++17','-O2','-ffp-contract=off',temp/'reference.cpp','-o',temp/'reference'])
        left=run([temp/'reference']).decode().splitlines();right=run(['luajit',temp/'check.lua'],cwd=ROOT).decode().splitlines()
        assert len(left)==len(right),(len(left),len(right))
        max_error=0
        for n,(a,b)in enumerate(zip(left,right)):
            a,b=list(map(float,a.split())),list(map(float,b.split()))
            for field,(x,y)in enumerate(zip(a,b)):
                max_error=max(max_error,abs(x-y))
                if not math.isclose(x,y,abs_tol=1e-5,rel_tol=2e-6):raise AssertionError(f'第{n}行字段{field}：C++={a},Lua={b}')
    receipt={'scope':'TH11三维StageVectorTween，18模式、4时长、4倍率；不是x87逐位一致验证',
        'source_commit':run(['git','-C',args.source,'rev-parse','HEAD']).decode().strip(),'frames':len(left),'max_absolute_error':max_error,
        'runtime_sha256':hashlib.sha256((ROOT/'mod/GAME/original/11/tween.lua').read_bytes()).hexdigest(),
        'source_files':{p:hashlib.sha256((src/p).read_bytes()).hexdigest()for p in ('StageTween.cpp','StageEasing.cpp','StageTimer.cpp','StageTimerSet.cpp')}}
    (ROOT/'tools/official-six/verification-th11-tween.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+'\n')
    print('TH11插值',len(left),'帧通过，最大绝对差',max_error)

if __name__=='__main__':main()
