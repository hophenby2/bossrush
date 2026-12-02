#!/usr/bin/env python3
"""将正式Lua计算与只读执行Le04得到的逐帧基准对照，不访问玩家数据。"""
import hashlib
import json
import math
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
reference = json.loads((ROOT/'tools/le04_effects/native_reference.json').read_text())
code = r'''
local L=dofile('mod/rogue_le04_effects.lua')
for _,difficulty in ipairs({'easy','normal','hard','lunatic','extra','unreal'})do
    for age=0,360 do if L.supportDue(age,difficulty)then print('shot',difficulty,age)end end
end
for age=0,120 do local width,colli,alive=L.supportFrame(age)
    print('laser',age,width,colli and 1 or 0,alive and 1 or 0)
end
local w={l=0,r=400,b=0,t=460};local b={}
for age=0,1200 do L.barrierStep(b,w,age)
    print(('rect %d %.9f %.9f %.9f %.9f'):format(age,b.l,460-b.t,b.r,460-b.b))
end
local tests={{99,200,0},{99,200,2},{98,118,2},{99,119,2},{200,119,2},{200,200,0},{200,340,0},{200,341,2}}
for i,p in ipairs(tests)do print('intersect',i,L.intersects({l=100,r=300,b=120,t=340},unpack(p))and 1 or 0)end
local g=L.supportGeometry(w,.125,.875,.75)
print(('geometry %.9f %.9f %.9f %.9f'):format(g.x,460-g.y,g.length,g.rot))
'''
result = subprocess.check_output(['luajit', '-e', code], cwd=ROOT, text=True)
schedules = {name: [] for name in ['easy', 'normal', 'hard', 'lunatic', 'extra', 'unreal']}
count = 0
for line in result.splitlines():
    row = line.split()
    if row[0] == 'shot':
        schedules[row[1]].append(int(row[2]))
    elif row[0] == 'laser':
        age, width, colli, alive = map(int, row[1:])
        original = reference['support_frames'][age]
        assert [width, bool(colli), not bool(alive)] == original, (age, original, row)
        count += 1
    elif row[0] == 'rect':
        age = int(row[1])
        for actual, original in zip(map(float, row[2:]), reference['barrier_rectangles'][age]):
            assert abs(actual-original) < .0001, (age, actual, original)
            count += 1
    elif row[0] == 'intersect':
        i, value = map(int, row[1:])
        assert bool(value) == reference['barrier_intersections'][i-1][3], row
        count += 1
    elif row[0] == 'geometry':
        x, y, length, angle = map(float, row[1:])
        native = reference['support_spawn']
        assert abs(x-native['x']) < .0001 and abs(y-native['y']) < .0001
        assert abs(length-native['length']) < .0001
        assert abs(math.cos(math.radians(angle))-math.cos(native['angle'])) < .0001
        count += 4
for i, name in enumerate(schedules):
    assert schedules[name] == reference['support_schedules'][str(i)], (name, schedules[name])
    count += 1
manifest = json.loads((ROOT/'Resources/UI/le04_effects/sources.json').read_text())
assert manifest['source_exe_sha256'] == reference['source_exe_sha256']
for row in manifest['files']:
    assert hashlib.sha256((ROOT/'Resources/UI/le04_effects'/row['file']).read_bytes()).hexdigest() == row['sha256']
    count += 1
print(f'Le04援护与结界原程序对照通过：{count}项，含1201帧矩形、121帧激光和六档发射时序')
