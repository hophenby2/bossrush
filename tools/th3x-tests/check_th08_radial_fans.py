"""对照原始ECL，核对环形炮口的坐标、扇轴、奇偶折向和每发独立的变换记录。

执行真实Lua发弹函数，不模拟整卡移动、弹池或渲染。源指令时间与掩码由二进制校验。
"""
import argparse
import math
from pathlib import Path
import subprocess
import tempfile

from ecl_source import Source, ScalarTrace, f32

ROOT = Path(__file__).resolve().parents[2]
SEEDS = (-2.8, 0.0, 1.2, 3.1)
CASES = {
    'mid_a': ('ecldata6', 18, 1, False),
    'mid_b': ('ecldata7', 16, 1, False),
    'main_a_forward': ('ecldata6', 34, 1, False),
    'main_a_reverse': ('ecldata6', 35, 1, False),
    'apollo': ('ecldata6', 71, 1, True),
    'spin_a': ('ecldata7', 28, 24, False),
    'spin_b': ('ecldata7', 29, 24, False),
    'tewi_40': ('ecldata5', 40, 66, False),
    'tewi_41': ('ecldata5', 41, 66, False),
    'tewi_46': ('ecldata5', 46, 66, False),
    'tewi_47': ('ecldata5', 47, 66, False),
}
LUA = r'''
audit_cards={}
boss.card.add=function(parts,_,_,id) audit_cards[id]=parts[1][1] end
dofile('mod/GAME/th31.lua')

local function find(root,key)
    local seen={}
    local function walk(v)
        if seen[v] then return end
        seen[v]=true
        if type(v)=='function' then
            for i=1,100 do
                local name,u=debug.getupvalue(v,i)
                if not name then break end
                if name==key then return u end
                if type(u)=='function' or name=='impl' or name=='opt' or name=='cfg'
                    or name=='unit' then
                    local found=walk(u);if found then return found end
                end
            end
        elseif type(v)=='table' then
            if v[key]~=nil then return v[key] end
            for _,u in pairs(v) do if type(u)=='function' then
                local found=walk(u);if found then return found end
            end end
        end
    end
    return assert(walk(root),'未找到本卡闭包：'..key)
end
local function card(id) return assert(audit_cards[id],id) end
local wave=find(card(422),'wave')
local EX=find(wave,'EX')
local clock,label,seed_index=0,'',0
local records={}
EX.clear_records=function(o) records[o]={} end
EX.set_record=function(o,slot,...) records[o]=records[o] or {};records[o][slot]={...} end
EX.shoot=function(o,x,y,a)
    local cols={'FAN',seed_index,label,clock,x-o.x,y-o.y,a.op,a.type,a.color,
        a.count1,a.count2,a.speed1,a.speed2,a.angle,a.step,a.flags}
    for i,v in ipairs(cols) do
        if type(v)=='number' then cols[i]=string.format('%.17g',v) end
    end
    local rs={}
    for slot=0,17 do
        local r=(records[o] or {})[slot]
        if r then
            local values={slot}
            for _,v in ipairs(r) do values[#values+1]=string.format('%.17g',v) end
            rs[#rs+1]=table.concat(values,',')
        end
    end
    cols[#cols+1]=table.concat(rs,';')
    print(table.concat(cols,'\t'))
end
OriginalStageVisual.source_event=function() end
OriginalStageVisual.presentation.sound.play=function() end
local function owner()
    return {x=23,y=137,wx=23,wy=137,hp=1000,alive=true,sx=0,sy=0}
end
local function run_program(program,frames)
    local u=owner()
    local c={t=0,pc=1,stall=0}
    for t=0,frames-1 do
        clock=t
        while true do
            local ins=program[c.pc]
            if not ins or ins[1]~=c.t then break end
            c.pc=c.pc+1
            local r=ins[2](u,c)
            if r=='ret' then return end
            assert(r~='die')
            if r then c.t,c.pc=r.t,r.pc end
        end
        c.t=c.t+1
    end
end
local main=find(card(55000),'burst')
local rounds=find(card(417),'run_rounds')
local spin=find(card(405),'gun_spin')
local sub=find(card(3433),'SUB')
local gun=find(card(3433),'GUN')
-- 随机角也经过ECL的float32寄存器；Python给Lua写入同一初值。
for index,seed in ipairs(SEED_VALUES) do
    seed_index=index
    ran.Float=function(_,lo,hi)
        if lo==0 and hi==1 then return .37 end
        return seed
    end
    records={};clock=0;label='mid_a';wave(owner())
    records={};label='mid_b';find(card(406),'gun_burst')(owner())
    records={};label='main_a_forward';main(owner(),false)
    records={};label='main_a_reverse';main(owner(),true)
    records={};label='apollo';local o=owner();rounds(o,1,-1);rounds(o,2,1)
    for gi=1,2 do
        records={};label=gi==1 and 'spin_a' or 'spin_b';o=owner()
        EX.set_record(o,0,EX.K.CULL,0,120,-1,-1,-1)
        for t=gi-1,23,2 do clock=t;spin(o,gi) end
    end
    for _,n in ipairs({40,41,46,47}) do
        records={};label='tewi_'..n;run_program(sub[n] or gun[n],66)
    end
end
'''


