#!/usr/bin/env python3
"""重播后的实际弹场核对；输出安全窗口，不据录像的每次按键直接计难度。"""
import argparse
import hashlib
import json
from pathlib import Path
import numpy as np
import safety_horizons as safety


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--th6',required=True,type=Path);p.add_argument('--th10',required=True,type=Path)
    p.add_argument('--reference6',required=True,type=Path);p.add_argument('--reference10',required=True,type=Path)
    p.add_argument('--out',required=True,type=Path);a=p.parse_args()
    six,audit6=safety.load_scene(a.th6,a.reference6,game=6)
    for _,rows in six.values():
        assert np.all(rows[:,3]==2),'此TH06观察器只适配普通弹AABB'
        # 原始数据不改写。半宽加0.25、配合现有1坐标自机查询，
        # 精确等价于原版1.25坐标自机与同一个轴对齐弹框相交。
        rows[:,6:8]+=.25
    ten,audit10=safety.load_scene(a.th10,a.reference10)
    # 选段仅定位录像内容，未传入控制器或评分公式。
    safety.SEGMENTS.update(red=(6,12210,14950),two_hundred_ten=(4,10445,11683))
    result=dict(audits={'th6':audit6,'th10':audit10},horizons=[15,60,120],cards={},
                interpretation='录像实际未来弹场的固定点首次接触；包含后续出生。不是在线预测或控制器的未来信息。',
                th6_scope='仅普通弹；选段发现激光时观察器拒绝。没有记录敌机体术。')
    for key,frames in [('red',six),('nitori',ten),('two_hundred_ten',ten),('musou',ten)]:
        r=safety.analyze(frames,key)
        assert not r['actual_contact'],f'{key}: 原版录像走位与记录的正式几何不一致'
        candidates=[e for e in r['runs'] if e['old_ttc'].get('frames') is not None
                    and e['old_ttc']['frames']<=60 and e['start']>120]
        selected=[candidates[i] for i in np.unique(np.round(np.linspace(0,len(candidates)-1,min(6,len(candidates)))).astype(int))]
        for e in selected:
            e['target_regions']=safety.target_regions(frames,r['stage'],r['first']+e['end'],r['last'],np.array(e['target']))
        # 旧点会碰到弹只证明站位有时限，不证明这次按键必然有必要；
        # 短停顿可属于同一换位，收点/抢输出等主动移动也不能直接收费。
        r['sampled_target_regions']=selected;result['cards'][key]=r
        print(key,r['frames'],'frames',len(r['runs']),'input bursts; geometry contacts 0',flush=True)
    result['input_traces_sha256']={str(folder):hashlib.sha256((folder/'native-replay.tsv').read_bytes()).hexdigest()
                                   for folder in [a.th6,a.th10]}
    a.out.write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')


if __name__=='__main__':main()
