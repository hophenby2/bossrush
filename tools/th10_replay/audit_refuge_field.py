#!/usr/bin/env python3
"""在已录原版弹场上核对控制逻辑；不是原版进程的输入回放或独立通关。

每次决策只提供当前已经存在的物体，使用它们的实际后续轨迹。
它隔离预测误差，检查安全区控制器能否处理原版几何；不据此产生难度分。
"""
import argparse
import ctypes
import json
import os
from pathlib import Path
import subprocess
import numpy as np
from safety_horizons import SEGMENTS,load_scene,contact

ROOT=Path(__file__).resolve().parents[2]


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--capture',type=Path,required=True)
    p.add_argument('--out',type=Path,required=True)
    a=p.parse_args();a.out.mkdir(parents=True,exist_ok=True)
    source=(ROOT/'tools/threat_v2/refuge_kernel.cpp').read_text()
    source=source.replace('struct Motion {Row row;double tick;};','static std::map<int,std::vector<Row>> recorded;\nstruct Motion {Row row;double tick;};')
    marker='auto appendForecast=[&](int begin,int end){for(int k=begin;k<end;++k){forecast.starts.push_back(forecast.rows.size());'
    assert source.count(marker)==1
    source=source.replace(marker,marker+'''
    if(!recorded.empty()){
     for(const auto&r:recorded[tick+k])if(motion.count(int64_t(r.v[1])*65536+int64_t(r.v[2])))forecast.rows.push_back(r);
     continue;
    }
''')
    source=source.replace('void refuge_reset(int level){','void recorded_set(const double*data,int n){refuge::recorded.clear();for(int i=0;i<n;++i){refuge::Row r;std::copy(data+i*20,data+(i+1)*20,r.v);refuge::recorded[int(r.v[0])].push_back(r);}}\nvoid refuge_reset(int level){')
    cpp=a.out/'recorded-audit.cpp';cpp.write_text(source);library=a.out/'recorded-audit.dylib'
    subprocess.run(['clang++','-O3','-std=c++17','-ffp-contract=off','-DREFUGE_LIBRARY','-dynamiclib',str(cpp),'-lz','-o',str(library)],check=True)
    lib=ctypes.CDLL(str(library.resolve()));ptr=ctypes.POINTER(ctypes.c_double)
    lib.recorded_set.argtypes=[ptr,ctypes.c_int];lib.refuge_observe.argtypes=[ptr,ctypes.c_int]
    lib.refuge_step.argtypes=[ctypes.c_double,ctypes.c_double,ptr];lib.refuge_finish.argtypes=[ctypes.c_char_p]
    lib.refuge_th10_vector_hint.argtypes=[ctypes.c_int]+[ctypes.c_double]*9
    frames,_=load_scene(a.capture);summary=[]
    for key,(stage,lo,hi) in SEGMENTS.items():
        ids={};tape=[];by_frame=[]
        for t in range(lo,hi+1):
            rows=frames[stage,t][1].copy();rows[:,0]=t-lo
            for r in rows:
                identity=int(r[1]);ids.setdefault(identity,len(ids)+1);r[1]=ids[identity]
                if r[12]==1:r[3]=2 # 原版记录中的激光为中心/半长/半宽矩形。
            tape.append(rows);by_frame.append(np.ascontiguousarray(rows))
        tape=np.ascontiguousarray(np.concatenate(tape));lib.recorded_set(tape.ctypes.data_as(ptr),len(tape))
        pos=frames[stage,lo][0][1:3].copy();os.environ['BOSSRUSH_REFUGE_AREA_X']=str(pos[0]);os.environ['BOSSRUSH_REFUGE_AREA_Y']=str(pos[1]);lib.refuge_reset(33)
        next_pos=(ctypes.c_double*2)(*pos)
        for rows in by_frame:
            lib.refuge_observe(rows.ctypes.data_as(ptr),len(rows))
            # 此核对已知这两段的确定运动；只用于“不因已知运动重收反应时间”。
            for r in rows[rows[:,12]==0]:lib.refuge_th10_vector_hint(int(r[1]),r[14],r[15],0,0,1,0,0,0,1)
            lib.refuge_step(*next_pos,next_pos)
        prefix=a.out/key;lib.refuge_finish(str(prefix).encode());result=json.loads(prefix.with_suffix('.refuge.json').read_text())
        route=np.loadtxt(prefix.with_suffix('.route.tsv'),skiprows=1)
        native_contacts=sum(bool(contact(frames[stage,lo+t][1],row[1:3]).any()) for t,row in enumerate(route))
        assert native_contacts==result['margin_violation_frames']==0,(key,native_contacts,result)
        summary.append(dict(card=key,**result,independent_native_contacts=native_contacts,
                            range_min=route[:,1:].min(0).tolist(),range_max=route[:,1:].max(0).tolist()))
    report=dict(kind='recorded_field_known_objects_oracle_control_audit_not_native_game_execution',source=str(a.capture),rows=summary)
    (a.out/'audit.json').write_text(json.dumps(report,ensure_ascii=False,indent=2));print(json.dumps(summary,ensure_ascii=False,indent=2))


if __name__=='__main__':main()
