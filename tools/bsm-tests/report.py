"""Merge receipts. Only compact per-entry evidence is kept, never saves or screenshots."""
import argparse
from collections import Counter
import hashlib
import json
import re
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
    expected=['EX'] if data['key'].startswith('hsob_extra') else list('123456')
    assert [row['name'] for row in rows]==expected
    assert all(row['shots']>0 and row['phases']>0 and row['renders']>0 for row in rows)
    return dict(key=data['key'],machine=data['machine'],frames=data['frames'],
                chapter_ticks=[row['ticks'] for row in rows],
                chapter_shots=[row['shots'] for row in rows],
                scene_scripts=[row['phases'] for row in rows])


def war(path,game):
    data=read(path)
    assert data['completed']==len(data['records'])==38
    assert all(row['game']==game and row['passed'] and row['draws']>0 for row in data['records'])
    return dict(frames=data['frames'],completed=data['completed'],moves=data['native_stats']['moves'],
                ids=[row['cardId'] for row in data['records']])


def main(args):
    game=102 if args.hsob else 101
    base=ROOT/'Resources/HSOB' if args.hsob else OUT
    if args.hsob:
        catalog=(base/'catalog.lua').read_text(encoding='utf8')
        entries=re.findall(r'id=(\d+),rank=(\d+).*?source="([^"]+)",role="(\w+)"',catalog)
        assert len(entries)==340
    else:entries=list(cases())
    practice={}
    for folder in args.practice:
        for receipt in sorted(folder.glob('practice-*/bossrush/User/bsm-result.json')):
            run=read(receipt)
            assert run['window']==dict(visible=False,focused=False,activation_policy=2)
            for row in run['records']:
                assert row['remaining']==0 and row['initialized']==row['ended']==1
                assert row['source_renders']>0 and row['shots']>0 and row['ticks']>0
                practice[row['id']]=row
    assert sorted(practice)==[int(r[0]) for r in entries]
    expected={int(k):(source,int(rank)) for k,rank,source,_ in entries}
    shot_runs={}
    for line in args.firing.read_text().splitlines():
        if line.startswith('PASS '):
            _,key,script,rank,craft,tick,shots,timer,state=line.split()
            assert int(shots)>0 and state=='done'
            assert expected[int(key)]==(script,int(rank)),line
            shot_runs[int(key)]=[int(craft),int(tick),int(shots),int(timer)]
    assert practice.keys()==shot_runs.keys()
    android=read(args.android)
    android_entries=[]
    for profile in [android]+([read(args.android_extra)] if args.android_extra else []):
        assert sorted(profile['expected'])==sorted(row['key'] for row in profile['records'])
        assert profile['window']['platform']=='Android'
        for row in profile['records']:
            assert row['shots']>0 and row['remaining']==0 and row['id'] in expected
        android_entries.extend(profile['expected'])
    win=[]
    for path in args.win:
        row=path.read_text().splitlines()[-2:]
        nums=list(map(int,row[0].split()[1:]))
        assert len(nums)==5 and min(nums[1:])>0 and row[1].startswith('ph3 moves')
        win.append(dict(road=row[0].split()[0],craft=nums[0],ticks=nums[1],shots=nums[2],
                        phases=nums[3],quads=nums[4],moves=int(row[1].split()[-1])))
    assert [r['road'] for r in win]==[f'road0{i}.dnh' for i in range(1,8 if args.hsob else 7)]
    info=dict(game='東方真珠島 1.12' if args.hsob else 'Book of Star Mythology 1.00',
              script_sha256=hashlib.sha256((base/'script.bin').read_bytes()).hexdigest(),
              mac_practice=dict(entries=len(practice),ticks=sum(r['ticks'] for r in practice.values()),
                                shots=sum(r['shots'] for r in practice.values())),
              mac_sequence=[sequence(p) for p in args.sequence],mac_war=war(args.war,game),
              windows_x64_wine_luajit=win,
              android_arm64=dict(entries=android_entries,renderer=android['window']['renderer'],
                                 sequence=sequence(args.android_sequence)))
    if args.hsob:
        info['mac_practice']['roles']=dict(Counter(row[3] for row in entries))
        info['mac_practice']['difficulty']=dict(Counter(row[1] for row in entries))
    if args.android_war:
        info['android_arm64']['war']=war(args.android_war,game)
    folder=ROOT/('tools/hsob-tests' if args.hsob else 'tools/bsm-tests')
    (folder/'validation.json').write_text(json.dumps(info,ensure_ascii=False,indent=2)+'\n')
    with (folder/'validation.csv').open('w') as f:
        print('case_id,script,difficulty,mac_machine,mac_ticks,mac_shots,mac_render_calls,mac_exit,core_firing_craft,core_firing_ticks,core_firing_shots,core_remaining_timer',file=f)
        for key,rank,script,_ in entries:
            row=practice[int(key)]
            print(key,script,rank,row['machine'],row['ticks'],row['shots'],row['source_renders'],row['reason'],
                  *shot_runs[int(key)],sep=',',file=f)


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--android-extra',type=Path)
    p.add_argument('--hsob',action='store_true')
    for key in ('practice','sequence','win'):
        p.add_argument('--'+key,nargs='+',type=Path,required=True)
    for key in ('firing','war','android','android-sequence','android-war'):
        p.add_argument('--'+key,type=Path,required=key!='android-war')
    main(p.parse_args())
