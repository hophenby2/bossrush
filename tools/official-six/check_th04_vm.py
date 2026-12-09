#!/usr/bin/env python3
"""将正式 Lua TH04 道中执行器与固定上游 C++ 的逐帧状态/事件直接比较。"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
from import_sources import run

ROOT = Path(__file__).resolve().parents[2]
CPP = r'''
#include <fstream>
#include <iostream>
#include <iterator>
using namespace th04::portable;
int main(int argc,char** argv) {
    std::ifstream in(argv[1],std::ios::binary);
    stage::Program::Bytes b((std::istreambuf_iterator<char>(in)),{});
    stage::Program p(b);
    for(unsigned frame=0;frame<32768;++frame) {
        for(const auto& s:p.run(frame,false))
            std::cout<<"W,"<<frame<<','<<unsigned(s.script)<<','<<s.position.x<<','<<s.position.y<<','<<unsigned(s.item)<<'\n';
    }
    for(unsigned script=0;script<p.script_count();++script) {
        enemy::Entity e{};e.flag=3;e.position.current={3072,1024};e.left_half=0;
        e.animation_cels=1;e.frames_per_cel=4;e.autofire_interval=128;
        e.bullet.spawn_type=1;e.bullet.group=65;e.bullet.speed=42;
        randring::SharedRandomRing random;unsigned seed=0;
        random.fill([&] { return (seed++*73+19)&255; });
        std::uint16_t gone=0;
        enemy::Context c{};c.player={3072,5120};c.scroll_delta=16;c.performance=16;c.rank=3;
        for(unsigned t=0;t<600 && e.flag!=2;++t) {
            const auto sink=[&](const enemy::Event& x) {
                const auto& g=x.bullet;
                std::cout<<"E,"<<script<<','<<t<<','<<unsigned(x.type)<<','<<x.position.x<<','<<x.position.y<<','<<x.value<<','<<x.count;
                std::cout<<','<<unsigned(g.spawn_type)<<','<<unsigned(g.pattern)<<','<<g.origin.x<<','<<g.origin.y<<','<<unsigned(g.group)<<','<<unsigned(g.angle)<<','<<unsigned(g.speed)<<','<<unsigned(g.count)<<','<<unsigned(g.delta)<<'\n';
            };
            enemy::run_script(e,p.script(script),c,random,gone,sink);
            const auto& g=e.bullet;
            std::cout<<"S,"<<script<<','<<t<<','<<unsigned(e.flag)<<','<<e.position.current.x<<','<<e.position.current.y<<','<<e.position.previous.x<<','<<e.position.previous.y<<','<<e.position.velocity.x<<','<<e.position.velocity.y;
            std::cout<<','<<unsigned(e.pattern)<<','<<e.hp<<','<<e.score<<','<<e.ip<<','<<unsigned(e.instruction_frame)<<','<<unsigned(e.loop)<<','<<e.speed<<','<<unsigned(e.angle)<<','<<unsigned(e.angle_delta);
            std::cout<<','<<unsigned(e.clip_x)<<','<<unsigned(e.clip_y)<<','<<unsigned(e.animation_cels)<<','<<unsigned(e.frames_per_cel)<<','<<unsigned(e.can_be_damaged)<<','<<unsigned(e.autofire)<<','<<unsigned(e.player_collision)<<','<<unsigned(e.autofire_interval);
            std::cout<<','<<unsigned(g.spawn_type)<<','<<unsigned(g.pattern)<<','<<g.origin.x<<','<<g.origin.y<<','<<unsigned(g.group)<<','<<unsigned(g.angle)<<','<<unsigned(g.speed)<<','<<unsigned(g.count)<<','<<unsigned(g.delta)<<','<<gone<<','<<random.cursor()<<'\n';
        }
    }
}
'''
LUA = r'''
local V=dofile('mod/GAME/original/pc98/th04_vm.lua')
local data=dofile(arg[1])
local schedule=V.schedule(data)
local function line(...) print(table.concat({...},',')) end
for frame=0,32767 do
    for _,s in ipairs(schedule:run(frame,false)) do line('W',frame,s.script,s.x,s.y,s.item) end
end
local function b(x) return x and 1 or 0 end
for script,s in ipairs(data.scripts) do
    local e=V.entity(3072,1024)
    local bytes={};for i=0,255 do bytes[i+1]=((255-i)*73+19)%256 end
    local random=V.random(bytes)
    local c={player_x=3072,player_y=5120,scroll_delta=16,performance=16,rank=3,gone=0}
    for t=0,599 do
        if e.flag==2 then break end
        local function sink(kind,x,y,value,count,g)
            g=g or {spawn_type=0,pattern=0,x=0,y=0,group=0,angle=0,speed=0,count=0,delta=0}
            line('E',script-1,t,kind=='fire' and 0 or kind=='sound' and 1 or 2,x,y,value,count,
                g.spawn_type,g.pattern,g.x,g.y,g.group,g.angle,g.speed,g.count,g.delta)
        end
        V.run(e,s.code,c,random,sink)
        local g=e.bullet
        line('S',script-1,t,e.flag,e.x,e.y,e.px,e.py,e.vx,e.vy,e.pattern,e.hp,e.score,e.ip,
            e.instruction_frame,e.loop,e.speed,e.angle,e.angle_delta,b(e.clip_x),b(e.clip_y),
            e.animation_cels,e.frames_per_cel,b(e.can_be_damaged),b(e.autofire),b(e.player_collision),e.autofire_interval,
            g.spawn_type,g.pattern,g.x,g.y,g.group,g.angle,g.speed,g.count,g.delta,c.gone,random.cursor)
    end
end
'''


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--source', type=Path, required=True)
    ap.add_argument('--inputs', type=Path, required=True)
    ap.add_argument('--thtk', type=Path, required=True)
    args = ap.parse_args()
    upstream = args.source / 'port64'
    source = (upstream / 'enemy_system.cpp').read_text()
    # 仅截取被比较函数及其原始 helper；不改写任何 C++ 实现，不链接无关的宿主射击接口。
    reference = source[:source.index('bool System::add')] + '\n}\n' + CPP
    results = []
    with tempfile.TemporaryDirectory(prefix='th04-vm-reference-') as raw:
        temp = Path(raw)
        cpp = temp / 'reference.cpp'; cpp.write_text(reference)
        exe = temp / 'reference'
        run(['c++', '-std=c++17', '-O2', '-I', upstream, cpp,
             upstream / 'motion.cpp', upstream / 'random_ring.cpp', upstream / 'random_lcg.cpp',
             upstream / 'stage_program.cpp', '-o', exe])
        probe = temp / 'check.lua'; probe.write_text(LUA)
        run([args.thtk / 'thdat', '-g', '-C', temp, '-x', 4, args.inputs / 'th04/東方幻想.郷', '*.STD'])
        for path in sorted(temp.glob('*.STD')):
            native = run([exe, path])
            generated = ROOT / 'mod/GAME/original/4/a1' / (path.name.lower().replace('.', '_') + '.lua')
            actual = run(['luajit', probe, generated], cwd=ROOT)
            if native != actual:
                left, right = native.decode().splitlines(), actual.decode().splitlines()
                for n, (a, b) in enumerate(zip(left, right), 1):
                    if a != b: raise AssertionError(f'{path.name} 第{n}行\nC++ {a}\nLua {b}')
                raise AssertionError(f'{path.name} 输出长度不同 {len(left)}/{len(right)}')
            result = {'file': path.name, 'rows': len(native.splitlines()), 'sha256': hashlib.sha256(native).hexdigest(),
                      'input_sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
                      'lua_data_sha256': hashlib.sha256(generated.read_bytes()).hexdigest()}
            results.append(result)
            print(path.name, result['rows'], '行逐帧状态及事件一致', flush=True)
    receipt = {'scope': 'TH04 STD波次及enemy::run_script；每脚本至多600帧；固定输入；不含伤害、子弹飞行、Boss和绘制',
               'source_commit': run(['git', '-C', args.source, 'rev-parse', 'HEAD']).decode().strip(),
               'runtime_sha256': hashlib.sha256((ROOT / 'mod/GAME/original/pc98/th04_vm.lua').read_bytes()).hexdigest(),
               'compiler': run(['c++', '--version']).decode().splitlines()[0],
               'files': results}
    (ROOT / 'tools/official-six/verification-th04-vm.json').write_text(json.dumps(receipt, ensure_ascii=False, indent=2) + '\n')


if __name__ == '__main__': main()
