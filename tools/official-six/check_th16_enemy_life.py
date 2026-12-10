#!/usr/bin/env python3
"""TH16生命结算及八槽生命/时间中断，直接运行完整原始函数。"""
import argparse, hashlib, itertools, json, random, subprocess, tempfile
from pathlib import Path
from pe32_oracle import PE32Oracle
from lua_data import lua

ROOT = Path(__file__).resolve().parents[2]
LUA = r'''
local L=dofile('mod/GAME/original/16/enemy_life.lua')
for _,c in ipairs(dofile(arg[1]))do
 local a={life=L.new(c.life),time_in_ecl=c.timer,flags_low=c.flags,chapter_count=c.count,own_chapter=c.own,interrupts={}}
 local w={chapter=3,enemies_destroyed_in_chapter=17,gui={boss_timer_seconds=-7,boss_timer_hundredths=-9},
  spell={flags=c.spell,bonus=123456,time={current=c.age}},manager={can_still_capture_spell=1},main_bomb={in_use=c.bomb}}
 for i=0,7 do a.interrupts[i]={life=-1,time=-1}end
 for _,s in ipairs(c.slots)do a.interrupts[s.index]={life=s.life,time=s.time,sub_for_set_next=1,sub_for_set_timeout=2}end
 a.life.current_scaled_by_seven=c.scaled;a.life.starting_value_for_next_attack=c.base;a.life.is_spell=c.kind;a.life.total_damage_including_ignored=c.total
 local result
 if c.mode=='receive'then result=L.receive(a.life,c.damage)
 elseif c.mode=='life'then result=L.check_life(a,w)or 0
 else result=L.check_time(a,w)or 0 end
 local l,t=a.life,a.time_in_ecl
 local out={result,l.current,l.maximum,l.remaining_for_cur_attack,l.current_scaled_by_seven,l.starting_value_for_next_attack,
  l.total_damage_including_ignored,l.is_spell,t.previous,t.current,t.fraction,t.speed_index,t.control,a.flags_low,
  a.chapter_count,w.enemies_destroyed_in_chapter,w.gui.boss_timer_seconds,w.gui.boss_timer_hundredths,
  w.spell.flags,w.spell.bonus,w.manager.can_still_capture_spell}
 for i=0,7 do out[#out+1]=a.interrupts[i].life end
 for i,v in ipairs(out)do out[i]=string.format('%.17g',v)end;print(table.concat(out,' '))
end
'''

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--inputs', required=True, type=Path)
    args = ap.parse_args()
    meta = json.loads((args.inputs / 'sources.json').read_text())['games']['16']
    identity = meta['inputs']['exe']
    o = PE32Oracle(identity['path'], identity['sha256'])
    a = o.scratch
    gui, manager, spell, bomb = (a + i * 0x10000 for i in range(1, 5))
    for address, value in ((0x4a6dcc, gui), (0x4a6dc0, manager), (0x4a6db0, spell), (0x4a6da8, bomb)):
        o.pack(address, 'I', value)
    cases = []

    def case(mode, **values):
        c = dict(mode=mode, life=1000, scaled=7000, base=100, kind=0, total=19, damage=8,
                 timer=dict(previous=119, current=120, fraction=120.25, speed_index=0, control=1),
                 flags=0x1800000, count=3, own=3, spell=0x63, age=60, bomb=0, slots=[])
        c.update(values)
        cases.append(c)

    for value, damage, scaled, base, kind in itertools.product(
            (0, 1, 1000, -2147483648), (-1, 1, 7, 1234, 2147483647),
            (0, 7000, 2147483647), (0, 100, 400000000), (0, 1, 3)):
        case('receive', life=value, damage=damage, scaled=scaled, base=base, kind=kind)
    for life, limit, index, own, initialized in itertools.product(
            (0, 80, 500, 1000), (-1, 0, 100, 500), range(8), (3, 4), (0, 1)):
        case('life', life=life, own=own, slots=[dict(index=index, life=limit, time=600)],
             timer=dict(previous=119, current=120, fraction=120.25, speed_index=7, control=initialized))
    for time, frame, index, flags, boss in itertools.product(
            (-1, 1, 120, 6000, 6001, 12000), (0, 1, 119, 120, 6001, 12001), range(8),
            (0, 1, 3, 8, 9, 0x23, 0x63, 0xff), (0, 0x800000)):
        n = len(cases)
        case('time', flags=boss, spell=flags, age=(0, 59, 60, 61)[n % 4], bomb=(0, 1, 2)[n % 3],
             timer=dict(previous=frame-1, current=frame, fraction=frame+.25, speed_index=7, control=n % 2),
             slots=[dict(index=index, life=100, time=time)])
    rng = random.Random(160424)
    for mode in ('life', 'time'):
        for n in range(300):
            frame = rng.choice((0, 120, 6000))
            slots = [dict(index=i, life=rng.choice((-1, 0, 100, 1000)), time=rng.choice((-1, 1, 120, 6000))) for i in range(8)]
            case(mode, life=rng.choice((-1, 0, 80, 500, 2000)), slots=slots, spell=rng.randrange(256),
                 count=rng.choice((0, 3, -5)), own=rng.choice((3, 4)), bomb=rng.randrange(3), age=rng.choice((0, 59, 60)),
                 timer=dict(previous=frame-1, current=frame, fraction=frame+.25, speed_index=0, control=1))

    expected = []
    for c in cases:
        o.write(a, bytes(0x574c))
        o.pack(a+0x5180, '7i', c['life'], c['life'], c['life'], c['scaled'], c['base'], c['total'], c['kind'])
        t = c['timer']
        o.pack(a+0x14c8, 'iifII', t['previous'], t['current'], t['fraction'], t['speed_index'], t['control'])
        o.pack(a+0x526c, 'I', c['flags'])
        o.pack(a+0x5734, '2i', c['own'], c['count'])
        for i in range(8):
            o.pack(a+0x5284+i*0x88, '2i', -1, -1)
        for s in c['slots']:
            o.pack(a+0x5284+s['index']*0x88, '2i', s['life'], s['time'])
        o.pack(gui+0x1d0, '2i', -7, -9)
        o.pack(manager+0x44, 'i', 1)
        o.pack(spell+0x78, 'Ii', c['spell'], 123456)
        o.pack(spell+0x24, 'i', c['age'])
        o.pack(bomb+0x30, 'i', c['bomb'])
        o.pack(0x4a5798, 'i', 3)
        o.pack(0x4a5884, 'i', 17)
        if c['mode'] == 'receive':
            result = o.call(0x41a6d0, ecx=a+0x5180, args=(c['damage'] & 0xffffffff,))
            result = result if result < 0x80000000 else result-0x100000000
        else:
            result = o.call(0x424f00 if c['mode'] == 'life' else 0x425010, ecx=a)
            if result:
                offset = result-(a+0x5284)
                assert offset % 0x88 in (8, 0x48), hex(result)
                result = 1 if offset % 0x88 == 8 else 2
        out = [result, *o.unpack(a+0x5180, '7i'), *o.unpack(a+0x14c8, 'iifII'), o.unpack(a+0x526c, 'i')[0],
               o.unpack(a+0x5738, 'i')[0], o.unpack(0x4a5884, 'i')[0], *o.unpack(gui+0x1d0, '2i'),
               *o.unpack(spell+0x78, 'Ii'), o.unpack(manager+0x44, 'i')[0]]
        out.extend(o.unpack(a+0x5284+i*0x88, 'i')[0] for i in range(8))
        expected.append(out)
    with tempfile.TemporaryDirectory(prefix='th16-enemy-life-') as raw:
        p = Path(raw)
        (p/'cases.lua').write_text('return '+lua(cases))
        (p/'run.lua').write_text(LUA)
        actual = subprocess.check_output(['luajit', str(p/'run.lua'), str(p/'cases.lua')], cwd=ROOT, text=True).splitlines()
    assert len(actual) == len(expected)
    for n, (line, want) in enumerate(zip(actual, expected)):
        got = list(map(float, line.split()))
        assert got == want, (n, cases[n], got, want)
    files = ('mod/GAME/original/16/enemy_life.lua', 'mod/GAME/original/16/timer.lua', 'mod/GAME/original/modern_vm.lua')
    receipt = dict(exe_sha256=identity['sha256'], source_commit=meta['commit'], cases=len(cases),
                   groups={mode:sum(c['mode']==mode for c in cases) for mode in ('receive', 'life', 'time')},
                   scope='完整41A6D0/424F00/425010，无原作函数桩；七分之一生命、溢出、八槽顺序、计时器初始化、HUD钳位、超时奖励/早雷/生存符及章节统计；不含转段后ECL或整游戏。',
                   code_sha256={name:hashlib.sha256((ROOT/name).read_bytes()).hexdigest() for name in files})
    (ROOT/'tools/official-six/verification-th16-enemy-life.json').write_text(json.dumps(receipt, ensure_ascii=False, indent=2)+'\n')
    print('TH16 生命及转段原EXE对照通过', len(cases), '组，所有字段完全一致')

if __name__ == '__main__':
    main()