def actual(luajit):
    setup = (ROOT / 'tools/check_stage.lua').read_text('utf-8-sig')
    setup = setup.split('if path == "--all" then', 1)[0]
    seeds = ','.join(repr(f32(s)) for s in SEEDS)
    script = 'arg={"环形炮口核对"}\n' + setup + '\nSEED_VALUES={' + seeds + '}\n' + LUA
    with tempfile.TemporaryDirectory(prefix='th08-radial-') as folder:
        path = Path(folder) / 'trace.lua'
        path.write_text(script, 'utf-8')
        result = subprocess.run([luajit, str(path)], cwd=ROOT, text=True,
                                capture_output=True, check=True)
    rows = {}
    for line in result.stdout.splitlines():
        if not line.startswith('FAN\t'):
            continue
        _, seed, case, *cols = line.split('\t')
        values = list(map(float, cols[:-1]))
        transforms = {}
        for record in cols[-1].split(';'):
            slot, *args = map(float, record.split(','))
            transforms[int(slot)] = args
        rows.setdefault((int(seed), case), []).append((values, transforms))
    return rows


def expected(source, sub, frames, seed, spell):
    def external(index, _):
        return {10082: f32(seed), 10033: .37, 10035: .37 * 2 - 1,
                10050: 400}.get(index, 0)
    trace = ScalarTrace(source, f'Sub{sub}', external=external, effects=(110,))
    offset, rows = [0, 0], []
    for event in trace.run(frames):
        if event['op'] == 110:
            offset = event['args']
        elif event['op'] == 97:
            bt, color, c1, c2, s1, s2, angle, step, flags = event['args']
            if not spell:
                s1 = max(.3, s1 + .15) if s1 else 0
                s2 = max(.3, s2 + .075)
            records = {k: list(v) for k, v in event['transforms'].items()}
            for values in records.values():
                if values[0] == 64:
                    values[4] = -values[4]
            rows.append(([event['frame'], offset[0], -offset[1], 97, bt, color+1,
                          c1, c2, s1, s2, -angle, -step, flags], records))
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--declarations', type=Path, required=True)
    parser.add_argument('--binaries', type=Path, required=True)
    parser.add_argument('--luajit', default='luajit')
    args = parser.parse_args()
    captured, sources, checked = actual(args.luajit), {}, 0
    for (seed_index, case), rows in captured.items():
        file, sub, frames, spell = CASES[case]
        if file not in sources:
            sources[file] = Source(args.declarations / (file+'.decl'),
                                   args.binaries / (file+'.ecl'))
        reference = expected(sources[file], sub, frames, SEEDS[seed_index-1], spell)
        assert len(rows) == len(reference), (case, '发弹次数', len(rows), len(reference))
        for i, ((actual_args, actual_rec), (wanted, wanted_rec)) in enumerate(zip(rows, reference)):
            context = (case, seed_index, i)
            for n, (got, want) in enumerate(zip(actual_args, wanted)):
                error = abs(math.remainder(got-want, 2*math.pi)) if n==10 else abs(got-want)
                tolerance = .005 if n in (1,2) else 5e-5
                assert error < tolerance, (context, '发弹参数', n, got, want)
            assert actual_rec.keys() == wanted_rec.keys(), (context, '变换槽')
            for slot in wanted_rec:
                assert all(abs(a-b)<5e-5 for a,b in zip(actual_rec[slot],wanted_rec[slot])), (
                    context, '变换记录', slot, actual_rec[slot], wanted_rec[slot])
            checked += 1
    assert set(captured) == {(i,c) for i in range(1,len(SEEDS)+1) for c in CASES}
    print(f'通过：{len(CASES)} 个原作子程序 × {len(SEEDS)} 个初始角，共 {checked} 次发弹记录。')


if __name__ == '__main__':
    main()
