"""Merge receipts. Only compact per-entry evidence is kept, never saves or screenshots."""
import argparse
import hashlib
import json
from pathlib import Path
from matrix import cases, ROOT, OUT


def read(path):
    report=json.loads(path.read_bytes())
    assert report['passed'] and report['finished'],path
    return report


def sequence(path):
    data=read(path)
    assert data['remaining']==0
    rows=data['chapters']
    assert [row['name'] for row in rows]==list('123456')
    return dict(key=data['key'],machine=data['machine'],frames=data['frames'],
                chapter_ticks=[row['ticks'] for row in rows],
                chapter_shots=[row['shots'] for row in rows],
                scene_scripts=[row['phases'] for row in rows])


def war(path):
    data=read(path)
    assert data['completed']==len(data['records'])==38
    assert all(row['game']==101 and row['passed'] and row['draws']>0 for row in data['records'])
    return dict(frames=data['frames'],completed=data['completed'],moves=data['native_stats']['moves'],
                ids=[row['cardId'] for row in data['records']])


def main(args):
    practice={}
    for folder in args.practice:
        for receipt in sorted(folder.glob('practice-*/bossrush/User/bsm-result.json')):
            run=read(receipt)
            assert run['window']==dict(visible=False,focused=False,activation_policy=2)
            for row in run['records']:
                assert row['remaining']==0 and row['initialized']==row['ended']==1
                assert row['source_renders']>0 and row['shots']>0 and row['ticks']>0
                practice[row['id']]=row
    assert sorted(practice)==[int(r[0]) for r in cases()]
    shot_runs={}
    for line in args.firing.read_text().splitlines():
        if line.startswith('PASS '):
            _,key,script,rank,craft,tick,shots,timer,state=line.split()
            assert int(shots)>0 and state=='done'
            shot_runs[int(key)]=[int(craft),int(tick),int(shots),int(timer)]
    assert practice.keys()==shot_runs.keys()
    android=read(args.android)
    assert sorted(android['expected'])==sorted(row['key'] for row in android['records'])
    assert android['window']['platform']=='Android'
    win=[]
    for path in args.win:
        row=path.read_text().splitlines()
        nums=list(map(int,row[0].split()[1:]))
        assert len(nums)==5 and min(nums[1:])>0 and row[1].startswith('ph3 moves')
        win.append(dict(road=row[0].split()[0],craft=nums[0],ticks=nums[1],shots=nums[2],
                        phases=nums[3],quads=nums[4],moves=int(row[1].split()[-1])))
    info=dict(game='Book of Star Mythology 1.00',
              script_sha256=hashlib.sha256((OUT/'script.bin').read_bytes()).hexdigest(),
              mac_practice=dict(entries=len(practice),ticks=sum(r['ticks'] for r in practice.values()),
                                shots=sum(r['shots'] for r in practice.values())),
              mac_sequence=[sequence(p) for p in args.sequence],mac_war=war(args.war),
              windows_x64_wine_luajit=win,
              android_arm64=dict(entries=android['expected'],renderer=android['window']['renderer'],
                                 sequence=sequence(args.android_sequence)))
    if args.android_war:
        info['android_arm64']['war']=war(args.android_war)
    folder=ROOT/'tools/bsm-tests'
    (folder/'validation.json').write_text(json.dumps(info,ensure_ascii=False,indent=2)+'\n')
    with (folder/'validation.csv').open('w') as f:
        print('case_id,script,difficulty,mac_machine,mac_ticks,mac_shots,mac_render_calls,mac_exit,core_firing_craft,core_firing_ticks,core_firing_shots,core_remaining_timer',file=f)
        for key,rank,script,_ in cases():
            row=practice[int(key)]
            print(key,script,rank,row['machine'],row['ticks'],row['shots'],row['source_renders'],row['reason'],
                  *shot_runs[int(key)],sep=',',file=f)


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    for key in ('practice','sequence','win'):
        p.add_argument('--'+key,nargs='+',type=Path,required=True)
    for key in ('firing','war','android','android-sequence','android-war'):
        p.add_argument('--'+key,type=Path,required=key!='android-war')
    main(p.parse_args())
